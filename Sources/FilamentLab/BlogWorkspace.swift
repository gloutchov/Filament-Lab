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
    }

    let store: PrintStore
    let limits: BlogLimits
    var drafts: [Draft] = []
    var choices: [UUID: BlogSelection] = [:] {
        didSet { if choices != oldValue { edition = nil } }
    }
    private(set) var edition: BlogEdition?
    private(set) var receipts: [PagesReceipt] = []
    private var editionDrafts: [Draft] = []
    private var italian = false

    init(store: PrintStore, limits: BlogLimits) {
        self.store = store
        self.limits = limits
    }

    func load() throws {
        let attempts = Dictionary(uniqueKeysWithValues: try store.contents().attempts.map { ($0.id, $0) })
        drafts = try store.articles().compactMap { article in
            attempts[article.attemptID].map { Draft(article: article, attempt: $0) }
        }.sorted {
            let order = $0.article.title.localizedStandardCompare($1.article.title)
            return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
        }
    }

    func loadReceipts() throws {
        if let file = try store.blogHistory() {
            receipts = try JSONDecoder().decode([PagesReceipt].self, from: file)
        } else {
            receipts = []
        }
    }

    func render(text: InterfaceText) async throws {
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
            let images = try draft.article.photos.compactMap { item -> StoryPhoto? in
                guard !choice.excludedPhotos.contains(item.id) else { return nil }
                guard let photo = byID[item.id] else { throw BlogError.photo }
                return StoryPhoto(id: photo.id, data: photo.bytes)
            }
            let catalog = BlogCatalog(attempt: draft.attempt, locale: text.language.locale)
            return BlogInput(article: draft.article, images: images, catalog: catalog, selection: choice)
        }
        let italian = text.language.usesItalian
        let limits = limits
        let task = Task.detached(priority: .userInitiated) { try BlogRenderer.render(inputs, italian: italian, limits: limits) }
        let result = try await withTaskCancellationHandler(operation: {
            try await task.value
        }, onCancel: { task.cancel() })
        try Task.checkCancellation()
        guard choices == selection else { throw BlogError.stale }
        editionDrafts = selected
        self.italian = italian
        edition = result
    }

    func currentEdition(text: InterfaceText) throws -> BlogEdition {
        guard let edition, italian == text.language.usesItalian else { throw BlogError.stale }
        let attempts = Dictionary(uniqueKeysWithValues: try store.contents().attempts.map { ($0.id, $0) })
        for draft in editionDrafts {
            guard try store.article(for: draft.attempt.id)?.revision == draft.article.revision,
                  attempts[draft.attempt.id] == draft.attempt else {
                self.edition = nil
                throw BlogError.stale
            }
        }
        return edition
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
