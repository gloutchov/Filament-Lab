import Foundation
import Observation
import FilamentLabCore
import FilamentLabStorage
import FilamentLabAI

enum WikiWorkspaceError: Error { case stale }

@MainActor @Observable
final class TechnicalWikiWorkspace {
    let model: PrintModel
    let store: PrintStore
    let limits: WikiLimits
    private(set) var journal: TechnicalWiki
    private(set) var current: [UUID: WikiSource] = [:]
    private(set) var available: [WikiSource] = []
    private(set) var turns: [Turn] = []
    private(set) var ready = false

    struct Turn: Identifiable {
        let id = UUID()
        let question: String
        let result: WikiSearchResult
        var selected: [WikiHit]?
        var generationLimited = false
    }

    init(model: PrintModel, store: PrintStore, limits: WikiLimits) {
        self.model = model
        self.store = store
        self.limits = limits
        journal = TechnicalWiki(modelID: model.id)
    }

    func load() throws {
        journal = try store.technicalWiki(for: model.id)
        try reloadCurrent()
        ready = true
    }

    func reloadCurrent() throws {
        available = try store.technicalSources(for: model.id)
        current = Dictionary(uniqueKeysWithValues: available.map { ($0.record.attemptID, $0) })
    }

    func status(_ source: WikiSource) -> WikiSourceStatus {
        .init(source: source, current: current[source.record.attemptID])
    }

    var uncollected: [WikiSource] {
        let saved = Set(journal.sources.map(\.reference))
        return available.filter { !saved.contains($0.reference) }
    }

    var citationSources: [WikiSource] {
        journal.sources + uncollected.filter { !$0.record.archived }
    }

    func ingest(_ selected: Set<WikiReference>) throws {
        journal = try store.ingestTechnicalSources(modelID: model.id, selected: selected)
        try reloadCurrent()
    }

    func verify() throws {
        try reloadCurrent()
        try persist { $0.record(.maintenance, sources: []) }
    }

    @discardableResult
    func search(_ question: String) throws -> Turn {
        try reloadCurrent()
        let result = try WikiSearch.search(question, sources: available, limits: limits)
        let saved = Set(journal.sources.map(\.reference))
        try persist { $0.record(.query, sources: result.references.filter(saved.contains)) }
        let turn = Turn(question: question, result: result)
        turns.append(turn)
        return turn
    }

    func requireCurrent(_ hits: [WikiHit]) throws {
        try reloadCurrent()
        guard hits.allSatisfy({ status($0.source) == .current }) else { throw WikiWorkspaceError.stale }
    }

    func applySelection(_ selected: [WikiHit], for turnID: UUID, request: WikiAIRequest) throws {
        try requireCurrent(request.hits)
        guard let index = turns.firstIndex(where: { $0.id == turnID }) else { throw WikiWorkspaceError.stale }
        turns[index].selected = selected
        turns[index].generationLimited = request.limited
    }

    func save(_ note: WikiNote) throws {
        try reloadCurrent()
        let saved = Set(journal.sources.map(\.reference))
        let pending = Set(note.sources).subtracting(saved)
        let newSources = available.filter { !$0.record.archived && pending.contains($0.reference) }
        guard newSources.count == pending.count else { throw WikiWorkspaceError.stale }
        try persist {
            $0.ingest(newSources)
            try $0.save(note)
        }
    }
    func delete(_ note: WikiNote) throws { try persist { $0.deleteNote(note.id) } }

    private func persist(_ mutate: (inout TechnicalWiki) throws -> Void) throws {
        var next = journal
        try mutate(&next)
        try store.saveTechnicalWiki(next, replacing: journal.events.last?.id)
        journal = next
    }
}
