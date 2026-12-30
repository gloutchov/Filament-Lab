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
    var articles: [Article]?
    var comparisonNotes: [ComparisonNote]?
    var technicalWikis: [TechnicalWiki]?

    func matchesMetadata(of other: ArchiveSnapshot) -> Bool {
        models.sorted { $0.id < $1.id } == other.models.sorted { $0.id < $1.id }
            && attempts.sorted { $0.id < $1.id } == other.attempts.sorted { $0.id < $1.id }
            && (articles ?? []).sorted { $0.id < $1.id } == (other.articles ?? []).sorted { $0.id < $1.id }
            && (comparisonNotes ?? []).sorted { $0.modelID < $1.modelID } == (other.comparisonNotes ?? []).sorted { $0.modelID < $1.modelID }
            && (technicalWikis ?? []).sorted { $0.modelID < $1.modelID } == (other.technicalWikis ?? []).sorted { $0.modelID < $1.modelID }
    }

    func validate(configuration: Configuration) throws {
        let required = try ArchiveSnapshot.references(attempts, configuration: configuration)
        var archive = Set<String>()
        for original in originals ?? [] {
            guard archive.insert(original.digest).inserted, required[original.digest] == original.bytes.count,
                  BackupOriginal.hash(original.bytes) == original.digest else { throw ArchiveError.invalidBackup }
        }
        guard archive == Set(required.keys) else { throw ArchiveError.invalidBackup }
        for group in groups {
            for photo in group.photos { try photo.verify(configuration: configuration) }
        }
        try validateMetadata(photoGroups: groups.map { PhotoIndex(attemptID: $0.attemptID, photos: $0.photos.map {
            PhotoIndex.Item(id: $0.id, byteCount: $0.bytes.count, digest: $0.digest)
        }) }, configuration: configuration)
    }

    func validateMetadata(photoGroups: [PhotoIndex], configuration: Configuration) throws {
        let modelIDs = Set(models.map(\.id))
        let attemptIDs = Set(attempts.map(\.id))
        let groupIDs = Set(photoGroups.map(\.attemptID))
        guard modelIDs.count == models.count, attemptIDs.count == attempts.count,
              groupIDs.count == photoGroups.count, groupIDs.isSubset(of: attemptIDs),
              attempts.allSatisfy({ modelIDs.contains($0.modelID) }) else { throw ArchiveError.invalidBackup }
        for model in models { _ = try model.normalized() }
        for attempt in attempts { _ = try attempt.normalized() }
        _ = try ArchiveSnapshot.references(attempts, configuration: configuration)
        var photoIDs = Set<UUID>()
        for group in photoGroups {
            guard group.photos.count <= configuration.photosPerAttempt else { throw ArchiveError.tooLarge }
            for photo in group.photos {
                guard photoIDs.insert(photo.id).inserted, photo.byteCount > 0,
                      photo.byteCount <= configuration.photoBytes, photo.digest.count == 32 else { throw ArchiveError.invalidBackup }
            }
        }
        let articles = articles ?? []
        guard Set(articles.map(\.attemptID)).count == articles.count,
              Set(articles.map(\.id)).count == articles.count,
              articles.allSatisfy({ attemptIDs.contains($0.attemptID) }) else { throw ArchiveError.invalidBackup }
        let photosForAttempt = Dictionary(uniqueKeysWithValues: photoGroups.map { ($0.attemptID, Set($0.photos.map(\.id))) })
        for attempt in attempts {
            if let names = attempt.originalPhotoNames {
                guard names.keys.allSatisfy({ photosForAttempt[attempt.id]?.contains($0) == true }),
                      names.values.allSatisfy(LocalFiles.isFileName) else { throw ArchiveError.invalidBackup }
            }
        }
        for article in articles {
            try article.validate(attemptPhotoIDs: photosForAttempt[article.attemptID] ?? [], limits: configuration.editorial)
        }
        let notes = comparisonNotes ?? []
        let attemptModels = Dictionary(uniqueKeysWithValues: attempts.map { ($0.id, $0.modelID) })
        guard Set(notes.map(\.modelID)).count == notes.count,
              notes.allSatisfy({ modelIDs.contains($0.modelID) && !$0.text.isEmpty })
        else { throw ArchiveError.invalidBackup }
        for note in notes {
            guard (try? note.validated(attemptModels: attemptModels)) == note else { throw ArchiveError.invalidBackup }
        }
        let wikis = technicalWikis ?? []
        guard Set(wikis.map(\.modelID)).count == wikis.count,
              wikis.allSatisfy({ modelIDs.contains($0.modelID) }) else { throw ArchiveError.invalidBackup }
        for wiki in wikis {
            do {
                try wiki.validate(limits: configuration.wikiLimits)
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                guard try encoder.encode(wiki).count <= configuration.wikiLimits.journalBytes else {
                    throw ArchiveError.tooLarge
                }
            } catch { throw ArchiveError.invalidBackup }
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
        let archive = Envelope(format: "Filament Lab", version: 5, payload: payload,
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
            guard [1, 2, 3, 4, 5].contains(envelope.version) else { throw ArchiveError.unsupportedBackup }
            guard Data(SHA256.hash(data: envelope.payload)) == envelope.checksum else {
                throw ArchiveError.invalidBackup
            }
            let snapshot = try decoder.decode(ArchiveSnapshot.self, from: envelope.payload)
            if envelope.version == 1,
               snapshot.originals != nil || snapshot.attempts.contains(where: { $0.attachments != nil }) {
                throw ArchiveError.invalidBackup
            }
            if envelope.version < 3, snapshot.articles != nil { throw ArchiveError.invalidBackup }
            if envelope.version < 4,
               snapshot.comparisonNotes != nil || snapshot.attempts.contains(where: {
                   $0.comparisonContext != nil || $0.durationBasis != nil || $0.filamentBasis != nil
               }) { throw ArchiveError.invalidBackup }
            if envelope.version < 5, snapshot.technicalWikis != nil { throw ArchiveError.invalidBackup }
            try snapshot.validate(configuration: configuration)
            return snapshot
        } catch let error as ArchiveError {
            throw error
        } catch {
            throw ArchiveError.invalidBackup
        }
    }
}
