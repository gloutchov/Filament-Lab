import Foundation
import Testing
import FilamentLabCore
import FilamentLabImport
@testable import FilamentLabStorage

@Suite("Archive location and relocation")
@MainActor
struct ArchiveRelocationTests {
    private let config = Configuration.defaults

    @Test func relocatesMediaAndReferencesAndReopensTheSelectedArchive() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = try PrintStore(root: fixture.source, configuration: config)
        var model = PrintModel()
        model.title = "Fixture relocated"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.durationMinutes = 23
        let former = PrintAttempt(modelID: model.id)
        let photoFile = fixture.root.appendingPathComponent("original.jpg")
        try ImportFixtures.jpeg().write(to: photoFile)
        let photo = try PrintPhoto.read(photoFile, configuration: config)
        let media = Data(repeating: 0x71, count: 18 * 1024 * 1024 + 8)
        let attachment = try attach(media, name: "original.fixture", fixture: fixture, store: source)
        let alias = try attach(media, name: "alias.fixture", fixture: fixture, store: source)
        try source.save(model: model, attempt: attempt, photos: [photo], attachments: [attachment])
        try source.save(model: model, attempt: former, photos: [], attachments: [alias])
        try source.archive(former, archived: true)
        var article = Article(attemptID: attempt.id, title: "Illustrated article")
        article.photos = [.init(id: photo.id, caption: "Retained caption")]
        article.story = StoryDocument(runs: [.text("Relocation example", .init()), .image(photo.id)])
        let saved = try source.saveArticle(article, previousRevision: nil)
        let note = ComparisonNote(modelID: model.id, attemptIDs: [attempt.id, former.id], text: "Check both print attempts")
        try source.saveComparisonNote(note)
        let technical = try source.technicalSources(for: model.id)
        let wiki = try source.ingestTechnicalSources(modelID: model.id, selected: Set(technical.map(\.reference)))
        let receipts = Data("[{\"test\":true}]".utf8)
        try source.saveBlogHistory(receipts)

        var id: UUID?
        try await ArchiveRelocation.transfer(from: source, to: fixture.selected, folderName: fixture.folderName) {
            (candidate: PrintStore, destination: URL, archiveID: UUID) throws in
            id = archiveID
            #expect(destination == fixture.destination)
            #expect(try candidate.contents().models == [model])
            #expect(try candidate.article(for: attempt.id) == saved)
            #expect(try candidate.comparisonNote(for: model.id) == note)
            #expect(try candidate.technicalWiki(for: model.id) == wiki)
            #expect(try candidate.blogHistory() == receipts)
        }
        let locationID = try #require(id)
        let selected = try PrintStore(root: fixture.destination, configuration: config,
                                      locationID: locationID, folderAccess: nil)
        let exportedName = try await selected.downloadOriginal(.attachment(alias.id), attemptID: former.id, into: fixture.root)
        #expect(exportedName == "alias (2).fixture")
        #expect(try Data(contentsOf: fixture.root.appendingPathComponent(exportedName)) == media)
        let photoName = try await selected.downloadOriginal(.photo(photo.id), attemptID: attempt.id, into: fixture.root)
        #expect(photoName == "original (2).jpg")
        #expect(try Data(contentsOf: fixture.root.appendingPathComponent(photoName)) == photo.bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.destination.appendingPathComponent("originals").path).count == 1)

        try selected.writeBackup(to: fixture.root.appendingPathComponent("selected-backup"))
        var edited = model
        edited.notes = "Saved at the selected location"
        try selected.update(edited)
        let preview = try RestorePreview.read(fixture.root.appendingPathComponent("selected-backup"), configuration: config)
        try selected.restore(preview)
        #expect(try selected.contents().models == [model])
        #expect(try source.contents().models == [model])
        #expect(throws: ArchiveLocationError.busy) { try source.update(edited) }
        #expect(throws: ArchiveLocationError.busy) { try source.saveBlogHistory(Data()) }
        try ArchiveLocationRecord.verify(fixture.destination, id: locationID)
    }

    @Test func preservesAnOccupiedDestinationAndRefusesNestedOrLinkedPaths() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = try PrintStore(root: fixture.source, configuration: config)
        let placeholder = Data("Do not replace".utf8)
        try placeholder.write(to: fixture.destination)
        await #expect(throws: ArchiveLocationError.occupied) {
            try await ArchiveRelocation.transfer(from: source, to: fixture.selected, folderName: fixture.folderName) { _, _, _ in
                Issue.record("An occupied destination was activated")
            }
        }
        #expect(try Data(contentsOf: fixture.destination) == placeholder)
        let alias = fixture.root.appendingPathComponent("symlink-to-source")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: fixture.source)
        await #expect(throws: ArchiveLocationError.insideArchive) {
            try await ArchiveRelocation.transfer(from: source, to: alias, folderName: fixture.folderName) { _, _, _ in
                Issue.record("A nested destination was activated")
            }
        }
        var model = PrintModel()
        model.title = "Source still writable"
        try source.save(model: model, attempt: PrintAttempt(modelID: model.id), photos: [])
        #expect(try source.contents().models == [model])
    }

    @Test func relocationPreservesValidHistoricalMetadataVerbatim() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = try PrintStore(root: fixture.source, configuration: config)
        var historical = PrintModel()
        historical.title = "  Older stored title  "
        source.context.insert(ArchiveSchema.ModelRecord(id: historical.id,
            payload: try PropertyListEncoder().encode(historical)))
        try source.context.save()
        var copied: PrintStore?
        try await ArchiveRelocation.transfer(from: source, to: fixture.selected, folderName: fixture.folderName) {
            candidate, _, _ in copied = candidate
        }
        let target = try #require(copied)
        #expect(try target.contents().models == [historical])
    }

    @Test func failedActivationWithdrawsTheCopyAndReleasesSourceWrites() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = try PrintStore(root: fixture.source, configuration: config)
        var model = PrintModel()
        model.title = "Previous archive"
        try source.save(model: model, attempt: PrintAttempt(modelID: model.id), photos: [])
        await #expect(throws: ArchiveLocationError.preferences) {
            try await ArchiveRelocation.transfer(from: source, to: fixture.selected, folderName: fixture.folderName) {
                _, _, _ in throw ArchiveLocationError.preferences
            }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.selected.path).isEmpty)
        #expect(try source.contents().models == [model])
        model.notes = "Writable again"
        try source.update(model)
        #expect(try source.contents().models == [model])
    }

    @Test func cancellationAndCorruptOriginalsNeverActivateTheCopy() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = try PrintStore(root: fixture.source, configuration: config)
        var model = PrintModel()
        model.title = "Cancellation fixture"
        let attempt = PrintAttempt(modelID: model.id)
        let media = Data(repeating: 0xA3, count: 24 * 1024 * 1024)
        let attachment = try attach(media, name: "part.fixture", fixture: fixture, store: source)
        try source.save(model: model, attempt: attempt, photos: [], attachments: [attachment])
        let job = Task {
            try await ArchiveRelocation.transfer(from: source, to: fixture.selected, folderName: fixture.folderName) { _, _, _ in
                Issue.record("A cancelled copy was activated")
            }
        }
        for _ in 0..<100 where !source.writesSuspended { await Task.yield() }
        try #require(source.writesSuspended)
        job.cancel()
        await #expect(throws: CancellationError.self) { try await job.value }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.selected.path).isEmpty)
        let stored = fixture.source.appendingPathComponent("originals").appendingPathComponent(attachment.attachment.digest)
        #expect(try Data(contentsOf: stored) == media)
        let handle = try FileHandle(forWritingTo: stored)
        try handle.write(contentsOf: Data([0xA4]))
        try handle.close()
        await #expect(throws: ArchiveError.invalidAttachment) {
            try await ArchiveRelocation.transfer(from: source, to: fixture.selected, folderName: fixture.folderName) { _, _, _ in
                Issue.record("A corrupt original reached activation")
            }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.selected.path).isEmpty)
        #expect(try source.contents().models == [model])
        #expect(!source.writesSuspended)
    }

    @Test func anUnavailableMarkedArchiveCannotBeRecreatedOrReplaced() async throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = try PrintStore(root: fixture.source, configuration: config)
        var id: UUID?
        try await ArchiveRelocation.transfer(from: source, to: fixture.selected, folderName: fixture.folderName) { _, _, given in
            id = given
        }
        let locationID = try #require(id)
        let record = ArchiveLocationRecord(bookmark: Data([1, 2, 3]), id: locationID, pathHint: fixture.destination.path)
        let preference = fixture.root.appendingPathComponent("location.plist")
        #expect(try ArchiveLocationRecord.read(from: preference) == nil)
        try record.write(to: preference)
        #expect(try ArchiveLocationRecord.read(from: preference) == record)
        #expect(throws: ArchiveLocationError.unavailable) {
            _ = try PrintStore(root: fixture.destination, configuration: config, locationID: UUID(), folderAccess: nil)
        }
        let database = fixture.destination.appendingPathComponent("archive.store")
        try FileManager.default.moveItem(at: database, to: fixture.root.appendingPathComponent("original-store"))
        #expect(throws: ArchiveLocationError.unavailable) {
            _ = try PrintStore(root: fixture.destination, configuration: config, locationID: locationID, folderAccess: nil)
        }
        #expect(!FileManager.default.fileExists(atPath: database.path))
        try Data([0]).write(to: preference)
        #expect(throws: ArchiveLocationError.preferences) { try ArchiveLocationRecord.read(from: preference) }
    }

    private func attach(_ data: Data, name: String, fixture: Fixture, store: PrintStore) throws -> AttachmentDraft {
        var draft = AttachmentDraft(try ImportFixtures.prepared(data, name: name, root: fixture.root, staging: store.importStaging))
        draft.attachment.confirmed = true
        return draft
    }

    private struct Fixture {
        let root: URL
        let source: URL
        let selected: URL
        let folderName = "Filament Lab Fixture"
        var destination: URL { selected.appendingPathComponent(folderName) }

        init() throws {
            root = try ImportFixtures.temp().resolvingSymlinksInPath()
            source = root.appendingPathComponent("source")
            selected = root.appendingPathComponent("selected")
            try FileManager.default.createDirectory(at: selected, withIntermediateDirectories: false)
        }
    }
}
