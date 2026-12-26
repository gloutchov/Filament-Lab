import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import FilamentLabCore
@testable import FilamentLabStorage

@Suite("Print archive")
@MainActor
struct ArchiveTests {
    private let config = Configuration.defaults

    @Test func manualEntriesSurviveReopenAndArchival() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let photo = try syntheticPhoto()
        var model = PrintModel()
        model.title = " Pannello di prova "
        model.tags = "prototipo"
        var second = PrintAttempt(modelID: model.id)
        second.outcome = .failed
        second.printer = "Printer B"
        second.material = "PETG"
        second.notes = "Layer separation"
        do {
            let store = try PrintStore(root: root, configuration: config)
            var first = PrintAttempt(modelID: model.id)
            first.printer = "Printer A"
            first.nozzleCelsius = 205
            try store.save(model: model, attempt: first, photos: [])
            try store.save(model: model, attempt: second, photos: [])
            var historical = PrintModel()
            historical.title = "Historical print"
            try store.save(model: historical, attempt: PrintAttempt(modelID: historical.id), photos: [photo])
            try store.archive(second, archived: true)
        }

        let store = try PrintStore(root: root, configuration: config)
        let contents = try store.contents()
        #expect(contents.models.map(\.title).sorted() == ["Historical print", "Pannello di prova"])
        #expect(contents.attempts.count == 3)
        let failed = try #require(contents.attempts.first { $0.id == second.id })
        #expect(failed.archived)
        #expect(failed.modelID == model.id && failed.notes == "Layer separation")
        #expect(failed.date == nil && failed.nozzleCelsius == nil && failed.supports == nil)
        try store.archive(failed, archived: false)
        #expect(try store.contents().attempts.first { $0.id == second.id }?.archived == false)
        let historical = try #require(contents.models.first { $0.title == "Historical print" })
        let attempt = try #require(contents.attempts.first { $0.modelID == historical.id })
        #expect(try store.photos(for: attempt.id).first?.digest == photo.digest)
    }

    @Test func backupRoundTripAndRecoveryCopy() throws {
        let first = try makeRoot()
        let second = try makeRoot()
        defer {
            try? FileManager.default.removeItem(at: first)
            try? FileManager.default.removeItem(at: second)
        }
        let source = try PrintStore(root: first, configuration: config)
        let destination = try PrintStore(root: second, configuration: config)
        var model = PrintModel()
        model.title = "Synthetic backup"
        var attempt = PrintAttempt(modelID: model.id)
        attempt.outcome = .failed
        let photo = try syntheticPhoto()
        try source.save(model: model, attempt: attempt, photos: [photo])
        var previous = PrintModel()
        previous.title = "Previous archive"
        try destination.save(model: previous, attempt: PrintAttempt(modelID: previous.id), photos: [])

        let bytes = try source.backup()
        let preview = try destination.prepareRestore(bytes)
        #expect(preview.models == 1 && preview.attempts == 1 && preview.photos == 1)
        #expect(try destination.contents().models == [previous])
        let safetyCopy = try destination.restore(preview)
        #expect(safetyCopy.deletingLastPathComponent().path == second.path)
        #expect(try destination.contents().models == [model])
        #expect(try destination.contents().attempts == [attempt])
        let recovered = try #require(destination.photos(for: attempt.id).first)
        #expect(recovered.digest == photo.digest)
        #expect(recovered.bytes == photo.bytes)
        let recoveryPreview = try destination.prepareRestore(Data(contentsOf: safetyCopy))
        try destination.restore(recoveryPreview)
        #expect(try destination.contents().models == [previous])
    }

    @Test func corruptBackupCannotMutateArchive() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: config)
        var model = PrintModel()
        model.title = "Existing"
        let attempt = PrintAttempt(modelID: model.id)
        try store.save(model: model, attempt: attempt, photos: [])
        let original = try PropertyListDecoder().decode(BackupCodec.Envelope.self, from: store.backup())
        let bad = BackupCodec.Envelope(format: original.format, version: original.version,
                                       payload: original.payload + Data([0]), checksum: original.checksum)
        let badBytes = try PropertyListEncoder().encode(bad)
        #expect(throws: ArchiveError.invalidBackup) { _ = try store.prepareRestore(badBytes) }
        #expect(try store.contents().models == [model])
        #expect(try store.contents().attempts == [attempt])
    }

    @Test func wrongModelAndSharedPhotoRollback() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: config)
        var model = PrintModel()
        model.title = "Valid"
        let hasPhoto = PrintAttempt(modelID: model.id)
        let photo = try syntheticPhoto()
        try store.save(model: model, attempt: hasPhoto, photos: [photo])
        #expect(throws: ArchiveError.invalidEntry) {
            try store.save(model: model, attempt: PrintAttempt(modelID: UUID()), photos: [])
        }
        model.title = "Unsaved change"
        #expect(throws: ArchiveError.invalidPhoto) {
            try store.save(model: model, attempt: PrintAttempt(modelID: model.id), photos: [photo])
        }
        #expect(try store.contents().models.map(\.title) == ["Valid"])
        #expect(try store.contents().attempts == [hasPhoto])
        #expect(try store.photos(for: hasPhoto.id).first?.digest == photo.digest)
    }

    @Test func archiveAndSourceRejectLinksAndSecondWriter() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let clean = root.appendingPathComponent("private")
        let symlink = root.appendingPathComponent("alias")
        let store = try PrintStore(root: clean, configuration: config)
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: clean)
        #expect(throws: ArchiveError.unavailable) { _ = try PrintStore(root: symlink, configuration: config) }
        #expect(throws: ArchiveError.unavailable) { _ = try LocalFiles.read(symlink, maxBytes: 1024) }
        #expect(throws: ArchiveError.locked) { _ = try PrintStore(root: clean, configuration: config) }
        #expect(try store.contents().models.isEmpty)
        let loose = root.appendingPathComponent("wide")
        try FileManager.default.createDirectory(at: loose, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o755])
        #expect(throws: ArchiveError.unavailable) { _ = try PrintStore(root: loose, configuration: config) }
    }

    @Test func invalidPhotosAndBoundedReads() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("synthetic.png")
        let photo = try syntheticPhoto()
        try photo.bytes.write(to: path)
        #expect(try PrintPhoto.read(path, configuration: config).digest == photo.digest)
        #expect(throws: ArchiveError.tooLarge) { _ = try LocalFiles.read(path, maxBytes: 16) }
        #expect(throws: ArchiveError.invalidPhoto) {
            _ = try PrintPhoto(bytes: Data("not a photo".utf8), configuration: config)
        }
    }

    private func makeRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("FilamentLabTest-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        return url
    }

    private func syntheticPhoto() throws -> PrintPhoto {
        let buffer = NSMutableData()
        let context = try #require(CGContext(data: nil, width: 8, height: 6, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.1, green: 0.6, blue: 0.4, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 6))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithData(buffer, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return try PrintPhoto(bytes: buffer as Data, configuration: config)
    }
}
