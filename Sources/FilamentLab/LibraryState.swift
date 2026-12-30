import Foundation
import Observation
import FilamentLabCore
import FilamentLabStorage
import FilamentLabImport
import FilamentLabPublishing

@MainActor @Observable
final class LibraryState {
    let config: Configuration
    let usedFallback: Bool
    var models: [PrintModel] = []
    var attempts: [PrintAttempt] = []
    var startupError: Error?
    var issue: Error?
    var activity: Activity?
    var archiveInUse = false
    private(set) var revision: UInt64 = 0
    private(set) var store: PrintStore?
    private(set) var archivePath: String?
    private(set) var archiveRecord: ArchiveLocationRecord?
    private(set) var relocatingArchive = false
    private(set) var archiveGeneration = UUID()
    private let locations: ArchiveLocations?

    enum Activity {
        case saved, exported, restored, deleted, attemptDeleted
    }

    init() {
        let bundle = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main : Bundle.module
        let configURL = bundle.url(forResource: "app.config", withExtension: "json")
        let bytes = configURL.flatMap { try? LocalFiles.read($0, maxBytes: 65_536) }
        let loaded = Configuration.load(bytes)
        config = loaded.configuration
        usedFallback = loaded.usedFallback
        let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
        locations = support.map { ArchiveLocations(support: $0, bundleID: Bundle.main.bundleIdentifier) }
        reopenArchive()
    }

    func reload() throws {
        guard let store else { throw ArchiveError.unavailable }
        updateContents(try store.contents())
    }

    private func updateContents(_ contents: ArchiveContents) {
        models = contents.models.sorted {
            $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        attempts = contents.attempts.sorted {
            ($0.date ?? .distantPast, $0.id.uuidString) > ($1.date ?? .distantPast, $1.id.uuidString)
        }
        revision &+= 1
    }

    func transferDestination(_ parent: URL) -> URL? { locations?.destination(in: parent) }

    func reopenArchive(authorizedFolder: ArchiveFolderAccess? = nil) {
        guard store == nil, !relocatingArchive else { return }
        do {
            guard let locations else { throw ArchiveLocationError.unavailable }
            let record = try ArchiveLocationRecord.read(from: locations.preferenceFile)
            archiveRecord = record
            let next: PrintStore
            let root: URL
            var refreshed: ArchiveLocationRecord?
            if let record {
                archivePath = record.pathHint
                let access = try authorizedFolder ?? ArchiveFolderAccess(bookmark: record.bookmark)
                try ArchiveLocationRecord.checkVolume(access.url)
                root = locations.destination(in: access.url)
                next = try PrintStore(root: root, configuration: config, locationID: record.id, folderAccess: access)
                if authorizedFolder != nil || access.stale || root.path != record.pathHint {
                    refreshed = try ArchiveLocationRecord(bookmark: access.bookmark(), id: record.id, pathHint: root.path)
                }
            } else {
                guard authorizedFolder == nil else { throw ArchiveLocationError.preferences }
                root = locations.standard
                archivePath = root.path
                next = try PrintStore(root: root, configuration: config)
            }
            try BlogEdition.recover(in: next.blogStagingParent)
            let contents = try next.contents()
            if let refreshed {
                try refreshed.write(to: locations.preferenceFile)
                archiveRecord = refreshed
            }
            adopt(next, at: root, contents: contents)
        } catch {
            startupError = error
        }
    }

    func checkArchiveAvailability() {
        guard let store, !relocatingArchive else { return }
        do { try store.checkLocation() } catch {
            self.store = nil
            startupError = error
            archiveGeneration = UUID()
            archiveInUse = false
        }
    }

    func moveArchive(to folder: ArchiveFolderAccess) async throws {
        guard !relocatingArchive, !archiveInUse else { throw ArchiveLocationError.busy }
        guard let source = store, let locations else { throw ArchiveLocationError.unavailable }
        relocatingArchive = true
        defer { relocatingArchive = false }
        let bookmark = try folder.bookmark()
        try await ArchiveRelocation.transfer(from: source, to: folder.url, folderName: locations.folderName, access: folder) {
            next, root, id in
            let contents = try next.contents()
            let record = ArchiveLocationRecord(bookmark: bookmark, id: id, pathHint: root.path)
            try record.write(to: locations.preferenceFile)
            archiveRecord = record
            adopt(next, at: root, contents: contents)
        }
    }

    private func adopt(_ next: PrintStore, at root: URL, contents: ArchiveContents) {
        store = next
        archivePath = root.path
        startupError = nil
        issue = nil
        activity = nil
        archiveInUse = false
        archiveGeneration = UUID()
        updateContents(contents)
    }

    func record(_ action: () throws -> Void) {
        do { try action() } catch { issue = error }
    }

    func save(_ model: PrintModel, _ attempt: PrintAttempt, _ photos: [PrintPhoto],
              _ attachments: [AttachmentDraft]) throws {
        guard let store else { throw ArchiveError.unavailable }
        try store.save(model: model, attempt: attempt, photos: photos, attachments: attachments)
        try reload()
        activity = .saved
    }

    func archive(_ model: PrintModel, to archived: Bool) {
        record {
            guard let store else { throw ArchiveError.unavailable }
            var changed = model
            changed.archived = archived
            try store.update(changed)
            try reload()
        }
    }

    func archive(_ attempt: PrintAttempt, to archived: Bool) {
        record {
            guard let store else { throw ArchiveError.unavailable }
            try store.archive(attempt, archived: archived)
            try reload()
        }
    }

    func deleteAttempt(_ deletion: AttemptDeletion) {
        record {
            guard let store else { throw ArchiveError.unavailable }
            try store.deleteAttempt(deletion)
            try reload()
            activity = .attemptDeleted
        }
    }
}
