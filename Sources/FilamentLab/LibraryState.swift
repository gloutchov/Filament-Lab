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
    private(set) var revision: UInt64 = 0
    private(set) var store: PrintStore?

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
        do {
            let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true)
            let identifier = Bundle.main.bundleIdentifier
            let name: String
            switch identifier {
            case "it.glaucosilvestri.filamentlab": name = "Filament Lab"
            // The first published bundle used this name and identifier.
            case "it.glaucosilvestri.filamentlab.review": name = "Filament Lab Review"
            case "it.glaucosilvestri.filamentlab.review.isolated": name = "Filament Lab Review"
            default: name = "Filament Lab Development"
            }
            store = try PrintStore(root: support.appendingPathComponent(name, isDirectory: true),
                                   configuration: config)
            if let store { try BlogEdition.recover(in: store.blogStagingParent) }
            try reload()
        } catch {
            startupError = error
        }
    }

    func reload() throws {
        guard let store else { throw ArchiveError.unavailable }
        let contents = try store.contents()
        models = contents.models.sorted {
            $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        attempts = contents.attempts.sorted {
            ($0.date ?? .distantPast, $0.id.uuidString) > ($1.date ?? .distantPast, $1.id.uuidString)
        }
        revision &+= 1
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
