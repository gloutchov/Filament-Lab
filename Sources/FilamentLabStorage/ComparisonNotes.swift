import Foundation
import SwiftData
import FilamentLabCore

extension PrintStore {
    private typealias NoteRecord = ComparisonArchiveSchema.NoteRecord

    package func comparisonNote(for modelID: UUID) throws -> ComparisonNote? {
        try noteRecord(for: modelID).map { try decodeNote($0) }
    }

    package func saveComparisonNote(_ note: ComparisonNote) throws {
        let archive = try contents()
        guard archive.models.contains(where: { $0.id == note.modelID }) else { throw ArchiveError.invalidEntry }
        let attempts = Dictionary(uniqueKeysWithValues: archive.attempts.map { ($0.id, $0.modelID) })
        let value = try note.validated(attemptModels: attempts)
        try transaction {
            if value.text.isEmpty {
                try deleteComparisonNote(for: value.modelID)
            } else {
                try putNote(value)
                try validateBackupReferences()
            }
        }
    }

    func comparisonNotes() throws -> [ComparisonNote] {
        try context.fetch(FetchDescriptor<NoteRecord>()).map(decodeNote)
    }

    func deleteComparisonNote(for modelID: UUID) throws {
        if let row = try noteRecord(for: modelID) { context.delete(row) }
    }

    func detachComparisonAttempt(_ attempt: PrintAttempt) throws {
        guard var note = try comparisonNote(for: attempt.modelID), note.attemptIDs.contains(attempt.id) else { return }
        note.attemptIDs.removeAll { $0 == attempt.id }
        try putNote(note)
    }

    func restoreComparisonNotes(_ notes: [ComparisonNote]) throws {
        let keep = Set(notes.map(\.modelID))
        for row in try context.fetch(FetchDescriptor<NoteRecord>()) where !keep.contains(row.modelID) {
            context.delete(row)
        }
        for note in notes { try putNote(note) }
    }

    func comparisonNoteSizes() throws -> [Int] {
        try context.fetch(FetchDescriptor<NoteRecord>()).map { $0.payload.count }
    }

    private func noteRecord(for modelID: UUID) throws -> NoteRecord? {
        var request = FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.modelID == modelID })
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func decodeNote(_ row: NoteRecord) throws -> ComparisonNote {
        try PropertyListDecoder().decode(ComparisonNote.self, from: row.payload)
    }

    private func putNote(_ note: ComparisonNote) throws {
        let bytes = try PropertyListEncoder().encode(note)
        if let row = try noteRecord(for: note.modelID) {
            row.payload = bytes
        } else {
            context.insert(NoteRecord(modelID: note.modelID, payload: bytes))
        }
    }
}
