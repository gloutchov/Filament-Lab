import Foundation
import SwiftData
import FilamentLabCore

extension PrintStore {
    private typealias WikiRecord = TechnicalArchiveSchema.WikiRecord

    package func technicalWiki(for modelID: UUID) throws -> TechnicalWiki {
        try wikiRecord(for: modelID).map(decodeWiki) ?? TechnicalWiki(modelID: modelID)
    }

    package func technicalSources(for modelID: UUID) throws -> [WikiSource] {
        let contents = try contents()
        guard let model = contents.models.first(where: { $0.id == modelID }) else { throw ArchiveError.invalidEntry }
        let note = try comparisonNote(for: modelID)
        return try PrintComparison.attempts(for: modelID, in: contents.attempts).map {
            try WikiSource(model: model, attempt: $0, comparison: note)
        }
    }

    package func memorySources() throws -> [WikiSource] {
        let archive = try contents()
        let models = Dictionary(uniqueKeysWithValues: archive.models.map { ($0.id, $0) })
        let posts = Dictionary(uniqueKeysWithValues: try articles().map { ($0.attemptID, $0) })
        let notes = Dictionary(uniqueKeysWithValues: try comparisonNotes().map { ($0.modelID, $0) })
        return try archive.attempts.sorted {
            ($0.date ?? .distantPast, $0.id.uuidString) > ($1.date ?? .distantPast, $1.id.uuidString)
        }.map { attempt in
            guard let model = models[attempt.modelID] else { throw ArchiveError.invalidEntry }
            return try WikiSource(model: model, attempt: attempt, comparison: notes[model.id],
                                  article: posts[attempt.id], includeMemory: true)
        }
    }

    @discardableResult
    package func ingestTechnicalSources(modelID: UUID, selected: Set<WikiReference>) throws -> TechnicalWiki {
        let sources = try technicalSources(for: modelID).filter { selected.contains($0.reference) }
        guard sources.count == selected.count, !sources.isEmpty else { throw ArchiveError.invalidEntry }
        var journal = try technicalWiki(for: modelID)
        let previous = journal.events.last?.id
        journal.ingest(sources)
        try saveTechnicalWiki(journal, replacing: previous)
        return journal
    }

    package func saveTechnicalWiki(_ wiki: TechnicalWiki, replacing previous: UUID?) throws {
        guard try contents().models.contains(where: { $0.id == wiki.modelID }) else { throw ArchiveError.invalidEntry }
        let current = try technicalWiki(for: wiki.modelID)
        guard current.events.last?.id == previous,
              wiki.sources.starts(with: current.sources), wiki.events.starts(with: current.events)
        else { throw ArchiveError.invalidEntry }
        try transaction {
            try putWiki(wiki)
            try validateBackupReferences()
        }
    }

    func deleteTechnicalWiki(for modelID: UUID) throws {
        if let row = try wikiRecord(for: modelID) { context.delete(row) }
    }

    func technicalWikis() throws -> [TechnicalWiki] {
        try context.fetch(FetchDescriptor<WikiRecord>()).map(decodeWiki)
    }

    func technicalWikiSizes() throws -> [Int] {
        try context.fetch(FetchDescriptor<WikiRecord>()).map { $0.payload.count }
    }

    func restoreTechnicalWikis(_ wikis: [TechnicalWiki]) throws {
        let keep = Set(wikis.map(\.modelID))
        for row in try context.fetch(FetchDescriptor<WikiRecord>()) where !keep.contains(row.modelID) {
            context.delete(row)
        }
        for wiki in wikis { try putWiki(wiki) }
    }

    private func wikiRecord(for modelID: UUID) throws -> WikiRecord? {
        var request = FetchDescriptor<WikiRecord>(predicate: #Predicate { $0.modelID == modelID })
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func decodeWiki(_ row: WikiRecord) throws -> TechnicalWiki {
        guard row.payload.count <= configuration.wikiLimits.journalBytes else { throw ArchiveError.tooLarge }
        let wiki = try PropertyListDecoder().decode(TechnicalWiki.self, from: row.payload)
        guard wiki.modelID == row.modelID else { throw ArchiveError.invalidEntry }
        try wiki.validate(limits: configuration.wikiLimits)
        return wiki
    }

    private func putWiki(_ wiki: TechnicalWiki) throws {
        try wiki.validate(limits: configuration.wikiLimits)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let payload = try encoder.encode(wiki)
        guard payload.count <= configuration.wikiLimits.journalBytes else { throw ArchiveError.tooLarge }
        if let row = try wikiRecord(for: wiki.modelID) { row.payload = payload }
        else { context.insert(WikiRecord(modelID: wiki.modelID, payload: payload)) }
    }
}
