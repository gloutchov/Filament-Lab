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
