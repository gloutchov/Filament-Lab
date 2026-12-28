import CryptoKit
import Foundation
import SwiftData
import Testing
import FilamentLabCore
@testable import FilamentLabStorage

@Suite("Comparison storage")
@MainActor
struct ComparisonStoreTests {
    @Test func noteAndAttemptPhotoLinksSurviveReopenBackupAndDeletion() throws {
        let root = try ImportFixtures.temp()
        let restored = try ImportFixtures.temp()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: restored)
        }
        var model = PrintModel()
        model.title = "Bracket"
        var measured = PrintAttempt(modelID: model.id)
        measured.durationMinutes = 21
        measured.durationBasis = .measured
        measured.comparisonContext = PrintComparisonContext()
        measured.comparisonContext?.part = "Base"
        var failed = PrintAttempt(modelID: model.id)
        failed.outcome = .failed
        let incomplete = PrintAttempt(modelID: model.id)
        let photoA = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: .defaults)
        let photoB = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: .defaults)
        let note = ComparisonNote(modelID: model.id, attemptIDs: [failed.id, measured.id, incomplete.id],
                                  text: "Check the two brackets.")
        do {
            let store = try PrintStore(root: root, configuration: .defaults)
            try store.save(model: model, attempt: measured, photos: [photoA])
            try store.save(model: model, attempt: failed, photos: [photoB])
            try store.save(model: model, attempt: incomplete, photos: [])
            try store.saveComparisonNote(note)
            try store.archive(failed, archived: true)
        }
        let store = try PrintStore(root: root, configuration: .defaults)
        #expect(try store.comparisonNote(for: model.id) == note)
        #expect(try store.comparisonPhotoIDs(for: failed.id) == [photoB.id])
        #expect(try store.comparisonPhoto(id: photoA.id, attemptID: failed.id) == nil)
        #expect(try store.comparisonPhoto(id: photoA.id, attemptID: measured.id)?.id == photoA.id)
        #expect(try store.comparisonPhotoIDs(for: incomplete.id).isEmpty)

        let target = try PrintStore(root: restored, configuration: .defaults)
        let preview = try target.prepareRestore(store.backup())
        #expect(preview.comparisonNotes == 1 && preview.photos == 2 && preview.attempts == 3)
        try target.restore(preview)
        #expect(try target.comparisonNote(for: model.id) == note)
        #expect(try target.contents().attempts.first { $0.id == measured.id } == measured)
        #expect(try target.comparisonPhotoIDs(for: failed.id) == [photoB.id])

        let stale = try target.prepareAttemptDeletion(failed.id)
        var updated = note
        updated.text = "Updated after opening the confirmation."
        try target.saveComparisonNote(updated)
        #expect(throws: ArchiveError.attemptDeletionChanged) { try target.deleteAttempt(stale) }
        try target.deleteAttempt(target.prepareAttemptDeletion(failed.id))
        #expect(try target.comparisonNote(for: model.id)?.attemptIDs == [measured.id, incomplete.id])
        #expect(try target.comparisonNote(for: model.id)?.text == updated.text)
        #expect(try target.comparisonPhotoIDs(for: failed.id).isEmpty)
        let deletion = try target.prepareModelDeletion(model.id)
        #expect(deletion.hasComparisonNote)
        try target.deleteModel(deletion)
        #expect(try target.comparisonNote(for: model.id) == nil)
    }

    @Test func notesCannotLinkToOtherModelsAndBadBackupsCannotReplaceTheArchive() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: .defaults)
        var model = PrintModel()
        model.title = "First model"
        var other = PrintModel()
        other.title = "Second model"
        let a = PrintAttempt(modelID: model.id)
        let b = PrintAttempt(modelID: other.id)
        try store.save(model: model, attempt: a, photos: [])
        try store.save(model: other, attempt: b, photos: [])
        let note = ComparisonNote(modelID: model.id, attemptIDs: [a.id], text: "Valid.")
        try store.saveComparisonNote(note)
        var invalid = note
        invalid.attemptIDs = [b.id]
        #expect(throws: ArchiveError.invalidEntry) { try store.saveComparisonNote(invalid) }
        let snapshot = ArchiveSnapshot(models: [model, other], attempts: [a, b], groups: [],
                                       comparisonNotes: [invalid])
        let bytes = try BackupCodec.encode(snapshot, maxBytes: Configuration.defaults.backupBytes)
        #expect(throws: ArchiveError.invalidBackup) { _ = try store.prepareRestore(bytes) }
        #expect(try store.comparisonNote(for: model.id) == note)
        var moved = a
        moved.modelID = other.id
        try store.save(model: other, attempt: moved, photos: [])
        #expect(try store.comparisonNote(for: model.id)?.attemptIDs == [])
        var empty = note
        empty.attemptIDs = []
        empty.text = " "
        try store.saveComparisonNote(empty)
        #expect(try store.comparisonNote(for: model.id) == nil)
    }

    @Test func previousStoreAndBackupRetainArticleAndUnknownFields() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        var model = PrintModel()
        model.title = "0.3.1 fixture"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.durationMinutes = 40
        let article = Article(attemptID: attempt.id, title: "Existing article")
        try writePreviousStore(root: root, model: model, attempt: attempt, article: article)
        let store = try PrintStore(root: root, configuration: .defaults)
        #expect(try store.contents().attempts == [attempt])
        #expect(try store.article(for: attempt.id) == article)
        #expect(try store.comparisonNote(for: model.id) == nil)
        #expect(ComparisonColumn(attempt).fields[.measurement(.duration)]?.basis == .unspecified)
        let old = ArchiveSnapshot(models: [model], attempts: [attempt], groups: [], articles: [article])
        let payload = try PropertyListEncoder().encode(old)
        let archive = BackupCodec.Envelope(format: "Filament Lab", version: 3, payload: payload,
                                           checksum: Data(SHA256.hash(data: payload)))
        let bytes = try PropertyListEncoder().encode(archive)
        let preview = try store.prepareRestore(bytes)
        #expect(preview.comparisonNotes == 0)
        try store.restore(preview)
        #expect(try store.article(for: attempt.id) == article)
    }

    private func writePreviousStore(root: URL, model: PrintModel, attempt: PrintAttempt, article: Article) throws {
        let schema = Schema(versionedSchema: EditorialArchiveSchema.self)
        let database = ModelConfiguration(schema: schema, url: root.appendingPathComponent("archive.store"),
                                          cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [database])
        let context = ModelContext(container)
        let encoder = PropertyListEncoder()
        context.insert(ArchiveSchema.ModelRecord(id: model.id, payload: try encoder.encode(model)))
        context.insert(ArchiveSchema.AttemptRecord(id: attempt.id, payload: try encoder.encode(attempt)))
        context.insert(EditorialArchiveSchema.ArticleRecord(attemptID: attempt.id, payload: try encoder.encode(article)))
        try context.save()
    }
}
