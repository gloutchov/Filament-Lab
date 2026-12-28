import Foundation

package struct WikiLimits: Codable, Sendable {
    package let revisions: Int
    package let factsPerSource: Int
    package let notes: Int
    package let events: Int
    package let questionBytes: Int
    package let contextBytes: Int
    package let candidateFacts: Int
    package let journalBytes: Int

    package static let defaults = Self(revisions: 300, factsPerSource: 128, notes: 100, events: 3_000,
                                      questionBytes: 1_000, contextBytes: 8_000, candidateFacts: 20,
                                      journalBytes: 4 * 1024 * 1024)

    var isValid: Bool {
        (3...2_000).contains(revisions) && (15...512).contains(factsPerSource) &&
        (1...500).contains(notes) && (100...20_000).contains(events) &&
        (100...4_000).contains(questionBytes) && (1_000...16_000).contains(contextBytes) &&
        (3...50).contains(candidateFacts) && (256_000...16 * 1024 * 1024).contains(journalBytes)
    }
}

package struct WikiNote: Codable, Equatable, Identifiable, Sendable {
    package let id: UUID
    package let title: String
    package let body: String
    package let sources: [WikiReference]

    package init(id: UUID = UUID(), title: String, body: String, sources: [WikiReference]) {
        self.id = id
        self.title = title
        self.body = body
        self.sources = sources
    }
}

package struct WikiEvent: Codable, Equatable, Identifiable, Sendable {
    package enum Kind: String, Codable, Sendable { case ingest, query, maintenance, note, deleteNote }
    package let id: UUID
    package let date: Date
    package let kind: Kind
    package let sources: [WikiReference]

    init(kind: Kind, sources: [WikiReference]) {
        id = UUID()
        date = .now
        self.kind = kind
        self.sources = sources
    }
}

package struct TechnicalWiki: Codable, Equatable, Sendable {
    package let modelID: UUID
    package private(set) var sources: [WikiSource] = []
    package private(set) var notes: [WikiNote] = []
    package private(set) var events: [WikiEvent] = []

    package init(modelID: UUID) { self.modelID = modelID }

    package mutating func ingest(_ incoming: [WikiSource]) {
        var seen = Set(sources.map(\.reference))
        let newSources = incoming.filter { seen.insert($0.reference).inserted }
        guard !newSources.isEmpty else { return }
        sources += newSources
        record(.ingest, sources: newSources.map(\.reference))
    }

    package mutating func save(_ note: WikiNote) throws {
        let title = try Fields.text(note.title, limit: 200)
        let body = try Fields.text(note.body, limit: ComparisonNote.textBytes)
        guard !title.isEmpty, !body.isEmpty else { throw ArchiveError.invalidEntry }
        let clean = WikiNote(id: note.id, title: title, body: body, sources: note.sources)
        if let index = notes.firstIndex(where: { $0.id == note.id }) { notes[index] = clean }
        else { notes.append(clean) }
        record(.note, sources: note.sources)
    }

    package mutating func deleteNote(_ id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        let previous = notes.remove(at: index)
        record(.deleteNote, sources: previous.sources)
    }

    package mutating func record(_ kind: WikiEvent.Kind, sources: [WikiReference]) {
        events.append(WikiEvent(kind: kind, sources: sources))
    }

    package func validate(limits: WikiLimits) throws {
        guard sources.count <= limits.revisions, notes.count <= limits.notes, events.count <= limits.events
        else { throw ArchiveError.tooLarge }
        let references = Set(sources.map(\.reference))
        guard references.count == sources.count, Set(notes.map(\.id)).count == notes.count,
              Set(events.map(\.id)).count == events.count else { throw ArchiveError.invalidEntry }
        for source in sources { try source.validate(modelID: modelID, limits: limits) }
        for note in notes {
            guard !note.title.isEmpty, !note.body.isEmpty, try Fields.text(note.title, limit: 200) == note.title,
                  try Fields.text(note.body, limit: ComparisonNote.textBytes) == note.body,
                  Self.valid(note.sources, in: references) else { throw ArchiveError.invalidEntry }
        }
        for event in events {
            guard event.date.timeIntervalSinceReferenceDate.isFinite,
                  Self.valid(event.sources, in: references) else { throw ArchiveError.invalidEntry }
        }
    }

    private static func valid(_ links: [WikiReference], in references: Set<WikiReference>) -> Bool {
        let unique = Set(links)
        return unique.count == links.count && unique.isSubset(of: references)
    }
}

package enum WikiSourceStatus: String, Codable, Sendable {
    case current, changed, archived, removed

    package init(source: WikiSource, current: WikiSource?) {
        guard let current else { self = .removed; return }
        if current.record.archived { self = .archived }
        else { self = source.reference == current.reference ? .current : .changed }
    }
}
