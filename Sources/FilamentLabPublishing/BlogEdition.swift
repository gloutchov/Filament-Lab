import CryptoKit
import Darwin
import Foundation
import FilamentLabCore

package enum PagesOperation: Equatable, Sendable {
    case readSite, readBranch, readRepository, uploadEdition, createCommit, updateBranch, readBuilds, retryBuild
}

package enum BlogError: Error, Equatable {
    case empty, tooLarge, photo, privateText, stale, invalidDestination, destinationChanged
    case unmanagedFiles, authorization, service, network, diskSpace, workspace, exportExists, invalidExportName, invalidTitle
    case customDomainFile
    case pagesLimit(PagesSizeLimit), rateLimited
    case pagesAccess(PagesOperation, status: Int)
}

package struct BlogSelection: Equatable, Sendable {
    package var includePrintData = false
    package var includeEmpty = false
    package var showReadings = false
    package var omittedFields: Set<String> = []
    package init() {}

    // New choices are driven by the explicit batch option, never by list focus.
    package static func selecting(_ ids: [UUID], include: Bool, printData: Bool,
                                  in choices: [UUID: Self]) -> [UUID: Self] {
        var next = choices
        for id in ids {
            if include {
                if next[id] == nil {
                    var choice = Self()
                    choice.includePrintData = printData
                    next[id] = choice
                }
            } else {
                next[id] = nil
            }
        }
        return next
    }

    package static func applyingPrintData(_ include: Bool, to choices: [UUID: Self]) -> [UUID: Self] {
        choices.mapValues { choice in
            var next = choice
            next.includePrintData = include
            return next
        }
    }
}

package struct BlogInput: Sendable {
    let post: BlogPost
    let readPhoto: @Sendable (UUID) async throws -> Data
    let sheet: StorySheet?
    let previousAttempts: [UUID]
    let showOnHome: Bool

    package init(post: BlogPost, catalog: BlogCatalog, selection: BlogSelection,
                 previousAttempts: [UUID] = [], showOnHome: Bool = true,
                 readPhoto: @escaping @Sendable (UUID) async throws -> Data) {
        self.post = post
        self.readPhoto = readPhoto
        self.sheet = catalog.sheet(for: selection)
        self.previousAttempts = previousAttempts
        self.showOnHome = showOnHome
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

package enum BlogTitle {
    package static func defaultName(italian: Bool) -> String { italian ? "Diario di Stampa" : "Print journal" }

    package static func normalized(_ raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.utf8.count <= 500, !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw BlogError.invalidTitle }
        _ = try BlogMarkup.copy(name)
        return name
    }
}

package struct BlogEdition: Sendable {
    package struct Resource: Codable, Equatable, Sendable {
        package let path: String
        package let sha256: String
        package let bytes: Int
    }

    private let staging: BlogStaging
    private let byPath: [String: Resource]
    package let id = UUID()
    package let resources: [Resource]
    package let files: [Resource]
    package let fingerprint: String
    package let byteCount: Int
    package let title: String
    package let postTitles: [String]
    package var postCount: Int { postTitles.count }

    init(staging: BlogStaging, resources: [Resource], title: String, postTitles: [String]) throws {
        guard resources.allSatisfy({ Self.validPath($0.path) && $0.path != "edition.json" }),
              Set(resources.map(\.path)).count == resources.count,
              resources.contains(where: { $0.path == "index.html" }) else { throw BlogError.workspace }
        let ordered = resources.sorted { $0.path < $1.path }
        let writer = try staging.writer("edition.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try writer.append("[")
        for (index, resource) in ordered.enumerated() {
            if index > 0 { try writer.append(",") }
            try writer.append(encoder.encode(resource))
        }
        try writer.append("]")
        let manifest = try writer.finish()
        let files = (ordered + [manifest]).sorted { $0.path < $1.path }
        self.staging = staging
        self.byPath = Dictionary(uniqueKeysWithValues: files.map { ($0.path, $0) })
        self.resources = ordered
        self.files = files
        self.fingerprint = manifest.sha256
        self.byteCount = files.reduce(0) { $0 + $1.bytes }
        self.title = title
        self.postTitles = postTitles
    }

    package static func recover(in directory: URL) throws { try BlogStaging.recover(in: directory) }

    package func allowsNavigation(to url: URL) -> Bool {
        guard let key = key(from: url), Self.isPage(key) else { return false }
        return byPath[key] != nil
    }

    package func resource(at url: URL) -> (Data, String)? {
        guard let key = key(from: url), let type = Self.contentType(key),
              let data = try? contents(of: key) else { return nil }
        return (data, type)
    }

    private static func contentType(_ path: String) -> String? {
        if isPage(path) { return "text/html" }
        if path == "theme.css" { return "text/css" }
        if path == "blog-logo.png" { return "image/png" }
        if isImage(path) { return "image/jpeg" }
        return nil
    }

    package func contents(of path: String) throws -> Data {
        guard let resource = byPath[path] else { throw BlogError.stale }
        var result = Data()
        try read(resource) { result.append($0) }
        return result
    }

    func gitBlobID(for resource: Resource) throws -> String {
        var hash = Insecure.SHA1()
        hash.update(data: Data("blob \(resource.bytes)\0".utf8))
        try read(resource) { hash.update(data: $0) }
        return Self.hex(hash.finalize())
    }

    func read(_ resource: Resource, consume: (Data) throws -> Void) throws {
        guard byPath[resource.path] == resource else { throw BlogError.stale }
        let url = staging.directory.appendingPathComponent(resource.path)
        let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard descriptor >= 0 else { throw BlogError.stale }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_uid == geteuid(), info.st_nlink == 1, info.st_size == resource.bytes
        else { throw BlogError.stale }
        var hash = SHA256()
        var bytes = 0
        while bytes < resource.bytes {
            try autoreleasepool {
                try Task.checkCancellation()
                let count = min(resource.bytes - bytes, 64 * 1024)
                guard let chunk = try handle.read(upToCount: count), !chunk.isEmpty else { throw BlogError.stale }
                bytes += chunk.count
                hash.update(data: chunk)
                try consume(chunk)
            }
        }
        let trailingBytes = try handle.read(upToCount: 1) ?? Data()
        guard trailingBytes.isEmpty, Self.hex(hash.finalize()) == resource.sha256 else { throw BlogError.stale }
    }

    private func key(from url: URL) -> String? {
        guard url.scheme == "filament-preview", url.host == "edition", url.query == nil,
              url.user == nil, url.password == nil, url.port == nil,
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath,
              path.hasPrefix("/") else { return nil }
        return String(path.dropFirst())
    }

    static func digest(_ data: Data) -> String { hex(SHA256.hash(data: data)) }

    static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func validPath(_ name: String) -> Bool {
        [".nojekyll", "edition.json", "theme.css", "blog-logo.png"].contains(name) || isPage(name) || isImage(name)
    }

    private static func isPage(_ name: String) -> Bool {
        ["index.html", "missed.html"].contains(name)
            || name.range(of: #"\Apost-[0-9]+\.html\z"#, options: .regularExpression) != nil
    }

    private static func isImage(_ name: String) -> Bool {
        name.range(of: #"\A(?:photo-[0-9]+-[0-9]+|cover-[0-9]+)\.jpg\z"#, options: .regularExpression) != nil
    }
}
