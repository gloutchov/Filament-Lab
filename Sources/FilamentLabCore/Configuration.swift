import Foundation

public struct Configuration: Codable, Sendable {
    public let windowWidth: Int
    public let windowHeight: Int
    public let photoBytes: Int
    public let photoPixels: Int
    public let photosPerAttempt: Int
    public let backupBytes: Int
    public let imports: ImportLimits
    private let story: StoryLimits?
    private let ai: LocalAILimits?
    private let draftLength: DraftLength?
    private let blog: BlogLimits?
    private let storyImages: StoryImageLimits?
    private let technicalWiki: WikiLimits?
    private let geometry: GeometryLimits?

    public var editorial: StoryLimits { story ?? .defaults }
    package var aiLimits: LocalAILimits { ai ?? .defaults }
    package var postLength: DraftLength { draftLength ?? .defaults }
    package var blogLimits: BlogLimits { blog ?? .defaults }
    package var wikiLimits: WikiLimits { technicalWiki ?? .defaults }
    package var geometryLimits: GeometryLimits { geometry ?? .defaults }
    package var imageLimits: StoryImageLimits { storyImages ?? .defaults }

    public static let defaults = Self(
        windowWidth: 1080, windowHeight: 720, photoBytes: 16 * 1024 * 1024,
        photoPixels: 60_000_000, photosPerAttempt: 12, backupBytes: 320 * 1024 * 1024, imports: ImportLimits(),
        story: .defaults, ai: .defaults, draftLength: .defaults, blog: .defaults, storyImages: .defaults, technicalWiki: .defaults,
        geometry: .defaults
    )

    public static func load(_ data: Data?) -> (configuration: Self, usedFallback: Bool) {
        guard let data, let decoded = try? JSONDecoder().decode(Self.self, from: data),
              (860...2400).contains(decoded.windowWidth),
              (600...1600).contains(decoded.windowHeight),
              (1024...32 * 1024 * 1024).contains(decoded.photoBytes),
              (10_000...100_000_000).contains(decoded.photoPixels),
              (1...24).contains(decoded.photosPerAttempt),
              (decoded.photoBytes + 65_536...384 * 1024 * 1024).contains(decoded.backupBytes),
              decoded.imports.isValid, decoded.blogLimits.isValid, decoded.imageLimits.isValid, decoded.postLength.isValid,
              decoded.wikiLimits.isValid, decoded.geometryLimits.isValid
        else { return (.defaults, true) }
        return (decoded, false)
    }
}
