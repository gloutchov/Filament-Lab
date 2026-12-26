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
    var originals: [BackupOriginal]?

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
        let required = try ArchiveSnapshot.references(attempts, configuration: configuration)
        var archive = Set<String>()
        for original in originals ?? [] {
            guard archive.insert(original.digest).inserted, required[original.digest] == original.bytes.count,
                  BackupOriginal.hash(original.bytes) == original.digest else { throw ArchiveError.invalidBackup }
        }
        guard archive == Set(required.keys) else { throw ArchiveError.invalidBackup }
        for group in groups {
            guard group.photos.count <= configuration.photosPerAttempt else { throw ArchiveError.tooLarge }
            for photo in group.photos {
                guard photoIDs.insert(photo.id).inserted else { throw ArchiveError.invalidBackup }
                try photo.verify(configuration: configuration)
            }
        }
    }

    static func references(_ attempts: [PrintAttempt], configuration: Configuration) throws -> [String: Int] {
        var required: [String: Int] = [:]
        var linkIDs = Set<UUID>()
        for attempt in attempts {
            let links = attempt.attachments ?? []
            guard links.count <= configuration.imports.files else { throw ArchiveError.tooLarge }
            for link in links {
                try link.validate(maxBytes: configuration.imports.fileBytes)
                guard linkIDs.insert(link.id).inserted, required[link.digest, default: link.byteCount] == link.byteCount
                else { throw ArchiveError.invalidAttachment }
                required[link.digest] = link.byteCount
            }
        }
        return required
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
        let archive = Envelope(format: "Filament Lab", version: 2, payload: payload,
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
            guard [1, 2].contains(envelope.version) else { throw ArchiveError.unsupportedBackup }
            guard Data(SHA256.hash(data: envelope.payload)) == envelope.checksum else {
                throw ArchiveError.invalidBackup
            }
            let snapshot = try decoder.decode(ArchiveSnapshot.self, from: envelope.payload)
            if envelope.version == 1,
               snapshot.originals != nil || snapshot.attempts.contains(where: { $0.attachments != nil }) {
                throw ArchiveError.invalidBackup
            }
            try snapshot.validate(configuration: configuration)
            return snapshot
        } catch let error as ArchiveError {
            throw error
        } catch {
            throw ArchiveError.invalidBackup
        }
    }
}
