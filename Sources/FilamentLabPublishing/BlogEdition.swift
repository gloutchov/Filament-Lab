import CryptoKit
import Foundation
import FilamentLabCore

package enum PagesOperation: Equatable, Sendable {
    case readSite, readBranch, readRepository, uploadEdition, createCommit, updateBranch, readBuilds, retryBuild
}

package enum BlogError: Error, Equatable {
    case empty, tooLarge, photo, privateText, stale, invalidDestination, destinationChanged
    case unmanagedFiles, authorization, service, network
    case pagesAccess(PagesOperation, status: Int)
}

package struct BlogSelection: Equatable, Sendable {
    package var includePrintData = false
    package var includeEmpty = false
    package var showReadings = false
    package var omittedFields: Set<String> = []
    package init() {}
}

package struct BlogInput: Sendable {
    let post: BlogPost
    let images: [StoryPhoto]
    let sheet: StorySheet?

    package init(post: BlogPost, images: [StoryPhoto], catalog: BlogCatalog, selection: BlogSelection) {
        self.post = post
        self.images = images
        self.sheet = catalog.sheet(for: selection)
    }
}

package struct BlogOmission: Equatable, Sendable {
    let title: String
    let datePrinted: Date?

    package init(title: String, datePrinted: Date?) {
        self.title = title
        self.datePrinted = datePrinted
    }
}

package enum BlogAuthorLink {
    package static func url(_ input: String) -> URL? {
        guard let url = StoryWebLink.url(input), url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(), host.contains("."), host.contains(where: \.isLetter),
              !host.hasSuffix(".local"), !host.hasSuffix(".localhost"), !host.contains(":"),
              host != "localhost", url.port == nil,
              url.query == nil, url.fragment == nil else { return nil }
        return url
    }
}

package struct BlogEdition: Sendable {
    package struct Resource: Codable, Equatable, Sendable {
        package let path: String
        package let sha256: String
        package let bytes: Int
    }

    package let files: [String: Data]
    package let resources: [Resource]
    package let fingerprint: String

    init(files: [String: Data], limits: BlogLimits) throws {
        guard files.keys.allSatisfy(Self.validPath), files["index.html"] != nil,
              files.count + 1 <= limits.assets, files.values.reduce(0, { $0 + $1.count }) <= limits.editionBytes
        else { throw BlogError.tooLarge }
        let resources = files.keys.sorted().map { path in
            let bytes = files[path, default: Data()]
            return Resource(path: path, sha256: Self.digest(bytes), bytes: bytes.count)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let manifest = try encoder.encode(resources)
        guard files.values.reduce(manifest.count, { $0 + $1.count }) <= limits.editionBytes else { throw BlogError.tooLarge }
        var publishedFiles = files
        publishedFiles["edition.json"] = manifest
        self.files = publishedFiles
        self.resources = resources
        self.fingerprint = Self.digest(manifest)
    }

    package func allowsNavigation(to url: URL) -> Bool {
        guard let key = key(from: url), Self.isPage(key) else { return false }
        return files[key] != nil
    }

    package func resource(at url: URL) -> (Data, String)? {
        guard let key = key(from: url), Self.validPath(key), let contents = files[key] else { return nil }
        if Self.isPage(key) { return (contents, "text/html") }
        if key == "theme.css" { return (contents, "text/css") }
        if key == "blog-logo.png" { return (contents, "image/png") }
        if Self.isImage(key) { return (contents, "image/jpeg") }
        return nil
    }

    private func key(from url: URL) -> String? {
        guard url.scheme == "filament-preview", url.host == "edition", url.query == nil,
              url.user == nil, url.password == nil, url.port == nil,
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath,
              path.hasPrefix("/") else { return nil }
        return String(path.dropFirst())
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func validPath(_ name: String) -> Bool {
        [".nojekyll", "edition.json", "theme.css", "blog-logo.png"].contains(name) || isPage(name) || isImage(name)
    }

    private static func isPage(_ name: String) -> Bool {
        ["index.html", "missed.html"].contains(name)
            || name.range(of: #"^post-[0-9]+\.html$"#, options: .regularExpression) != nil
    }

    private static func isImage(_ name: String) -> Bool {
        name.range(of: #"^(?:photo-[0-9]+-[0-9]+|cover-[0-9]+)\.jpg$"#, options: .regularExpression) != nil
    }
}
