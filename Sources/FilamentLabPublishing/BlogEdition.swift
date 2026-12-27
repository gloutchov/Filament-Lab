import CryptoKit
import Foundation
import FilamentLabCore

package enum BlogError: Error, Equatable {
    case empty, tooLarge, photo, privateText, stale, invalidDestination, destinationChanged
    case unmanagedFiles, authorization, service, network
}

package struct BlogSelection: Equatable, Sendable {
    package var includePrintData = false
    package var includeEmpty = false
    package var showReadings = false
    package var fields: Set<String> = []
    package var excludedPhotos: Set<UUID> = []
    package init() {}
}

package struct BlogInput: Sendable {
    let article: Article
    let images: [StoryPhoto]
    let sheet: StorySheet?

    package init(article: Article, images: [StoryPhoto], catalog: BlogCatalog, selection: BlogSelection) {
        self.article = article
        self.images = images.filter { !selection.excludedPhotos.contains($0.id) }
        self.sheet = catalog.sheet(for: selection)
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

    package func resource(at url: URL) -> (Data, String)? {
        guard url.scheme == "filament-preview", url.host == "edition", url.query == nil,
              url.user == nil, url.password == nil, url.port == nil,
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath,
              path.hasPrefix("/") else { return nil }
        let key = String(path.dropFirst())
        guard Self.validPath(key), let contents = files[key] else { return nil }
        let type = switch key {
        case "index.html": "text/html"
        case "theme.css": "text/css"
        default: "image/jpeg"
        }
        guard key == "index.html" || key == "theme.css" || key.hasPrefix("photo-") else { return nil }
        return (contents, type)
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func validPath(_ name: String) -> Bool {
        [".nojekyll", "index.html", "edition.json", "theme.css"].contains(name)
            || name.range(of: #"^photo-[0-9]+-[0-9]+\.jpg$"#, options: .regularExpression) != nil
    }
}
