import CryptoKit
import Darwin
import Foundation
import FilamentLabCore
import FilamentLabImport
import Testing
@testable import FilamentLabStorage

@Suite("Streaming backup v6", .serialized)
@MainActor
struct StreamingBackupTests {
    private let config = Configuration.defaults

    @Test func roundTripBeyondOnePointFourGiB() throws {
        func rss(_ stage: String) {
            var usage = rusage()
            if getrusage(RUSAGE_SELF, &usage) == 0 { print("Streaming phase \(stage): max RSS \(usage.ru_maxrss) bytes") }
        }
        rss("start")
        let parent = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: parent) }
        let origin = parent.appendingPathComponent("source")
        let destination = parent.appendingPathComponent("destination")
        let source = try PrintStore(root: origin, configuration: config)
        let target = try PrintStore(root: destination, configuration: config)
        var model = PrintModel(); model.title = "Synthetic archive"
        var ids: [UUID] = []
        var photoDigests: [UUID: Data] = [:]
        var expectedOriginals = Set<String>()
        let size = 220 * 1024 * 1024
        for number in 1...7 {
            let url = parent.appendingPathComponent("fixture-\(number).bin")
            // File content is synthetic, built one chunk at a time; it is never executed.
            let expected = Data(repeating: UInt8(number), count: 1024 * 1024)
            let output = try StreamingBackup.newFile(url)
            for _ in 0..<220 { try autoreleasepool { try output.write(contentsOf: expected) } }
            try output.close()
            let item = try PreparedOriginal.prepare(url, staging: source.importStaging,
                                                    limits: config.imports, remainingBytes: size)
            var draft = AttachmentDraft(item); draft.attachment.confirmed = true
            expectedOriginals.insert(draft.attachment.digest)
            let attempt = PrintAttempt(modelID: model.id)
            let photo = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: config)
            try source.save(model: model, attempt: attempt, photos: [photo], attachments: [draft])
            ids.append(attempt.id); photoDigests[attempt.id] = photo.digest
            var article = Article(attemptID: attempt.id, title: "Synthetic article \(number)")
            article.story = StoryDocument(runs: [.text("Text", .init()), .image(photo.id)])
            article.photos = [.init(id: photo.id, caption: "Synthetic photo")]
            _ = try source.saveArticle(article, previousRevision: nil)
            if number == 1 {
                let other = try PreparedOriginal.prepare(url, staging: source.importStaging,
                                                          limits: config.imports, remainingBytes: size)
                var shared = AttachmentDraft(other); shared.attachment.confirmed = true
                let repeated = PrintAttempt(modelID: model.id)
                try source.save(model: model, attempt: repeated, photos: [], attachments: [shared])
                ids.append(repeated.id)
            }
            try FileManager.default.removeItem(at: url)
        }
        rss("import")
        #expect(expectedOriginals.count == 7)
        let comparison = ComparisonNote(modelID: model.id, attemptIDs: Array(ids.prefix(2)), text: "Synthetic comparison")
        try source.saveComparisonNote(comparison)
        let evidence = try source.technicalSources(for: model.id)
        let first = try #require(evidence.first)
        let wiki = try source.ingestTechnicalSources(modelID: model.id, selected: [first.reference])
        var prior = PrintModel(); prior.title = "Keep prior"
        try target.save(model: prior, attempt: PrintAttempt(modelID: prior.id), photos: [])

        let url = parent.appendingPathComponent("large.filamentbackup")
        try source.writeBackup(to: url)
        rss("export")
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let bytes = try #require((attributes[.size] as? NSNumber)?.int64Value)
        #expect(bytes > Int64(1.4 * 1024 * 1024 * 1024))
        let preview = try RestorePreview.read(url, configuration: config)
        rss("verify")
        #expect(preview.models == 1 && preview.attempts == 8 && preview.photos == 7 && preview.attachments == 8)
        #expect(preview.comparisonNotes == 1 && preview.technicalWikis == 1)
        #expect(try target.contents().models == [prior])
        let recovery = try target.restore(preview)
        rss("restore")
        #expect(try target.contents().models == [model])
        #expect(Set(try target.contents().attempts.map(\.id)) == Set(ids))
        #expect(try target.comparisonNote(for: model.id) == comparison)
        #expect(try target.technicalWiki(for: model.id) == wiki)
        #expect(try Dictionary(uniqueKeysWithValues: target.articles().map { ($0.id, $0) }) == Dictionary(uniqueKeysWithValues: source.articles().map { ($0.id, $0) }))
        for (id, digest) in photoDigests { #expect(try target.photos(for: id).first?.digest == digest) }
        let originals = destination.appendingPathComponent("originals")
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: originals.path)) == expectedOriginals)
        for digest in expectedOriginals {
            let (handle, count) = try StreamingBackup.opened(originals.appendingPathComponent(digest))
            #expect(count == size)
            #expect(StreamingBackup.hex(try StreamingBackup.hash(handle, count: size)) == digest)
            try handle.close()
        }
        // Recovery backup was generated before replacing the old archive.
        let previous = try RestorePreview.read(recovery, configuration: config)
        #expect(previous.models == 1)
        // Replace the already-large destination with a different snapshot, then
        // restore the large pre-replacement recovery file. Neither operation may
        // rely on the legacy aggregate cap.
        let largeRecovery = try target.restore(previous)
        #expect(try target.contents().models == [prior])
        let largePrevious = try RestorePreview.read(largeRecovery, configuration: config)
        #expect(largePrevious.attempts == 8 && largePrevious.attachments == 8 && largePrevious.photos == 7)
        try target.restore(largePrevious)
        rss("recover large")
        #expect(try target.contents().models == [model])
        #expect(try Dictionary(uniqueKeysWithValues: target.articles().map { ($0.id, $0) }) == Dictionary(uniqueKeysWithValues: source.articles().map { ($0.id, $0) }))
        for (id, digest) in photoDigests { #expect(try target.photos(for: id).first?.digest == digest) }
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: originals.path)) == expectedOriginals)
        for digest in expectedOriginals {
            let (handle, count) = try StreamingBackup.opened(originals.appendingPathComponent(digest))
            #expect(count == size)
            #expect(StreamingBackup.hex(try StreamingBackup.hash(handle, count: size)) == digest)
            try handle.close()
        }
        var usage = rusage()
        if getrusage(RUSAGE_SELF, &usage) == 0 {
            print("Streaming fixture: \(bytes) bytes, process max RSS \(usage.ru_maxrss) bytes")
        }
    }

    @Test func corruptionAndExistingDestinationDoNotReplaceArchive() async throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root.appendingPathComponent("store"), configuration: config)
        let other = try PrintStore(root: root.appendingPathComponent("other"), configuration: config)
        var model = PrintModel(); model.title = "Source"
        let attempt = PrintAttempt(modelID: model.id)
        let photo = try PrintPhoto(bytes: ImportFixtures.jpeg(), configuration: config)
        try store.save(model: model, attempt: attempt, photos: [photo])
        var preserved = PrintModel(); preserved.title = "Preserved"
        try other.save(model: preserved, attempt: PrintAttempt(modelID: preserved.id), photos: [])
        let url = root.appendingPathComponent("backup.filamentbackup")
        try store.writeBackup(to: url)
        let original = try Data(contentsOf: url)
        #expect(throws: ArchiveError.backupDestinationExists) { try store.writeBackup(to: url) }
        #expect(try Data(contentsOf: url) == original)
        let preview = try RestorePreview.read(url, configuration: config)
        let cancelURL = root.appendingPathComponent("cancelled")
        let cancelledExport = Task { @MainActor in try store.writeBackup(to: cancelURL) }
        cancelledExport.cancel()
        await #expect(throws: CancellationError.self) { try await cancelledExport.value }
        #expect(!FileManager.default.fileExists(atPath: cancelURL.path))
        let cancelledPreview = Task { @MainActor in try RestorePreview.read(url, configuration: config) }
        cancelledPreview.cancel()
        await #expect(throws: CancellationError.self) { _ = try await cancelledPreview.value }
        let cancelledRestore = Task { @MainActor in try other.restore(preview) }
        cancelledRestore.cancel()
        await #expect(throws: CancellationError.self) { _ = try await cancelledRestore.value }
        #expect(try other.contents().models == [preserved])
        let interrupted = root.appendingPathComponent("interrupted")
        #expect(throws: ArchiveError.unavailable) {
            try StreamingBackup.write(to: interrupted) { handle in
                try handle.write(contentsOf: Data([1, 2, 3]))
                throw ArchiveError.unavailable
            }
        }
        #expect(!FileManager.default.fileExists(atPath: interrupted.path))
        #expect(!((try FileManager.default.contentsOfDirectory(atPath: root.path)).contains { $0.hasPrefix(".filament-backup-") }))
        let invalid = root.appendingPathComponent("damaged")
        var changed = original; changed[changed.count - 1] ^= 0x7f
        try changed.write(to: invalid)
        #expect(throws: (any Error).self) { _ = try RestorePreview.read(invalid, configuration: config) }
        try original.dropLast().write(to: invalid)
        #expect(throws: (any Error).self) { _ = try RestorePreview.read(invalid, configuration: config) }
        #expect(try other.contents().models == [preserved])
        try changed.write(to: url)
        // A modified source pathname after preview does not alter the staged reviewed snapshot.
        let recovery = try other.restore(preview)
        #expect(try other.contents().models == [model])
        #expect(try other.photos(for: attempt.id).first?.digest == photo.digest)
        try other.restore(RestorePreview.read(recovery, configuration: config))
        #expect(try other.contents().models == [preserved])
    }
}
