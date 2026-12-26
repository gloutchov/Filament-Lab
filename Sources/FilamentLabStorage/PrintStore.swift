import Foundation
import SwiftData
import FilamentLabCore

public struct ArchiveContents: Sendable {
    public let models: [PrintModel]
    public let attempts: [PrintAttempt]
}

public struct RestorePreview: Sendable {
    public var models: Int { snapshot.models.count }
    public var attempts: Int { snapshot.attempts.count }
    public var photos: Int { snapshot.groups.reduce(0) { $0 + $1.photos.count } }

    let snapshot: ArchiveSnapshot

    public static func read(_ url: URL, configuration: Configuration) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let bytes = try LocalFiles.read(url, maxBytes: configuration.backupBytes)
        return try Self(snapshot: BackupCodec.decode(bytes, configuration: configuration))
    }
}

@MainActor
public final class PrintStore {
    private typealias ModelRecord = ArchiveSchema.ModelRecord
    private typealias AttemptRecord = ArchiveSchema.AttemptRecord
    private typealias PhotoRecord = ArchiveSchema.PhotoRecord

    private let root: URL
    private let configuration: Configuration
    private let lock: ArchiveLock
    private let container: ModelContainer
    private let context: ModelContext

    public init(root: URL, configuration: Configuration) throws {
        self.root = root
        self.configuration = configuration
        self.lock = try ArchiveLock(root: root)
        let schema = Schema(versionedSchema: ArchiveSchema.self)
        let database = ModelConfiguration(schema: schema, url: root.appendingPathComponent("archive.store"),
                                          cloudKitDatabase: .none)
        self.container = try ModelContainer(for: schema, configurations: [database])
        self.context = ModelContext(container)
        context.autosaveEnabled = false
    }

    public func contents() throws -> ArchiveContents {
        let models = try context.fetch(FetchDescriptor<ModelRecord>())
        let attempts = try context.fetch(FetchDescriptor<AttemptRecord>())
        let decoder = PropertyListDecoder()
        return try ArchiveContents(
            models: models.map { try decoder.decode(PrintModel.self, from: $0.payload) },
            attempts: attempts.map { try decoder.decode(PrintAttempt.self, from: $0.payload) }
        )
    }

    public func photos(for attemptID: UUID) throws -> [PrintPhoto] {
        try photoRecords(for: attemptID).map(\.photo)
    }

    public func save(model: PrintModel, attempt: PrintAttempt, photos: [PrintPhoto]) throws {
        let model = try model.normalized()
        let attempt = try attempt.normalized()
        guard attempt.modelID == model.id else { throw ArchiveError.invalidEntry }
        guard photos.count <= configuration.photosPerAttempt else { throw ArchiveError.tooLarge }
        guard Set(photos.map(\.id)).count == photos.count else { throw ArchiveError.invalidPhoto }
        try transaction {
            try put(model)
            try put(attempt)
            let current = Dictionary(uniqueKeysWithValues: try photoRecords(for: attempt.id).map { ($0.id, $0) })
            let retained = Set(photos.map(\.id))
            for record in current.values where !retained.contains(record.id) { context.delete(record) }
            for (position, photo) in photos.enumerated() {
                if let existing = current[photo.id] {
                    guard existing.digest == photo.digest else { throw ArchiveError.invalidPhoto }
                    existing.position = position
                } else {
                    try photo.verify(configuration: configuration)
                    let id = photo.id
                    var descriptor = FetchDescriptor<PhotoRecord>(predicate: #Predicate { $0.id == id })
                    descriptor.fetchLimit = 1
                    guard try context.fetch(descriptor).isEmpty else { throw ArchiveError.invalidPhoto }
                    context.insert(PhotoRecord(photo: photo, attemptID: attempt.id, position: position))
                }
            }
            try checkBackupCapacity()
        }
    }

    public func update(_ model: PrintModel) throws {
        let normalized = try model.normalized()
        try transaction { try put(normalized) }
    }

    public func archive(_ attempt: PrintAttempt, archived: Bool) throws {
        var changed = attempt
        changed.archived = archived
        try transaction { try put(changed.normalized()) }
    }

    public func backup() throws -> Data {
        try checkBackupCapacity()
        let content = try contents()
        let rows = try context.fetch(FetchDescriptor<PhotoRecord>(sortBy: [SortDescriptor(\.position)]))
        let groups = Dictionary(grouping: rows, by: \.attemptID)
            .map { PhotoGroup(attemptID: $0.key, photos: $0.value.map(\.photo)) }
        let snapshot = ArchiveSnapshot(models: content.models, attempts: content.attempts, groups: groups)
        return try BackupCodec.encode(snapshot, maxBytes: configuration.backupBytes)
    }

    public func prepareRestore(_ bytes: Data) throws -> RestorePreview {
        try RestorePreview(snapshot: BackupCodec.decode(bytes, configuration: configuration))
    }

    @discardableResult
    public func restore(_ preview: RestorePreview) throws -> URL {
        let safetyCopy = root.appendingPathComponent("before-restore-\(UUID().uuidString).filamentbackup")
        try backup().write(to: safetyCopy, options: .atomic)
        let snapshot = preview.snapshot
        try transaction {
            // Apply by stable identity so a snapshot may safely replace matching records.
            let keepModels = Set(snapshot.models.map(\.id))
            let keepAttempts = Set(snapshot.attempts.map(\.id))
            for row in try context.fetch(FetchDescriptor<ModelRecord>()) where !keepModels.contains(row.id) {
                context.delete(row)
            }
            for row in try context.fetch(FetchDescriptor<AttemptRecord>()) where !keepAttempts.contains(row.id) {
                context.delete(row)
            }
            for model in snapshot.models { try put(model.normalized()) }
            for attempt in snapshot.attempts { try put(attempt.normalized()) }
            let existing = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<PhotoRecord>())
                .map { ($0.id, $0) })
            let keepPhotos = Set(snapshot.groups.flatMap { $0.photos.map(\.id) })
            for row in existing.values where !keepPhotos.contains(row.id) { context.delete(row) }
            for group in snapshot.groups {
                for (position, photo) in group.photos.enumerated() {
                    if let row = existing[photo.id] {
                        row.attemptID = group.attemptID
                        row.position = position
                        if row.digest != photo.digest {
                            row.bytes = photo.bytes
                            row.byteCount = photo.bytes.count
                            row.digest = photo.digest
                        }
                    } else {
                        context.insert(PhotoRecord(photo: photo, attemptID: group.attemptID, position: position))
                    }
                }
            }
            try checkBackupCapacity()
        }
        return safetyCopy
    }

    private func checkBackupCapacity() throws {
        // Reserve headroom for plist structure, other archive fields and the checksum.
        let budget = configuration.backupBytes - 65_536
        var remaining = budget
        var photos = FetchDescriptor<PhotoRecord>()
        photos.propertiesToFetch = [\.byteCount]
        for photo in try context.fetch(photos) {
            guard photo.byteCount >= 0, photo.byteCount <= remaining - 256 else { throw ArchiveError.tooLarge }
            remaining -= photo.byteCount + 256
        }
        for row in try context.fetch(FetchDescriptor<ModelRecord>()) {
            guard row.payload.count <= remaining - 128 else { throw ArchiveError.tooLarge }
            remaining -= row.payload.count + 128
        }
        for row in try context.fetch(FetchDescriptor<AttemptRecord>()) {
            guard row.payload.count <= remaining - 128 else { throw ArchiveError.tooLarge }
            remaining -= row.payload.count + 128
        }
    }

    private func photoRecords(for attemptID: UUID) throws -> [PhotoRecord] {
        let descriptor = FetchDescriptor<PhotoRecord>(predicate: #Predicate { $0.attemptID == attemptID },
                                                      sortBy: [SortDescriptor(\.position)])
        return try context.fetch(descriptor)
    }

    private func put(_ model: PrintModel) throws {
        let id = model.id
        let bytes = try PropertyListEncoder().encode(model)
        if let row = try context.fetch(FetchDescriptor<ModelRecord>(predicate: #Predicate { $0.id == id })).first {
            row.payload = bytes
        } else {
            context.insert(ModelRecord(id: id, payload: bytes))
        }
    }

    private func put(_ attempt: PrintAttempt) throws {
        let id = attempt.id
        let bytes = try PropertyListEncoder().encode(attempt)
        if let row = try context.fetch(FetchDescriptor<AttemptRecord>(predicate: #Predicate { $0.id == id })).first {
            row.payload = bytes
        } else {
            context.insert(AttemptRecord(id: id, payload: bytes))
        }
    }

    private func transaction(_ changes: () throws -> Void) throws {
        do {
            try changes()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
