import Foundation

public enum ArticleError: Error, Equatable, Sendable {
    case invalidStory, invalidLink, invalidNote, tooManyNotes, storyTooLarge, exportFailed
    case photoInArticle, staleRevision
}

public struct ArticlePhoto: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var caption: String

    public init(id: UUID, caption: String = "") {
        self.id = id
        self.caption = caption
    }
}

public struct ArticleSource: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var title = ""
    public var excerpt = ""
    public var link = ""

    public init() {}

    public func validate() throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              title.utf8.count <= 300, excerpt.utf8.count <= 2_000,
              !title.contains("\0"), !excerpt.contains("\0") else { throw ArticleError.invalidStory }
        if !link.isEmpty, StoryWebLink.url(link) == nil { throw ArticleError.invalidLink }
    }
}

public struct Article: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public let attemptID: UUID
    public var title: String
    public var story = StoryDocument(runs: [])
    public var photos: [ArticlePhoto] = []
    public var sources: [ArticleSource] = []
    public var revision = UUID()
    package var generatedTags: [String]?
    package var tags: [String] {
        let manual = story.manualTags
        return manual.isEmpty ? generatedTags ?? [] : manual
    }
    package var createdAt: Date?

    public init(attemptID: UUID, title: String) {
        self.attemptID = attemptID
        self.title = title
    }

    public func validate(attemptPhotoIDs: Set<UUID>, limits: StoryLimits) throws {
        let photoIDs = Set(photos.map(\.id))
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              title.utf8.count <= 500, !title.contains("\0"),
              createdAt?.timeIntervalSinceReferenceDate.isFinite != false,
              generatedTags.map({ $0.count <= ArticleTags.generatedLimit && ArticleTags.normalized($0) == $0 }) != false,
              photoIDs.count == photos.count, photoIDs.isSubset(of: attemptPhotoIDs),
              Set(sources.map(\.id)).count == sources.count, sources.count <= 12,
              photos.allSatisfy({ $0.caption.utf8.count <= 1_000 && !$0.caption.contains("\0") }) else {
            throw ArticleError.invalidStory
        }
        for source in sources { try source.validate() }
        try story.validate(photoIDs: photoIDs, limits: limits)
        guard try PropertyListEncoder().encode(self).count <= limits.documentBytes else {
            throw ArticleError.storyTooLarge
        }
    }
}

// Render inputs are ephemeral. The stored Article refers to archive photo IDs.
public struct StoryPhoto: Sendable, Identifiable {
    public let id: UUID
    public let data: Data
    public var caption: String

    public init(id: UUID, data: Data, caption: String = "") {
        self.id = id
        self.data = data
        self.caption = caption
    }
}

public struct ArticleCanvasDraft: Sendable {
    public let title: String
    public let story: StoryDocument
    public let images: [StoryPhoto]

    public init(title: String, story: StoryDocument, images: [StoryPhoto]) {
        self.title = title
        self.story = story
        self.images = images
    }
}
