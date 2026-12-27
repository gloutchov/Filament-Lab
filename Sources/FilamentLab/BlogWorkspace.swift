import Foundation
import Observation
import FilamentLabCore
import FilamentLabStorage
import FilamentLabPublishing

@MainActor @Observable
final class BlogWorkspace {
    struct Draft: Identifiable, Equatable, Sendable {
        let article: Article
        let attempt: PrintAttempt
        var id: UUID { article.id }
        var year: Int? {
            article.createdAt.map { Calendar(identifier: .gregorian).component(.year, from: $0) }
        }
    }

    let store: PrintStore
    let limits: BlogLimits
    var drafts: [Draft] = []
    var choices: [UUID: BlogSelection] = [:] {
        didSet {
            if choices != oldValue { invalidate() }
            if Set(choices.keys) != Set(oldValue.keys) { includeOmissions = false }
        }
    }
    var includeOmissions = false {
        didSet { if includeOmissions != oldValue { invalidate() } }
    }
    private(set) var edition: BlogEdition?
    private(set) var receipts: [PagesReceipt] = []
    private var editionDrafts: [Draft] = []
    private var editionOmissions: [UUID: BlogOmission]?
    private var editionAuthorURL: URL?
    private var italian = false
    private var generation: UInt64 = 0

    var canIncludeOmissions: Bool { !choices.isEmpty && choices.count < drafts.count }

    init(store: PrintStore, limits: BlogLimits) {
        self.store = store
        self.limits = limits
    }

    func load() throws {
        let attempts = Dictionary(uniqueKeysWithValues: try store.contents().attempts.map { ($0.id, $0) })
        drafts = try store.articles().compactMap { article in
            attempts[article.attemptID].map { Draft(article: article, attempt: $0) }
        }.sorted {
            let lhs = $0.article.createdAt ?? .distantPast
            let rhs = $1.article.createdAt ?? .distantPast
            if lhs != rhs { return lhs > rhs }
            let order = $0.article.title.localizedStandardCompare($1.article.title)
            return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
        }
    }

    func invalidate() {
        edition = nil
        generation &+= 1
    }

    func loadReceipts() throws {
        if let file = try store.blogHistory() {
            receipts = try JSONDecoder().decode([PagesReceipt].self, from: file)
        } else {
            receipts = []
        }
    }

    func render(text: InterfaceText, authorURL: URL?) async throws {
        let currentGeneration = generation
        let selection = choices
        let selected = drafts.filter { selection[$0.id] != nil }
        guard !selected.isEmpty else { throw BlogError.empty }
        guard selected.count <= limits.articles else { throw BlogError.tooLarge }
        let attempts = Dictionary(uniqueKeysWithValues: try store.contents().attempts.map { ($0.id, $0) })
        let inputs = try selected.map { draft in
            guard let choice = selection[draft.id],
                  try store.article(for: draft.attempt.id)?.revision == draft.article.revision,
                  attempts[draft.attempt.id] == draft.attempt else { throw BlogError.stale }
            let photos = try store.photos(for: draft.attempt.id)
            let byID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
            let images = try draft.article.photos.map { item in
                guard let photo = byID[item.id] else { throw BlogError.photo }
                return StoryPhoto(id: photo.id, data: photo.bytes)
            }
            let catalog = BlogCatalog(attempt: draft.attempt, locale: text.language.locale)
            return BlogInput(article: draft.article, images: images, catalog: catalog, selection: choice)
        }
        let withOmissions = includeOmissions && canIncludeOmissions
        let omitted = withOmissions ? omissions(in: drafts.map(\.article), except: Set(selection.keys)) : nil
        let sortedOmissions = drafts.compactMap { omitted?[$0.id] }
        let italian = text.language.usesItalian
        let limits = limits
        let task = Task.detached(priority: .userInitiated) {
            try BlogRenderer.render(inputs, omissions: sortedOmissions, authorURL: authorURL, italian: italian, limits: limits)
        }
        let result = try await withTaskCancellationHandler(operation: {
            try await task.value
        }, onCancel: { task.cancel() })
        try Task.checkCancellation()
        guard generation == currentGeneration else { throw BlogError.stale }
        editionDrafts = selected
        editionOmissions = omitted
        editionAuthorURL = authorURL
        self.italian = italian
        edition = result
    }

    func currentEdition(text: InterfaceText, authorURL: URL?) throws -> BlogEdition {
        guard let edition, italian == text.language.usesItalian, editionAuthorURL == authorURL else {
            invalidate()
            throw BlogError.stale
        }
        let attempts = Dictionary(uniqueKeysWithValues: try store.contents().attempts.map { ($0.id, $0) })
        for draft in editionDrafts {
            guard try store.article(for: draft.attempt.id)?.revision == draft.article.revision,
                  attempts[draft.attempt.id] == draft.attempt else {
                invalidate()
                throw BlogError.stale
            }
        }
        if let editionOmissions,
           try omissions(in: store.articles(), except: Set(choices.keys)) != editionOmissions {
            invalidate()
            throw BlogError.stale
        }
        return edition
    }

    private func omissions(in articles: [Article], except selected: Set<UUID>) -> [UUID: BlogOmission] {
        Dictionary(uniqueKeysWithValues: articles.filter { !selected.contains($0.id) }.map {
            ($0.id, BlogOmission(title: $0.title, createdAt: $0.createdAt))
        })
    }

    func record(_ receipt: PagesReceipt) throws {
        var next = receipts
        if let index = next.firstIndex(where: { $0.id == receipt.id }) { next[index] = receipt }
        else { next.insert(receipt, at: 0) }
        if next.count > 200 { next.removeLast(next.count - 200) }
        try store.saveBlogHistory(JSONEncoder().encode(next))
        receipts = next
    }
}
