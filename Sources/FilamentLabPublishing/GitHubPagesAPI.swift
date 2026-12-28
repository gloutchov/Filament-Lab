import Foundation
import FilamentLabCore

struct GitHubPagesAPI: Sendable {
    typealias Transport = @Sendable (URLRequest) async throws -> (Int, Data)
    let destination: PagesDestination
    let token: String
    let seconds: Int
    let online: OnlineAccess
    let transport: Transport
    static let treeResponseBytes = 7_000_000

    struct RateLimit: Error {
        let delay: Int
    }

    struct Site: Decodable {
        struct Source: Decodable { let branch: String; let path: String }
        let source: Source?
        let html_url: String?
        let build_type: String?
        let cname: String?
    }

    struct SiteIdentity: Equatable, Sendable {
        let website: URL
        let customDomain: String?
    }

    struct Reference: Decodable {
        struct Object: Decodable { let type: String; let sha: String }
        let ref: String
        let object: Object
    }

    struct Hash: Decodable { let sha: String }
    struct Commit: Decodable { let tree: Hash }
    struct Tree: Decodable {
        let truncated: Bool
        let tree: [Entry]
    }

    struct Entry: Codable, Hashable, Sendable {
        let path: String
        let mode: String
        let type: String
        let sha: String
        let size: Int?

        init(path: String, mode: String, type: String, sha: String) {
            self.path = path
            self.mode = mode
            self.type = type
            self.sha = sha
            self.size = nil
        }
    }

    struct Build: Decodable {
        let status: String
        let commit: String
    }

    func site() async throws -> SiteIdentity {
        let site: Site = try await request("/pages", operation: .readSite)
        guard site.build_type != "workflow", site.source?.branch == destination.branch,
              site.source?.path == destination.folder.rawValue,
              let raw = site.html_url, let website = URL(string: raw), Self.validWebsite(website)
        else { throw BlogError.destinationChanged }
        return SiteIdentity(website: website, customDomain: site.cname?.lowercased())
    }

    static func validWebsite(_ url: URL) -> Bool {
        url.scheme == "https" && url.host?.contains(".") == true && url.user == nil && url.password == nil
            && url.query == nil && url.fragment == nil && url.port == nil
    }

    func head() async throws -> String {
        let reference: Reference = try await request("/git/ref/heads/" + destination.branch, operation: .readBranch)
        return try checked(reference)
    }

    func root(at head: String) async throws -> String {
        let commit: Commit = try await request("/git/commits/" + head, operation: .readRepository)
        return try Self.sha(commit.tree.sha)
    }

    func tree(_ id: String) async throws -> [Entry] {
        let response: Tree = try await request("/git/trees/" + Self.sha(id), operation: .readRepository)
        guard !response.truncated else { throw BlogError.pagesLimit(.tree) }
        return response.tree
    }

    func blob(_ data: Data) async throws -> String {
        struct Payload: Encodable { let content: String; let encoding = "base64" }
        let hash: Hash = try await request("/git/blobs", operation: .uploadEdition, method: "POST",
                                          body: Payload(content: data.base64EncodedString()))
        return try Self.sha(hash.sha)
    }

    func customDomainFile(_ entry: Entry) async throws -> String {
        struct Blob: Decodable {
            let sha: String
            let size: Int
            let encoding: String
            let content: String
        }
        let id = try Self.sha(entry.sha)
        let blob: Blob = try await request("/git/blobs/" + id, operation: .readRepository)
        let encoded = blob.content.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: "\r", with: "")
        guard blob.sha == id, blob.size == entry.size, blob.encoding == "base64",
              let data = Data(base64Encoded: encoded),
              data.count == blob.size, let line = String(data: data, encoding: .utf8)
        else { throw BlogError.customDomainFile }
        let domain = line.trimmingCharacters(in: .newlines).lowercased()
        guard line.lowercased() == domain || line.lowercased() == domain + "\n" ||
            line.lowercased() == domain + "\r\n" else { throw BlogError.customDomainFile }
        return domain
    }

    func tree(entries: [Entry], basedOn base: String? = nil) async throws -> String {
        struct Payload: Encodable { let base_tree: String?; let tree: [Entry] }
        let hash: Hash = try await request("/git/trees", operation: .uploadEdition, method: "POST",
                                          body: Payload(base_tree: base, tree: entries))
        return try Self.sha(hash.sha)
    }

    func commit(tree: String, parent: String, edition: String) async throws -> String {
        struct Payload: Encodable { let message: String; let tree: String; let parents: [String] }
        let hash: Hash = try await request("/git/commits", operation: .createCommit, method: "POST", body: Payload(
            message: "Publish Filament Lab edition \(edition)", tree: tree, parents: [parent]
        ))
        return try Self.sha(hash.sha)
    }

    func update(to commit: String) async throws {
        struct Payload: Encodable { let sha: String; let force = false }
        let updated: Reference = try await request("/git/refs/heads/" + destination.branch, operation: .updateBranch,
                                                   method: "PATCH",
                                                   body: Payload(sha: commit))
        guard try checked(updated) == commit else { throw BlogError.destinationChanged }
    }

    func requestBuild() async throws {
        struct Queued: Decodable { let status: String }
        let _: Queued = try await request("/pages/builds", operation: .retryBuild, method: "POST")
    }

    func recentBuilds() async throws -> [Build] {
        try await request("/pages/builds", operation: .readBuilds, query: [URLQueryItem(name: "per_page", value: "20")])
    }

    private func checked(_ ref: Reference) throws -> String {
        guard ref.ref == destination.branchRef, ref.object.type == "commit" else { throw BlogError.destinationChanged }
        return try Self.sha(ref.object.sha)
    }

    private static func sha(_ raw: String) throws -> String {
        guard raw.count == 40, raw.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { throw BlogError.service }
        return raw
    }

    private func request<Response: Decodable>(_ path: String, operation: PagesOperation,
                                              method: String = "GET",
                                              body: (any Encodable)? = nil,
                                              query: [URLQueryItem]? = nil) async throws -> Response {
        guard destination.isValid, (1...2048).contains(token.utf8.count),
              token.utf8.allSatisfy({ (33...126).contains($0) })
        else { throw BlogError.authorization }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.path = destination.api + path
        components.queryItems = query
        guard let url = components.url else { throw BlogError.invalidDestination }
        var request = URLRequest(url: url, timeoutInterval: TimeInterval(seconds))
        request.httpMethod = method
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2026-03-10", forHTTPHeaderField: "X-GitHub-Api-Version")
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (status, data) = try await perform(request)
        switch status {
        case 200...299:
            guard let value = try? JSONDecoder().decode(Response.self, from: data) else { throw BlogError.service }
            return value
        case 401, 403, 404: throw BlogError.pagesAccess(operation, status: status)
        case 409: throw BlogError.destinationChanged
        case 429: throw BlogError.rateLimited
        case 422 where method == "PATCH": throw BlogError.destinationChanged
        default: throw BlogError.service
        }
    }

    private func perform(_ request: URLRequest) async throws -> (Int, Data) {
        for attempt in 0...3 {
            try Task.checkCancellation()
            try online.check()
            do {
                return try await transport(request)
            } catch let limitation as RateLimit {
                guard attempt < 3, limitation.delay <= 3600 else { throw BlogError.rateLimited }
                try await Task.sleep(for: .seconds(limitation.delay))
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as BlogError {
                throw error
            } catch {
                try Task.checkCancellation()
                throw BlogError.network
            }
        }
        throw BlogError.rateLimited
    }

    private static func rateLimit(_ response: HTTPURLResponse) -> RateLimit? {
        guard response.statusCode == 429 || response.statusCode == 403 else { return nil }
        if let value = response.value(forHTTPHeaderField: "Retry-After"), let seconds = Int(value), seconds >= 0 {
            return RateLimit(delay: max(1, seconds))
        }
        if response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0",
           let value = response.value(forHTTPHeaderField: "X-RateLimit-Reset"), let timestamp = Int(value), timestamp >= 0 {
            return RateLimit(delay: max(1, timestamp - Int(Date().timeIntervalSince1970) + 1))
        }
        return response.statusCode == 429 ? RateLimit(delay: 60) : nil
    }

    static func send(_ request: URLRequest) async throws -> (Int, Data) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForResource = request.timeoutInterval
        let session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { throw BlogError.service }
        if let limitation = rateLimit(response) { throw limitation }
        if response.statusCode == 403 {
            // Secondary limits may arrive as a 403 with only an explanatory JSON body.
            var detail = Data()
            for try await byte in bytes {
                guard detail.count < 4096 else { break }
                detail.append(byte)
            }
            struct Failure: Decodable { let message: String }
            if let error = try? JSONDecoder().decode(Failure.self, from: detail),
               error.message.localizedCaseInsensitiveContains("secondary rate limit") {
                throw RateLimit(delay: 60)
            }
            return (response.statusCode, Data())
        }
        guard (200...299).contains(response.statusCode) else { return (response.statusCode, Data()) }
        let isTree = request.url?.path.contains("/git/trees") == true
        let limit = isTree ? treeResponseBytes : 2 * 1024 * 1024
        let sizeError: BlogError = isTree ? .pagesLimit(.tree) : .service
        guard response.expectedContentLength <= limit else { throw sizeError }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw sizeError }
            data.append(byte)
        }
        return (response.statusCode, data)
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
