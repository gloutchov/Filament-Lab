import CryptoKit
import Foundation
import FilamentLabCore

struct PhotoGroup: Codable, Sendable {
    let attemptID: UUID
    let photos: [PrintPhoto]
}

struct ArchiveSnapshot: Codable, Sendable {
    let models: [PrintModel]
    let attempts: [PrintAttempt]
    let groups: [PhotoGroup]

    func validate(configuration: Configuration) throws {
        let modelIDs = Set(models.map(\.id))
        let attemptIDs = Set(attempts.map(\.id))
        let groupIDs = Set(groups.map(\.attemptID))
        guard modelIDs.count == models.count, attemptIDs.count == attempts.count,
              groupIDs.count == groups.count, groupIDs.isSubset(of: attemptIDs),
              attempts.allSatisfy({ modelIDs.contains($0.modelID) })
        else { throw ArchiveError.invalidBackup }
        var photoIDs = Set<UUID>()
        for model in models { _ = try model.normalized() }
        for attempt in attempts { _ = try attempt.normalized() }
        for group in groups {
            guard group.photos.count <= configuration.photosPerAttempt else { throw ArchiveError.tooLarge }
            for photo in group.photos {
                guard photoIDs.insert(photo.id).inserted else { throw ArchiveError.invalidBackup }
                try photo.verify(configuration: configuration)
            }
        }
    }
}

enum BackupCodec {
    struct Envelope: Codable {
        let format: String
        let version: Int
        let payload: Data
        let checksum: Data
    }

    static func encode(_ snapshot: ArchiveSnapshot, maxBytes: Int) throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let payload = try encoder.encode(snapshot)
        guard payload.count <= maxBytes else { throw ArchiveError.tooLarge }
        let archive = Envelope(format: "Filament Lab", version: 1, payload: payload,
                               checksum: Data(SHA256.hash(data: payload)))
        let bytes = try encoder.encode(archive)
        guard bytes.count <= maxBytes else { throw ArchiveError.tooLarge }
        return bytes
    }

    static func decode(_ bytes: Data, configuration: Configuration) throws -> ArchiveSnapshot {
        guard bytes.count <= configuration.backupBytes else { throw ArchiveError.tooLarge }
        let decoder = PropertyListDecoder()
        do {
            let envelope = try decoder.decode(Envelope.self, from: bytes)
            guard envelope.format == "Filament Lab" else { throw ArchiveError.invalidBackup }
            guard envelope.version == 1 else { throw ArchiveError.unsupportedBackup }
            guard Data(SHA256.hash(data: envelope.payload)) == envelope.checksum else {
                throw ArchiveError.invalidBackup
            }
            let snapshot = try decoder.decode(ArchiveSnapshot.self, from: envelope.payload)
            try snapshot.validate(configuration: configuration)
            return snapshot
        } catch let error as ArchiveError {
            throw error
        } catch {
            throw ArchiveError.invalidBackup
        }
    }
}
