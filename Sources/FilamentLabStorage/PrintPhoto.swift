import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import FilamentLabCore

public struct PrintPhoto: Codable, Identifiable, Sendable {
    public let id: UUID
    public let bytes: Data
    public let digest: Data

    public init(bytes: Data, configuration: Configuration) throws {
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
    }

    init(id: UUID, bytes: Data, digest: Data) {
        self.id = id
        self.bytes = bytes
        self.digest = digest
    }

    public static func read(_ url: URL, configuration: Configuration) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Self(bytes: LocalFiles.read(url, maxBytes: configuration.photoBytes),
                        configuration: configuration)
    }

    func verify(configuration: Configuration) throws {
        let validated = try Self(bytes: bytes, configuration: configuration)
        guard validated.digest == digest else { throw ArchiveError.invalidBackup }
    }

    public func thumbnail(maxSize: Int) -> CGImage? {
        Self.source(bytes).flatMap { Self.thumbnail($0, maxSize: maxSize) }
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
