import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import FilamentLabCore

public struct PrintPhoto: Codable, Identifiable, Sendable {
    public let id: UUID
    public let bytes: Data
    public let digest: Data
    private(set) var originalName: String?

    private enum CodingKeys: String, CodingKey { case id, bytes, digest }

    public init(bytes: Data, configuration: Configuration) throws {
        try self.init(bytes: bytes, configuration: configuration, originalName: nil)
    }

    private init(bytes: Data, configuration: Configuration, originalName: String?) throws {
        guard bytes.count <= configuration.photoBytes else { throw ArchiveError.tooLarge }
        guard let source = Self.source(bytes),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= configuration.photoPixels / height,
              Self.thumbnail(source, maxSize: 64) != nil,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { throw ArchiveError.invalidPhoto }
        self.id = UUID()
        self.bytes = bytes
        self.digest = Data(SHA256.hash(data: bytes))
        self.originalName = originalName
    }

    init(id: UUID, bytes: Data, digest: Data) {
        self.id = id
        self.bytes = bytes
        self.digest = digest
        self.originalName = nil
    }

    public static func read(_ url: URL, configuration: Configuration) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let name = url.lastPathComponent
        return try Self(bytes: LocalFiles.read(url, maxBytes: configuration.photoBytes),
                        configuration: configuration,
                        originalName: LocalFiles.isFileName(name) ? name : nil)
    }

    func verify(configuration: Configuration) throws {
        let validated = try Self(bytes: bytes, configuration: configuration)
        guard validated.digest == digest else { throw ArchiveError.invalidBackup }
    }

    public func thumbnail(maxSize: Int) -> CGImage? {
        Self.source(bytes).flatMap { Self.thumbnail($0, maxSize: maxSize) }
    }

    func downloadName(savedName: String?, configuration: Configuration) throws -> String {
        guard (try? verify(configuration: configuration)) != nil,
              let source = Self.source(bytes),
              let identifier = CGImageSourceGetType(source),
              let suffix = UTType(identifier as String)?.preferredFilenameExtension else {
            throw ArchiveError.invalidPhoto
        }
        if let savedName, LocalFiles.isFileName(savedName) { return savedName }
        return "Photo-\(id.uuidString.prefix(8)).\(suffix)"
    }

    private static func source(_ bytes: Data) -> CGImageSource? {
        let supported: [UTType] = [.jpeg, .png, .heic, .heif, .tiff]
        guard let source = CGImageSourceCreateWithData(bytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source), supported.contains(where: { $0.identifier == type as String }),
              CGImageSourceGetCount(source) == 1 else { return nil }
        return source
    }

    private static func thumbnail(_ source: CGImageSource, maxSize: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceThumbnailMaxPixelSize: maxSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true
        ] as CFDictionary)
    }
}
