import Foundation
import SwiftData
import FilamentLabCore
import FilamentLabImport

public struct ArchiveContents: Sendable {
    public let models: [PrintModel]
    public let attempts: [PrintAttempt]
}

public struct ModelDeletion: Equatable, Sendable {
    public let model: PrintModel
    let attemptIDs: Set<UUID>
    let comparisonNote: ComparisonNote?

    let wikiRevision: UUID?
    public var hasTechnicalWiki: Bool { wikiRevision != nil }

    public var attemptCount: Int { attemptIDs.count }
    public var hasComparisonNote: Bool { comparisonNote != nil }
}

public struct AttemptDeletion: Equatable, Sendable {
    public let attempt: PrintAttempt
    let photoIDs: [UUID]
    let articleRevision: UUID?
    let comparisonNote: ComparisonNote?
    public var isInComparisonNote: Bool { comparisonNote != nil }
    let wikiRevision: UUID?
    public var hasTechnicalSource: Bool { wikiRevision != nil }
}

public struct RestorePreview: Sendable {
    public var models: Int { snapshot.models.count }
    public var attempts: Int { snapshot.attempts.count }
    public var photos: Int { snapshot.groups.reduce(0) { $0 + $1.photos.count } }
    public var attachments: Int { snapshot.attempts.reduce(0) { $0 + ($1.attachments?.count ?? 0) } }
    public var comparisonNotes: Int { snapshot.comparisonNotes?.count ?? 0 }

    public var technicalWikis: Int { snapshot.technicalWikis?.count ?? 0 }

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

    let root: URL
    let configuration: Configuration
    private let lock: ArchiveLock
    private let originals: OriginalArchive
    private let container: ModelContainer
    let context: ModelContext

    public init(root: URL, configuration: Configuration) throws {
        self.root = root
        self.configuration = configuration
        self.lock = try ArchiveLock(root: root)
        self.originals = try OriginalArchive(root: root)
        let schema = Schema(versionedSchema: TechnicalArchiveSchema.self)
        let database = ModelConfiguration(schema: schema, url: root.appendingPathComponent("archive.store"),
                                          cloudKitDatabase: .none)
        self.container = try ModelContainer(for: schema, migrationPlan: ArchiveMigration.self, configurations: [database])
        self.context = ModelContext(container)
        context.autosaveEnabled = false
        try reconcileOriginals(clearStaging: true)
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

    package func geometryPreview(attachmentID: UUID, attemptID: UUID) async throws -> GeometryPreview {
        try Task.checkCancellation()
        var descriptor = FetchDescriptor<AttemptRecord>(predicate: #Predicate { $0.id == attemptID })
        descriptor.fetchLimit = 1
        guard let row = try context.fetch(descriptor).first,
              let attachment = try PropertyListDecoder().decode(PrintAttempt.self, from: row.payload)
                .attachments?.first(where: { $0.id == attachmentID && $0.confirmed })
        else { throw ArchiveError.invalidAttachment }
        guard attachment.report.format.canPreviewGeometry else { throw GeometryError.unsupported }
        let limits = configuration.geometryLimits
        guard attachment.byteCount > 0 else { throw GeometryError.empty }
        guard attachment.byteCount <= limits.inputBytes else { throw GeometryError.limit }

        let originals = originals
        let lineBytes = configuration.imports.lineBytes
        let worker = Task.detached(priority: .userInitiated) {
            let deadline = ContinuousClock.now.advanced(by: .seconds(limits.seconds))
            let original = try originals.inspect(attachment, deadline: deadline)
            return try GeometryDecoder.preview(original.bytes, format: attachment.report.format,
                                               limits: limits, lineBytes: lineBytes, deadline: deadline)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: { worker.cancel() }
    }

    package func comparisonPhotoIDs(for attemptID: UUID) throws -> [UUID] {
        try photoRecords(for: attemptID).map(\.id)
    }

    package func comparisonPhoto(id: UUID, attemptID: UUID) throws -> PrintPhoto? {
        try singlePhoto(id: id, attemptID: attemptID) { $0.photo }
    }

    package func blogPhoto(id: UUID, attemptID: UUID) throws -> Data? {
        try singlePhoto(id: id, attemptID: attemptID) { $0.bytes }
    }

    private func singlePhoto<T>(id: UUID, attemptID: UUID, read: (PhotoRecord) -> T) throws -> T? {
        // Use a short-lived context to release each externally stored photo after encoding.
        let reader = ModelContext(container)
        var request = FetchDescriptor<PhotoRecord>(predicate: #Predicate {
            $0.id == id && $0.attemptID == attemptID
        })
        request.fetchLimit = 1
        return try reader.fetch(request).first.map(read)
    }

    public var importStaging: URL { originals.staging }
    package var blogStagingParent: URL { root }

    public func save(model: PrintModel, attempt: PrintAttempt, photos: [PrintPhoto],
                     attachments: [AttachmentDraft]? = nil) throws {
        let model = try model.normalized()
        var attempt = try attempt.normalized()
        guard attempt.modelID == model.id else { throw ArchiveError.invalidEntry }
        guard photos.count <= configuration.photosPerAttempt else { throw ArchiveError.tooLarge }
        guard Set(photos.map(\.id)).count == photos.count else { throw ArchiveError.invalidPhoto }
        if let article = try article(for: attempt.id),
           !Set(article.photos.map(\.id)).isSubset(of: Set(photos.map(\.id))) {
            throw ArticleError.photoInArticle
        }
        let previous = try contents().attempts.first { $0.id == attempt.id }
        attempt.attachments = previous?.attachments
        if let attachments {
            try validateAttachments(attachments, previous: attempt.attachments ?? [])
            attempt.attachments = attachments.isEmpty ? nil : attachments.map(\.attachment)
        }
        var promoted = Set<String>()
        do {
            try transaction {
                if let previous, previous.modelID != attempt.modelID { try detachComparisonAttempt(previous) }
                try put(model)
                try put(attempt)
                try applyPhotos(photos, to: attempt.id)
                try checkBackupCapacity()
                for draft in attachments ?? [] {
                    if let prepared = draft.prepared,
                       try originals.add(draft.attachment, from: prepared, seconds: configuration.imports.secondsPerFile) {
                        promoted.insert(draft.attachment.digest)
                    }
                }
            }
        } catch {
            originals.rollback(promoted)
            throw error
        }
        if attachments != nil { try? reconcileOriginals() }
    }

    private func applyPhotos(_ photos: [PrintPhoto], to attemptID: UUID) throws {
        let current = Dictionary(uniqueKeysWithValues: try photoRecords(for: attemptID).map { ($0.id, $0) })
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
                context.insert(PhotoRecord(photo: photo, attemptID: attemptID, position: position))
            }
        }
    }

    public func update(_ model: PrintModel) throws {
        let normalized = try model.normalized()
        try transaction { try put(normalized) }
    }

    public func archive(_ attempt: PrintAttempt, archived: Bool) throws {
        guard var changed = try contents().attempts.first(where: { $0.id == attempt.id })
        else { throw ArchiveError.invalidEntry }
        changed.archived = archived
        try transaction { try put(changed.normalized()) }
    }

    public func prepareModelDeletion(_ id: UUID) throws -> ModelDeletion {
        let contents = try contents()
        guard let model = contents.models.first(where: { $0.id == id }) else { throw ArchiveError.modelDeletionChanged }
        let attempts = contents.attempts.filter { $0.modelID == id }
        return ModelDeletion(model: model, attemptIDs: Set(attempts.map(\.id)),
                             comparisonNote: try comparisonNote(for: id),
                             wikiRevision: try technicalWiki(for: id).events.last?.id)
    }

    public func deleteModel(_ deletion: ModelDeletion) throws {
        let id = deletion.model.id
        guard try prepareModelDeletion(id) == deletion,
              let model = try context.fetch(FetchDescriptor<ModelRecord>(predicate: #Predicate { $0.id == id })).first
        else { throw ArchiveError.modelDeletionChanged }

        try transaction {
            for attempt in try context.fetch(FetchDescriptor<AttemptRecord>()) where deletion.attemptIDs.contains(attempt.id) {
                try delete(attempt)
            }
            try deleteComparisonNote(for: id)
            try deleteTechnicalWiki(for: id)
            context.delete(model)
        }
        // Unlink managed copies only after committing the change. Startup retries this cleanup on failure.
        try? reconcileOriginals()
    }

    public func prepareAttemptDeletion(_ id: UUID) throws -> AttemptDeletion {
        guard let attempt = try contents().attempts.first(where: { $0.id == id }) else {
            throw ArchiveError.attemptDeletionChanged
        }
        let note = try comparisonNote(for: attempt.modelID)
        let wiki = try technicalWiki(for: attempt.modelID)
        return AttemptDeletion(attempt: attempt, photoIDs: try photoRecords(for: id).map(\.id),
                               articleRevision: try article(for: id)?.revision,
                               comparisonNote: note?.attemptIDs.contains(id) == true ? note : nil,
                               wikiRevision: wiki.sources.contains(where: { $0.record.attemptID == id })
                                   ? wiki.events.last?.id : nil)
    }

    public func deleteAttempt(_ deletion: AttemptDeletion) throws {
        let id = deletion.attempt.id
        guard try prepareAttemptDeletion(id) == deletion,
              let attempt = try context.fetch(FetchDescriptor<AttemptRecord>(predicate: #Predicate { $0.id == id })).first
        else { throw ArchiveError.attemptDeletionChanged }
        try transaction {
            try detachComparisonAttempt(deletion.attempt)
            try delete(attempt)
        }
        try? reconcileOriginals()
    }

    private func delete(_ attempt: AttemptRecord) throws {
        try deleteArticle(for: attempt.id)
        for photo in try photoRecords(for: attempt.id) { context.delete(photo) }
        context.delete(attempt)
    }

    public func backup() throws -> Data {
        try checkBackupCapacity()
        let content = try contents()
        let rows = try context.fetch(FetchDescriptor<PhotoRecord>(sortBy: [SortDescriptor(\.position)]))
        let groups = Dictionary(grouping: rows, by: \.attemptID)
            .map { PhotoGroup(attemptID: $0.key, photos: $0.value.map(\.photo)) }
        let links = content.attempts.flatMap { $0.attachments ?? [] }
        let distinct = Dictionary(grouping: links, by: \.digest)
        let copies = try distinct.keys.sorted().compactMap { key in try distinct[key]?.first.map(originals.inspect) }
        let snapshot = ArchiveSnapshot(models: content.models, attempts: content.attempts, groups: groups,
                                       originals: copies, articles: try articles(), comparisonNotes: try comparisonNotes(),
                                       technicalWikis: try technicalWikis())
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
        var promoted = Set<String>()
        do {
            try transaction {
                try applySnapshot(snapshot)
                try restoreArticles(snapshot.articles ?? [])
                try restoreComparisonNotes(snapshot.comparisonNotes ?? [])
                try restoreTechnicalWikis(snapshot.technicalWikis ?? [])
                try checkBackupCapacity()
                for original in snapshot.originals ?? [] where try originals.restore(original) {
                    promoted.insert(original.digest)
                }
            }
        } catch {
            originals.rollback(promoted)
            throw error
        }
        try? reconcileOriginals()
        return safetyCopy
    }

    private func applySnapshot(_ snapshot: ArchiveSnapshot) throws {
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
    }

    func checkBackupCapacity() throws {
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
        for size in try articleSizes() + comparisonNoteSizes() + technicalWikiSizes() {
            guard size <= remaining - 128 else { throw ArchiveError.tooLarge }
            remaining -= size + 128
        }
        let refs = try ArchiveSnapshot.references(contents().attempts, configuration: configuration)
        for size in refs.values {
            guard size <= remaining - 256 else { throw ArchiveError.tooLarge }
            remaining -= size + 256
        }
    }

    private func reconcileOriginals(clearStaging: Bool = false) throws {
        let links = try contents().attempts.flatMap { $0.attachments ?? [] }
        try originals.reconcile(Set(links.map(\.digest)), clearStaging: clearStaging)
    }

    private func validateAttachments(_ drafts: [AttachmentDraft], previous: [PrintAttachment]) throws {
        guard drafts.count <= configuration.imports.files else { throw ArchiveError.tooLarge }
        guard Set(drafts.map(\.id)).count == drafts.count else { throw ArchiveError.invalidAttachment }
        for draft in drafts {
            try draft.attachment.validate(maxBytes: configuration.imports.fileBytes)
            let source = draft.prepared?.attachment ?? previous.first { $0.id == draft.id }
            guard let source, draft.attachment.hasSameSource(as: source) else { throw ArchiveError.invalidAttachment }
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

    func transaction(_ changes: () throws -> Void) throws {
        do {
            try changes()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
