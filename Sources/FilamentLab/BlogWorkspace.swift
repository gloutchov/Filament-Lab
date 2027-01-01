import Foundation
import Observation
import FilamentLabCore
import FilamentLabStorage
import FilamentLabPublishing

@MainActor @Observable
final class BlogWorkspace {
    let store: PrintStore
    let limits: BlogLimits
    var drafts: [BlogPost] = []
    var choices: [UUID: BlogSelection] = [:] {
        didSet {
            if choices != oldValue { invalidate() }
            if Set(choices.keys) != Set(oldValue.keys) {
                includeOmissions = false
                includePrevious = false
            }
        }
    }
    var batchPrintData = false

    func select(_ ids: [UUID], include: Bool) {
        choices = BlogSelection.selecting(ids, include: include, printData: batchPrintData, in: choices)
    }

    func setBatchPrintData(_ include: Bool) {
        batchPrintData = include
        choices = BlogSelection.applyingPrintData(include, to: choices)
    }

    var includeOmissions = false {
        didSet { if includeOmissions != oldValue { invalidate() } }
    }
    var includePrevious = false {
        didSet { if includePrevious != oldValue { invalidate() } }
    }
    private var history: [UUID: [BlogPost]] = [:]
    private var editionHistory: [UUID: [BlogPost]] = [:]
    private(set) var edition: BlogEdition?
    private(set) var receipts: [PagesReceipt] = []
    private var editionDrafts: [BlogPost] = []
    private var editionOmissions: [UUID: BlogOmission]?
    private var editionOptions: BlogPreferences.EditionOptions?
    private var italian = false
    private var generation: UInt64 = 0

    var canIncludeOmissions: Bool { !choices.isEmpty && choices.count < drafts.count }

    var canIncludePrevious: Bool {
        drafts.contains { choices[$0.id] != nil && (history[$0.attempt.modelID]?.count ?? 0) > 1 }
    }

    init(store: PrintStore, limits: BlogLimits) {
        self.store = store
        self.limits = limits
    }

    func load() throws {
        let posts = try availablePosts()
        drafts = posts.candidates
        history = posts.history
    }

    private func availablePosts() throws -> (candidates: [BlogPost], history: [UUID: [BlogPost]]) {
        let articles = try store.articles()
        let attempts = try store.contents().attempts
        return (BlogPost.candidates(articles: articles, attempts: attempts),
                BlogPost.history(articles: articles, attempts: attempts))
    }

    private func includedHistory(from posts: [UUID: [BlogPost]], selected: [BlogPost]) -> [UUID: [BlogPost]] {
        guard includePrevious && canIncludePrevious else { return [:] }
        let models = Set(selected.map(\.attempt.modelID))
        return posts.filter { models.contains($0.key) && $0.value.count > 1 }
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

    func render(text: InterfaceText, options: BlogPreferences.EditionOptions,
                progress: @escaping @Sendable (Int, Int) async -> Void) async throws {
        let currentGeneration = generation
        let selection = choices
        let selected = drafts.filter { selection[$0.id] != nil }
        guard !selected.isEmpty else { throw BlogError.empty }
        let available = try availablePosts()
        let current = available.candidates
        let currentByID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        let histories = includedHistory(from: available.history, selected: selected)
        guard histories == includedHistory(from: history, selected: selected) else { throw BlogError.stale }
        let inputs = try selected.flatMap { draft -> [BlogInput] in
            guard let choice = selection[draft.id], currentByID[draft.id] == draft else { throw BlogError.stale }
            let posts = histories[draft.attempt.modelID] ?? [draft]
            return posts.enumerated().map { index, post in
                let catalog = BlogCatalog(attempt: post.attempt, locale: text.language.locale)
                let attemptID = post.attempt.id
                let previous = index == 0 ? posts.dropFirst().map(\.id) : []
                return BlogInput(post: post, catalog: catalog, selection: choice,
                                 previousAttempts: previous, showOnHome: index == 0) { [store] id in
                    guard let photo = try await store.blogPhoto(id: id, attemptID: attemptID)
                    else { throw BlogError.photo }
                    return photo
                }
            }
        }
        let withOmissions = includeOmissions && canIncludeOmissions
        let omitted = withOmissions ? omissions(in: current, except: Set(selection.keys)) : nil
        if let omitted, omitted != omissions(in: drafts, except: Set(selection.keys)) { throw BlogError.stale }
        let sortedOmissions = current.compactMap { omitted?[$0.id] }
        let italian = text.language.usesItalian
        let limits = limits
        let parent = store.blogStagingParent
        let task = Task.detached(priority: .userInitiated) {
            try await BlogRenderer.render(inputs, omissions: sortedOmissions, authorURL: options.authorURL,
                                          title: options.title, italian: italian,
                                          limits: limits, parent: parent, progress: progress)
        }
        let result = try await withTaskCancellationHandler(operation: {
            try await task.value
        }, onCancel: { task.cancel() })
        try Task.checkCancellation()
        let refreshed = try availablePosts()
        let refreshedByID = Dictionary(uniqueKeysWithValues: refreshed.candidates.map { ($0.id, $0) })
        guard generation == currentGeneration,
              selected.allSatisfy({ refreshedByID[$0.id] == $0 }),
              histories == includedHistory(from: refreshed.history, selected: selected),
              omitted.map({ $0 == omissions(in: refreshed.candidates, except: Set(selection.keys)) }) != false
        else { throw BlogError.stale }
        editionDrafts = selected
        editionHistory = histories
        editionOmissions = omitted
        editionOptions = options
        self.italian = italian
        edition = result
    }

    func currentEdition(text: InterfaceText, options: BlogPreferences.EditionOptions) throws -> BlogEdition {
        guard let edition, italian == text.language.usesItalian, editionOptions == options else {
            invalidate()
            throw BlogError.stale
        }
        let current = try availablePosts()
        let currentByID = Dictionary(uniqueKeysWithValues: current.candidates.map { ($0.id, $0) })
        guard editionHistory == includedHistory(from: current.history, selected: editionDrafts),
              editionDrafts.allSatisfy({ currentByID[$0.id] == $0 }),
              editionOmissions.map({ $0 == omissions(in: current.candidates, except: Set(choices.keys)) }) != false
        else {
            invalidate()
            throw BlogError.stale
        }
        return edition
    }

    private func omissions(in posts: [BlogPost], except selected: Set<UUID>) -> [UUID: BlogOmission] {
        Dictionary(uniqueKeysWithValues: posts.filter { !selected.contains($0.id) }.map {
            ($0.id, BlogOmission(title: $0.article.title, datePrinted: $0.datePrinted))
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
