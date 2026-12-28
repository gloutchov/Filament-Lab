import Foundation
import SwiftData

enum ArchiveSchema: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [ModelRecord.self, AttemptRecord.self, PhotoRecord.self] }

    @Model
    final class ModelRecord {
        @Attribute(.unique) var id: UUID
        var payload: Data

        init(id: UUID, payload: Data) {
            self.id = id
            self.payload = payload
        }
    }

    @Model
    final class AttemptRecord {
        @Attribute(.unique) var id: UUID
        var payload: Data

        init(id: UUID, payload: Data) {
            self.id = id
            self.payload = payload
        }
    }

    @Model
    final class PhotoRecord {
        @Attribute(.unique) var id: UUID
        var attemptID: UUID
        var position: Int
        var digest: Data
        var byteCount: Int
        @Attribute(.externalStorage) var bytes: Data

        init(photo: PrintPhoto, attemptID: UUID, position: Int) {
            self.id = photo.id
            self.attemptID = attemptID
            self.position = position
            self.digest = photo.digest
            self.byteCount = photo.bytes.count
            self.bytes = photo.bytes
        }

        var photo: PrintPhoto { PrintPhoto(id: id, bytes: bytes, digest: digest) }
    }
}

enum EditorialArchiveSchema: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(2, 0, 0) }
    static var models: [any PersistentModel.Type] { ArchiveSchema.models + [ArticleRecord.self] }

    @Model
    final class ArticleRecord {
        @Attribute(.unique) var attemptID: UUID
        var payload: Data

        init(attemptID: UUID, payload: Data) {
            self.attemptID = attemptID
            self.payload = payload
        }
    }
}

enum ComparisonArchiveSchema: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(3, 0, 0) }
    static var models: [any PersistentModel.Type] { EditorialArchiveSchema.models + [NoteRecord.self] }

    @Model
    final class NoteRecord {
        @Attribute(.unique) var modelID: UUID
        var payload: Data

        init(modelID: UUID, payload: Data) {
            self.modelID = modelID
            self.payload = payload
        }
    }
}

enum TechnicalArchiveSchema: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(4, 0, 0) }
    static var models: [any PersistentModel.Type] { ComparisonArchiveSchema.models + [WikiRecord.self] }

    @Model
    final class WikiRecord {
        @Attribute(.unique) var modelID: UUID
        var payload: Data

        init(modelID: UUID, payload: Data) {
            self.modelID = modelID
            self.payload = payload
        }
    }
}

enum ArchiveMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [ArchiveSchema.self, EditorialArchiveSchema.self, ComparisonArchiveSchema.self, TechnicalArchiveSchema.self]
    }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: ArchiveSchema.self, toVersion: EditorialArchiveSchema.self),
         .lightweight(fromVersion: EditorialArchiveSchema.self, toVersion: ComparisonArchiveSchema.self),
         .lightweight(fromVersion: ComparisonArchiveSchema.self, toVersion: TechnicalArchiveSchema.self)]
    }
}
