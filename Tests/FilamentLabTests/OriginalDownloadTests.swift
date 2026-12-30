import Foundation
import Testing
import FilamentLabCore
import FilamentLabImport
@testable import FilamentLabStorage

@Suite("Downloads of archived originals")
@MainActor
struct OriginalDownloadTests {
    private let config = Configuration.defaults

    @Test func sharedAttachmentsAndPhotosDownloadAfterRestore() async throws {
        let workspace = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let source = try PrintStore(root: workspace.appendingPathComponent("source"), configuration: config)
        let restored = try PrintStore(root: workspace.appendingPathComponent("restored"), configuration: config)
        let output = workspace.appendingPathComponent("downloads")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)

        let mesh = ImportFixtures.binarySTL()
        let gcode = try ImportFixtures.cura()
        let large = Data(repeating: 0xD5, count: 18 * 1024 * 1024 + 17)
        let first = try draft(mesh, name: "model.stl", at: workspace, store: source)
        let alias = try draft(mesh, name: "alias.stl", at: workspace, store: source)
        let instructions = try draft(gcode, name: "model.gcode", at: workspace, store: source)
        let opaque = try draft(large, name: "sample.fixture", at: workspace, store: source)
        let image = try ImportFixtures.jpeg()
        let imageURL = workspace.appendingPathComponent("print.JPG")
        try image.write(to: imageURL)
        let photo = try PrintPhoto.read(imageURL, configuration: config)
        let historical = try PrintPhoto(bytes: image, configuration: config)

        var model = PrintModel()
        model.title = "Original download fixture"
        let active = PrintAttempt(modelID: model.id)
        let archived = PrintAttempt(modelID: model.id)
        try source.save(model: model, attempt: active, photos: [photo, historical],
                        attachments: [first, instructions, opaque])
        try source.save(model: model, attempt: active, photos: source.photos(for: active.id))
        try source.save(model: model, attempt: archived, photos: [], attachments: [alias])
        try source.archive(archived, archived: true)
        let backup = workspace.appendingPathComponent("archive.filamentbackup")
        try source.writeBackup(to: backup)
        try restored.restore(RestorePreview.read(backup, configuration: config))

        for (selection, attempt, bytes, expectedName) in [
            (OriginalSelection.attachment(first.id), active.id, mesh, "model.stl"),
            (.attachment(alias.id), archived.id, mesh, "alias.stl"),
            (.attachment(instructions.id), active.id, gcode, "model.gcode"),
            (.attachment(opaque.id), active.id, large, "sample.fixture"),
            (.photo(photo.id), active.id, image, "print.JPG")
        ] {
            let name = try await restored.downloadOriginal(selection, attemptID: attempt, into: output)
            #expect(name == expectedName)
            let saved = try Data(contentsOf: output.appendingPathComponent(name))
            #expect(saved == bytes)
        }
        let legacyName = try await restored.downloadOriginal(.photo(historical.id), attemptID: active.id, into: output)
        #expect(legacyName.hasPrefix("Photo-") && ["jpg", "jpeg"].contains(URL(fileURLWithPath: legacyName).pathExtension))
        #expect(try Data(contentsOf: output.appendingPathComponent(legacyName)) == image)
        #expect(try FileManager.default.contentsOfDirectory(atPath: restored.root.appendingPathComponent("originals").path).count == 3)
    }

    @Test func collisionsAreNumberedWithoutReplacingFilesOrLinks() async throws {
        let workspace = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let store = try PrintStore(root: workspace.appendingPathComponent("archive"), configuration: config)
        let bytes = ImportFixtures.binarySTL()
        let attachment = try draft(bytes, name: "model.stl", at: workspace, store: store)
        var model = PrintModel()
        model.title = "Duplicate export"
        let attempt = PrintAttempt(modelID: model.id)
        try store.save(model: model, attempt: attempt, photos: [], attachments: [attachment])

        let first = workspace.appendingPathComponent("model.stl")
        let second = workspace.appendingPathComponent("model (2).stl")
        let protected = Data("existing".utf8)
        try protected.write(to: first)
        try FileManager.default.createSymbolicLink(at: second, withDestinationURL: first)
        let saved = try await store.downloadOriginal(.attachment(attachment.id), attemptID: attempt.id, into: workspace)
        #expect(saved == "model (3).stl")
        #expect(try Data(contentsOf: first) == protected)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: second.path) == first.path)
        #expect(try Data(contentsOf: workspace.appendingPathComponent(saved)) == bytes)
        #expect(try !FileManager.default.contentsOfDirectory(atPath: workspace.path).contains { $0.hasPrefix(".filament-download-") })
    }

    @Test func missingCorruptedAndCancelledCopiesDoNotPublish() async throws {
        let workspace = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let store = try PrintStore(root: workspace.appendingPathComponent("archive"), configuration: config)
        let bytes = ImportFixtures.binarySTL()
        let attachment = try draft(bytes, name: "broken.stl", at: workspace, store: store)
        var model = PrintModel()
        model.title = "Download failures"
        let attempt = PrintAttempt(modelID: model.id)
        try store.save(model: model, attempt: attempt, photos: [], attachments: [attachment])
        let output = workspace.appendingPathComponent("empty")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        let download = OriginalSelection.attachment(attachment.id)
        await #expect(throws: ArchiveError.invalidAttachment) {
            try await store.downloadOriginal(download, attemptID: UUID(), into: output)
        }
        await #expect(throws: ArchiveError.invalidPhoto) {
            try await store.downloadOriginal(.photo(UUID()), attemptID: attempt.id, into: output)
        }
        await #expect(throws: ArchiveError.unavailable) {
            try await store.downloadOriginal(download, attemptID: attempt.id, into: output.appendingPathComponent("missing"))
        }
        await #expect(throws: ArchiveError.unavailable) {
            try await store.downloadOriginal(download, attemptID: attempt.id, into: store.root)
        }
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.downloadOriginal(download, attemptID: attempt.id, into: output)
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }

        let original = store.root.appendingPathComponent("originals").appendingPathComponent(attachment.attachment.digest)
        do {
            let handle = try FileHandle(forWritingTo: original)
            defer { try? handle.close() }
            try handle.write(contentsOf: Data([bytes[0] ^ 0xFF]))
        }
        await #expect(throws: ArchiveError.invalidAttachment) {
            try await store.downloadOriginal(download, attemptID: attempt.id, into: output)
        }
        try FileManager.default.removeItem(at: original)
        await #expect(throws: ArchiveError.invalidAttachment) {
            try await store.downloadOriginal(download, attemptID: attempt.id, into: output)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: output.path).isEmpty)
    }

    @Test func cancellationAfterStagingWithdrawsTemporaryCopy() async throws {
        let folder = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: folder) }
        let job = Task.detached {
            try ExclusiveFileExport.write(in: folder, temporaryPrefix: ".fixture-", name: { _ in "example.stl" }) {
                try $0.write(contentsOf: Data([1, 2, 3]))
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        await #expect(throws: CancellationError.self) { try await job.value }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    private func draft(_ bytes: Data, name: String, at root: URL, store: PrintStore) throws -> AttachmentDraft {
        var draft = AttachmentDraft(try ImportFixtures.prepared(bytes, name: name, root: root, staging: store.importStaging))
        draft.attachment.confirmed = true
        return draft
    }
}
