import Foundation
import SwiftData
import FilamentLabCore

/// A metadata snapshot and bounded readers shared by backup and relocation.
struct ArchiveExportSource: Sendable {
    let manifest: StreamingManifest
    let attachments: [PrintAttachment]
    let container: ModelContainer
    let originals: OriginalArchive
    let configuration: Configuration

    static func readPhoto<T>(id: UUID, attemptID: UUID, container: ModelContainer,
                             read: (ArchiveSchema.PhotoRecord) -> T) throws -> T? {
        let reader = ModelContext(container)
        var request = FetchDescriptor<ArchiveSchema.PhotoRecord>(predicate: #Predicate {
            $0.id == id && $0.attemptID == attemptID
        })
        request.fetchLimit = 1
        return try reader.fetch(request).first.map(read)
    }

    func photo(_ item: PhotoIndex.Item, attemptID: UUID) throws -> PrintPhoto {
        guard let photo = try Self.readPhoto(id: item.id, attemptID: attemptID, container: container, read: { $0.photo }),
              photo.digest == item.digest, photo.bytes.count == item.byteCount else { throw ArchiveError.invalidPhoto }
        try photo.verify(configuration: configuration)
        return photo
    }

    func auditMedia() throws {
        for group in manifest.photos {
            for item in group.photos {
                try Task.checkCancellation()
                _ = try autoreleasepool { try photo(item, attemptID: group.attemptID) }
            }
        }
        for attachment in attachments {
            try Task.checkCancellation()
            try originals.write(attachment)
        }
    }

    func writeBackup(to url: URL) throws {
        try StreamingBackup.write(to: url) { output in
            try output.write(contentsOf: StreamingBackup.header(manifest))
            for group in manifest.photos {
                for item in group.photos {
                    try Task.checkCancellation()
                    try autoreleasepool {
                        try output.write(contentsOf: photo(item, attemptID: group.attemptID).bytes)
                    }
                }
            }
            for attachment in attachments {
                try Task.checkCancellation()
                try originals.write(attachment, to: output)
            }
        }
    }
}
