import CryptoKit
import Foundation
import SwiftData
import Testing
import FilamentLabCore
import FilamentLabImport
@testable import FilamentLabStorage

@Suite("Originals and M1.1 compatibility")
@MainActor
struct AttachmentStoreTests {
    private let config = Configuration.defaults

    @Test func legacyStoreReopensAndAcceptsImport() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        var model = PrintModel()
        model.title = "Existing review archive"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.notes = "Keep the old notes"
        attempt.outcome = .failed
        let photo = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: config)
        try writeV1(root: root, model: model, attempt: attempt, photo: photo)

        let store = try PrintStore(root: root, configuration: config)
        #expect(try store.contents().attempts == [attempt])
        let first = try ImportFixtures.prepared(ImportFixtures.binarySTL(), name: "fixture.stl", root: root,
                                                staging: store.importStaging)
        let draft = confirmed(first)
        try store.save(model: model, attempt: attempt, photos: store.photos(for: attempt.id), attachments: [draft])
        let saved = try #require(store.contents().attempts.first)
        #expect(saved.notes == attempt.notes && saved.outcome == .failed)
        #expect(saved.attachments == [draft.attachment])
        #expect(try store.photos(for: attempt.id).first?.digest == photo.digest)
    }

    @Test func sharedOriginalsRoundTripWithCorrectionsAndHashes() throws {
        let root = try ImportFixtures.temp()
        let other = try ImportFixtures.temp()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: other)
        }
        let source = try PrintStore(root: root, configuration: config)
        let destination = try PrintStore(root: other, configuration: config)
        let data = try ImportFixtures.cura()
        let first = try ImportFixtures.prepared(data, name: "fixture.gcode", root: root, staging: source.importStaging)
        let second = try ImportFixtures.prepared(data, name: "alias.gcode", root: root, staging: source.importStaging)
        var one = confirmed(first)
        let index = try #require(one.attachment.report.observations.firstIndex {
            $0.field == .nozzle && $0.value == "195"
        })
        one.attachment.report.observations[index].correction = "198"
        let two = confirmed(second)

        var model = PrintModel()
        model.title = "Dedup"
        let attemptA = PrintAttempt(modelID: model.id)
        let attemptB = PrintAttempt(modelID: model.id)
        try source.save(model: model, attempt: attemptA, photos: [], attachments: [one])
        try source.save(model: model, attempt: attemptB, photos: [], attachments: [two])
        let dataRoot = root.appendingPathComponent("originals")
        #expect(try FileManager.default.contentsOfDirectory(atPath: dataRoot.path) == [one.attachment.digest])
        let backup = try destination.prepareRestore(source.backup())
        #expect(backup.attachments == 2 && backup.snapshot.originals?.count == 1)
        try destination.restore(backup)
        let saved = try #require(destination.contents().attempts.first { $0.id == attemptA.id })
        let report = try #require(saved.attachments?.first?.report)
        #expect(report.observations[index].value == "195" && report.observations[index].correction == "198")
        #expect(ObservationConflict.find(in: [report]).contains { $0.field == .nozzle })
        let installed = other.appendingPathComponent("originals").appendingPathComponent(one.attachment.digest)
        #expect(try Data(contentsOf: installed) == data)

        try source.save(model: model, attempt: attemptA, photos: [], attachments: [])
        #expect(FileManager.default.fileExists(atPath: dataRoot.appendingPathComponent(one.attachment.digest).path))
        try source.save(model: model, attempt: attemptB, photos: [], attachments: [])
        #expect(try FileManager.default.contentsOfDirectory(atPath: dataRoot.path).isEmpty)
    }

    @Test func unconfirmedAndFailedPromotionAreAtomic() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: config)
        var model = PrintModel()
        model.title = "Original model"
        let attempt = PrintAttempt(modelID: model.id)
        try store.save(model: model, attempt: attempt, photos: [])
        let first = try ImportFixtures.prepared(ImportFixtures.binarySTL(), name: "one.stl", root: root,
                                                staging: store.importStaging)
        let second = try ImportFixtures.prepared(Data([7, 8, 9]), name: "another.fixture", root: root,
                                                 staging: store.importStaging)
        #expect(throws: ArchiveError.invalidAttachment) {
            try store.save(model: model, attempt: attempt, photos: [], attachments: [AttachmentDraft(first)])
        }
        model.title = "Must roll back"
        let dataRoot = root.appendingPathComponent("originals")
        let obstruction = dataRoot.appendingPathComponent(second.attachment.digest)
        try FileManager.default.createSymbolicLink(at: obstruction, withDestinationURL: root.appendingPathComponent("one.stl"))
        #expect(throws: ArchiveError.invalidAttachment) {
            try store.save(model: model, attempt: attempt, photos: [], attachments: [confirmed(first), confirmed(second)])
        }
        #expect(try store.contents().models.first?.title == "Original model")
        #expect(try store.contents().attempts.first?.attachments == nil)
        #expect(!FileManager.default.fileExists(atPath: dataRoot.appendingPathComponent(first.attachment.digest).path))
        #expect(try Data(contentsOf: root.appendingPathComponent("one.stl")) == ImportFixtures.binarySTL())
    }

    @Test func oldBackupsAcceptedAndInvalidOriginalHashRejected() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: config)
        var model = PrintModel()
        model.title = "Legacy backup"
        let attempt = PrintAttempt(modelID: model.id)
        let old = ArchiveSnapshot(models: [model], attempts: [attempt], groups: [], originals: nil)
        let payload = try PropertyListEncoder().encode(old)
        let original = BackupCodec.Envelope(format: "Filament Lab", version: 1, payload: payload,
                                            checksum: Data(SHA256.hash(data: payload)))
        let bytes = try PropertyListEncoder().encode(original)
        #expect(try store.prepareRestore(bytes).attachments == 0)
        try store.restore(store.prepareRestore(bytes))
        #expect(try store.contents().attempts == [attempt])

        let prepared = try ImportFixtures.prepared(ImportFixtures.binarySTL(), name: "test.stl", root: root,
                                                   staging: store.importStaging)
        var withFile = attempt
        withFile.attachments = [confirmed(prepared).attachment]
        let counterfeit = BackupOriginal(digest: prepared.attachment.digest,
                                         bytes: Data(repeating: 0, count: prepared.attachment.byteCount))
        let corrupt = ArchiveSnapshot(models: [model], attempts: [withFile], groups: [], originals: [counterfeit])
        let corruptBackup = try BackupCodec.encode(corrupt, maxBytes: config.backupBytes)
        #expect(throws: ArchiveError.invalidBackup) { _ = try store.prepareRestore(corruptBackup) }
        #expect(try store.contents().attempts == [attempt])
    }

    @Test func cancelledImportDoesNotLeaveAStagedFile() async throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let staging = root.appendingPathComponent("stage")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        let url = root.appendingPathComponent("test.stl")
        try ImportFixtures.binarySTL().write(to: url)
        let (start, signal) = AsyncStream<Void>.makeStream()
        let task = Task.detached {
            var iterator = start.makeAsyncIterator()
            _ = await iterator.next()
            return try PreparedOriginal.prepare(url, staging: staging, limits: ImportLimits(), remainingBytes: 1024)
        }
        task.cancel()
        signal.finish()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(try FileManager.default.contentsOfDirectory(atPath: staging.path).isEmpty)
        #expect(try Data(contentsOf: url) == ImportFixtures.binarySTL())
    }

    @Test func deletingModelRemovesDependentsAndKeepsSharedOriginals() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: config)
        let shared = ImportFixtures.binarySTL()
        let unique = ImportFixtures.glb()
        let one = try ImportFixtures.prepared(shared, name: "shared.stl", root: root, staging: store.importStaging)
        let two = try ImportFixtures.prepared(shared, name: "alias.stl", root: root, staging: store.importStaging)
        let only = try ImportFixtures.prepared(unique, name: "unique.glb", root: root, staging: store.importStaging)

        var model = PrintModel()
        model.title = "Delete this model"
        var hiddenAttempt = PrintAttempt(modelID: model.id)
        hiddenAttempt.archived = true
        let photo = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: config)
        try store.save(model: model, attempt: hiddenAttempt, photos: [photo],
                       attachments: [confirmed(one), confirmed(only)])
        var article = Article(attemptID: hiddenAttempt.id, title: "Delete this article")
        article.story = StoryDocument(runs: [.image(photo.id)])
        article.photos = [ArticlePhoto(id: photo.id)]
        _ = try store.saveArticle(article, previousRevision: nil)

        var survivor = PrintModel()
        survivor.title = "Keep this model"
        let survivingAttempt = PrintAttempt(modelID: survivor.id)
        try store.save(model: survivor, attempt: survivingAttempt, photos: [], attachments: [confirmed(two)])

        let oldConfirmation = try store.prepareModelDeletion(model.id)
        #expect(oldConfirmation.attemptCount == 1)
        #expect(try store.article(for: hiddenAttempt.id) != nil)
        let another = PrintAttempt(modelID: model.id)
        try store.save(model: model, attempt: another, photos: [])
        #expect(throws: ArchiveError.modelDeletionChanged) { try store.deleteModel(oldConfirmation) }
        #expect(try store.photos(for: hiddenAttempt.id).count == 1)

        let confirmed = try store.prepareModelDeletion(model.id)
        #expect(confirmed.attemptCount == 2)
        try store.deleteModel(confirmed)
        let contents = try store.contents()
        #expect(contents.models.map(\.id) == [survivor.id])
        #expect(contents.attempts.map(\.id) == [survivingAttempt.id])
        #expect(try store.photos(for: hiddenAttempt.id).isEmpty)
        #expect(try store.article(for: hiddenAttempt.id) == nil)
        #expect(try store.prepareRestore(store.backup()).attachments == 1)
        let originals = root.appendingPathComponent("originals")
        #expect(try FileManager.default.contentsOfDirectory(atPath: originals.path) == [one.attachment.digest])
        #expect(try Data(contentsOf: root.appendingPathComponent("unique.glb")) == unique)
        #expect(throws: ArchiveError.modelDeletionChanged) { try store.deleteModel(confirmed) }

        let final = try store.prepareModelDeletion(survivor.id)
        try store.deleteModel(final)
        #expect(try store.contents().models.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: originals.path).isEmpty)
        #expect(try Data(contentsOf: root.appendingPathComponent("shared.stl")) == shared)
    }

    @Test func deletingSingleAttemptPreservesModelAndOtherAttempts() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: config)
        let shared = try ImportFixtures.prepared(ImportFixtures.binarySTL(), name: "shared.stl",
                                                 root: root, staging: store.importStaging)
        let unique = try ImportFixtures.prepared(ImportFixtures.glb(), name: "unique.glb",
                                                 root: root, staging: store.importStaging)
        let survivorCopy = try ImportFixtures.prepared(ImportFixtures.binarySTL(), name: "same-bytes.stl",
                                                       root: root, staging: store.importStaging)
        var model = PrintModel()
        model.title = "Keep this model"
        var removed = PrintAttempt(modelID: model.id)
        removed.archived = true
        let retained = PrintAttempt(modelID: model.id)
        let photo = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: config)
        try store.save(model: model, attempt: removed, photos: [photo], attachments: [confirmed(shared), confirmed(unique)])
        try store.save(model: model, attempt: retained, photos: [], attachments: [confirmed(survivorCopy)])

        let stale = try store.prepareAttemptDeletion(removed.id)
        _ = try store.saveArticle(Article(attemptID: removed.id, title: "Synthetic article"), previousRevision: nil)
        #expect(throws: ArchiveError.attemptDeletionChanged) { try store.deleteAttempt(stale) }
        #expect(try store.photos(for: removed.id).count == 1)

        let deletion = try store.prepareAttemptDeletion(removed.id)
        try store.deleteAttempt(deletion)
        let remaining = try store.contents()
        #expect(remaining.models.map(\.id) == [model.id])
        #expect(remaining.attempts.map(\.id) == [retained.id])
        #expect(try store.article(for: removed.id) == nil)
        #expect(try store.photos(for: removed.id).isEmpty)
        #expect(try store.prepareRestore(store.backup()).attachments == 1)
        let originals = root.appendingPathComponent("originals")
        #expect(try FileManager.default.contentsOfDirectory(atPath: originals.path) == [shared.attachment.digest])
        #expect(try Data(contentsOf: root.appendingPathComponent("unique.glb")) == ImportFixtures.glb())
        #expect(throws: ArchiveError.attemptDeletionChanged) { try store.deleteAttempt(deletion) }
    }

    private func confirmed(_ original: PreparedOriginal) -> AttachmentDraft {
        var draft = AttachmentDraft(original)
        draft.attachment.confirmed = true
        return draft
    }

    private func writeV1(root: URL, model: PrintModel, attempt: PrintAttempt, photo: PrintPhoto) throws {
        let schema = Schema(versionedSchema: ArchiveSchema.self)
        let database = ModelConfiguration(schema: schema, url: root.appendingPathComponent("archive.store"),
                                          cloudKitDatabase: .none)
        let legacy = try ModelContainer(for: schema, configurations: [database])
        let context = ModelContext(legacy)
        let encoder = PropertyListEncoder()
        let legacyAttempt = try encoder.encode(attempt)
        let dictionary = try #require(PropertyListSerialization.propertyList(from: legacyAttempt, format: nil) as? [String: Any])
        #expect(dictionary["attachments"] == nil)
        context.insert(ArchiveSchema.ModelRecord(id: model.id, payload: try encoder.encode(model)))
        context.insert(ArchiveSchema.AttemptRecord(id: attempt.id, payload: legacyAttempt))
        context.insert(ArchiveSchema.PhotoRecord(photo: photo, attemptID: attempt.id, position: 0))
        try context.save()
    }
}
