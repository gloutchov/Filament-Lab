// Adapted from Dream Atlas v0.23.0 under Apache-2.0. See NOTICE.

import Foundation

public enum StoryAlignment: String, CaseIterable, Codable, Sendable {
    case left, center, right, justified
}

public enum StoryImagePlacement: String, CaseIterable, Codable, Sendable {
    case block, left, right
}

public enum StoryBaseline: String, Codable, Sendable {
    case normal, superscript, subscriptText
}

public struct StoryStyle: Codable, Equatable, Sendable {
    public static let fontSizes = 8...72

    public var bold = false
    public var italic = false
    public var underline = false
    public var quote = false
    public var alignment: StoryAlignment = .left
    public var baseline: StoryBaseline = .normal
    public var fontSize: Int?
    public var link: String?

    public init() {}
}

public struct StoryNote: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var text: String

    public init(id: UUID = UUID(), text: String) {
        self.id = id
        self.text = text
    }
}

public enum StoryRun: Codable, Equatable, Sendable {
    case text(String, StoryStyle)
    case image(UUID)
    case note(StoryNote)
}

public struct StoryDocument: Codable, Equatable, Sendable {
    private(set) public var version = 1
    public let runs: [StoryRun]
    private let imagePlacements: [UUID: StoryImagePlacement]?

    public init(runs: [StoryRun], imagePlacements: [UUID: StoryImagePlacement] = [:]) {
        self.runs = runs
        let positioned = imagePlacements.filter { $0.value != .block }
        self.imagePlacements = positioned.isEmpty ? nil : positioned
    }

    public func placement(of imageID: UUID) -> StoryImagePlacement {
        imagePlacements?[imageID] ?? .block
    }

    package func replacingRuns(_ runs: [StoryRun]) -> Self {
        Self(runs: runs, imagePlacements: imagePlacements ?? [:])
    }

    // Place photos already in the article after new prose, retaining their order and alignment.
    package func replacingProse(with draft: StoryDocument) -> Self {
        var result = draft.runs
        for run in runs {
            if case .image = run {
                if !result.isEmpty { result.append(.text("\n\n", StoryStyle())) }
                result.append(run)
            }
        }
        return Self(runs: result, imagePlacements: imagePlacements ?? [:])
    }

    public static func legacy(body: String, images: [StoryPhoto]) -> Self {
        var runs: [StoryRun] = body.isEmpty ? [] : [.text(body, StoryStyle())]
        for image in images {
            if !runs.isEmpty { runs.append(.text("\n", StoryStyle())) }
            runs.append(.image(image.id))
        }
        return Self(runs: runs)
    }

    public var plainText: String {
        runs.compactMap { run in
            if case let .text(text, _) = run { return text }
            return nil
        }.joined()
    }

    public var notes: [StoryNote] {
        runs.compactMap { run in
            if case let .note(note) = run { return note }
            return nil
        }
    }

    public func validate(photoIDs: Set<UUID>, limits: StoryLimits) throws {
        guard version == 1, runs.count <= 20_000, plainText.utf8.count <= limits.documentBytes else { throw ArticleError.invalidStory }
        var imageIDs: Set<UUID> = []
        var noteIDs: Set<UUID> = []
        for run in runs {
            switch run {
            case let .text(text, style):
                guard !text.contains("\0"), !text.contains("\u{fffc}") else { throw ArticleError.invalidStory }
                if let size = style.fontSize, !StoryStyle.fontSizes.contains(size) { throw ArticleError.invalidStory }
                if let link = style.link, StoryWebLink.url(link) == nil { throw ArticleError.invalidLink }
            case let .image(id):
                guard imageIDs.insert(id).inserted else { throw ArticleError.invalidStory }
            case let .note(note):
                guard noteIDs.insert(note.id).inserted else { throw ArticleError.invalidStory }
                guard !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      note.text.utf8.count <= limits.noteBytes else { throw ArticleError.invalidNote }
            }
        }
        guard imageIDs == photoIDs,
              imagePlacements?.keys.allSatisfy(imageIDs.contains) != false else { throw ArticleError.invalidStory }
        guard noteIDs.count <= limits.noteCount else { throw ArticleError.tooManyNotes }
    }

    public func encoded(limits: StoryLimits) throws -> Data {
        let data = try PropertyListEncoder().encode(self)
        guard data.count <= limits.documentBytes else { throw ArticleError.storyTooLarge }
        return data
    }

    public static func decode(_ data: Data, images: [StoryPhoto], limits: StoryLimits) throws -> Self {
        guard data.count <= limits.documentBytes else { throw ArticleError.storyTooLarge }
        let story = try PropertyListDecoder().decode(Self.self, from: data)
        try story.validate(photoIDs: Set(images.map(\.id)), limits: limits)
        return story
    }
}

public enum StoryWebLink {
    public static func url(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= 4096,
              text.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
              let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil else { return nil }
        return components.url
    }
}
