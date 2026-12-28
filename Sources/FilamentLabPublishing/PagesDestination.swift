import Foundation

package struct PagesDestination: Codable, Equatable, Sendable {
    package let owner: String
    package let repository: String
    package let branch: String
    package let folder: Folder

    package enum Folder: String, CaseIterable, Identifiable, Codable, Sendable {
        case docs = "/docs"
        case root = "/"
        package var id: String { rawValue }
    }

    package enum SettingsIssue: Error, Equatable {
        case ownerMissing, ownerInvalid, repositoryMissing, repositoryInvalid, ownerMismatch, branchMissing, branchInvalid
    }

    package init(owner: String, repository: String, branch: String, folder: Folder) throws {
        self.init(canonicalOwner: Self.trim(owner).lowercased(), canonicalRepository: Self.trim(repository).lowercased(),
                  canonicalBranch: Self.trim(branch), folder: folder)
        guard isValid else { throw BlogError.invalidDestination }
    }

    package static func resolve(owner rawOwner: String, repository rawRepository: String,
                                branch rawBranch: String, folder: Folder) throws(SettingsIssue) -> Self {
        let explicitOwner = trim(rawOwner).lowercased()
        let input = trim(rawRepository)
        let branch = trim(rawBranch)
        guard explicitOwner.isEmpty || validOwner(explicitOwner) else { throw .ownerInvalid }
        guard !input.isEmpty else { throw .repositoryMissing }
        guard let address = parseRepository(input) else { throw .repositoryInvalid }
        if let embeddedOwner = address.owner, !explicitOwner.isEmpty, explicitOwner != embeddedOwner {
            throw .ownerMismatch
        }
        let owner = address.owner ?? explicitOwner
        guard !owner.isEmpty else { throw .ownerMissing }
        guard !branch.isEmpty else { throw .branchMissing }
        guard validBranch(branch) else { throw .branchInvalid }
        return Self(canonicalOwner: owner, canonicalRepository: address.name, canonicalBranch: branch, folder: folder)
    }

    private init(canonicalOwner: String, canonicalRepository: String, canonicalBranch: String, folder: Folder) {
        owner = canonicalOwner
        repository = canonicalRepository
        branch = canonicalBranch
        self.folder = folder
    }

    var isValid: Bool {
        Self.validOwner(owner) && Self.validRepository(repository) && Self.validBranch(branch)
    }

    private static func parseRepository(_ input: String) -> (owner: String?, name: String)? {
        let path: String
        if input.contains("://") {
            guard let url = URLComponents(string: input), url.scheme?.lowercased() == "https",
                  url.host?.lowercased() == "github.com", url.user == nil, url.password == nil, url.port == nil,
                  url.query == nil, url.fragment == nil, url.percentEncodedPath.hasPrefix("/")
            else { return nil }
            let relative = url.percentEncodedPath.dropFirst()
            path = relative.hasSuffix("/") ? String(relative.dropLast()) : String(relative)
            guard path.contains("/") else { return nil }
        } else {
            path = input
        }
        let parts = path.lowercased().split(separator: "/", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let last = parts.last else { return nil }
        let name = last.hasSuffix(".git") ? String(last.dropLast(4)) : String(last)
        guard validRepository(name) else { return nil }
        guard parts.count == 2 else { return (nil, name) }
        let owner = String(parts[0])
        return validOwner(owner) ? (owner, name) : nil
    }

    private static func trim(_ input: String) -> String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func validOwner(_ owner: String) -> Bool {
        owner.range(of: #"\A[a-z0-9](?:[a-z0-9-]{0,37}[a-z0-9])?\z"#, options: .regularExpression) != nil
    }

    private static func validRepository(_ repository: String) -> Bool {
        repository.range(of: #"\A[a-z0-9._-]{1,100}\z"#, options: .regularExpression) != nil
            && repository != "." && repository != ".." && !repository.hasSuffix(".git")
    }

    private static func validBranch(_ branch: String) -> Bool {
        let segments = branch.split(separator: "/", omittingEmptySubsequences: false)
        return !branch.isEmpty && branch.utf8.count <= 160 && !branch.contains("..")
            && segments.allSatisfy {
                $0.range(of: #"\A[a-zA-Z0-9_-][a-zA-Z0-9._-]*\z"#, options: .regularExpression) != nil
                    && !$0.hasSuffix(".lock") && !$0.hasSuffix(".")
            }
    }

    var api: String { "/repos/\(owner)/\(repository)" }
    var branchRef: String { "refs/heads/\(branch)" }

    package var label: String { "\(owner)/\(repository) · \(branch):\(folder.rawValue)" }
}

package struct PagesPlan: Equatable, Sendable {
    package let destination: PagesDestination
    package var website: URL { site.website }
    package var preservesCustomDomain: Bool { domainFile != nil }
    let site: GitHubPagesAPI.SiteIdentity
    let domainFile: GitHubPagesAPI.Entry?
    package let fingerprint: String
    let base: String
    package let articleCount: Int
    package let resourceCount: Int
    package let byteCount: Int
    package let uploadBytes: Int
    let blobs: [String: String]
    let reusable: Set<String>
    let rootTree: String
}

package struct PagesReceipt: Codable, Identifiable, Equatable, Sendable {
    package enum Status: String, Codable, Sendable {
        case staged, submitted, published, failed, conflict
    }

    package var id: String { commit }
    package let destination: PagesDestination
    package let website: URL
    package let fingerprint: String
    package let commit: String
    package let date: Date
    package var status: Status
    let base: String
    let siteTree: String
}
