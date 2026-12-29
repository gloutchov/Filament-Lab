import CryptoKit
import Darwin
import Foundation
import FilamentLabCore

struct PhotoIndex: Codable, Sendable {
    struct Item: Codable, Sendable {
        let id: UUID
        let byteCount: Int
        let digest: Data
    }
    let attemptID: UUID
    let photos: [Item]
}

/// The v6 file contains a small, checked metadata manifest followed by raw photos
/// and unique originals, in manifest order. No paths are derived from file contents.
struct StreamingManifest: Codable, Sendable {
    let snapshot: ArchiveSnapshot
    let photos: [PhotoIndex]

    func validate(_ config: Configuration) throws {
        guard snapshot.groups.isEmpty, snapshot.originals == nil else { throw ArchiveError.invalidBackup }
        try snapshot.validateMetadata(photoGroups: photos, configuration: config)
    }

    func originals(_ config: Configuration) throws -> [(String, Int)] {
        try ArchiveSnapshot.references(snapshot.attempts, configuration: config).sorted { $0.key < $1.key }
    }
}

enum StreamingBackup {
    static let magic = Data("FLBACK6\n".utf8)
    // Metadata only; unrelated to the aggregate media size. Bounds decoding of untrusted input.
    static let manifestLimit = 64 * 1024 * 1024
    static let chunk = 256 * 1024

    static func opened(_ url: URL) throws -> (FileHandle, UInt64) {
        let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw ArchiveError.unavailable }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0 else {
            try? file.close(); throw ArchiveError.invalidBackup
        }
        return (file, UInt64(info.st_size))
    }

    static func exact(_ file: FileHandle, _ count: Int) throws -> Data {
        guard count >= 0 else { throw ArchiveError.invalidBackup }
        var data = Data()
        data.reserveCapacity(count)
        while data.count < count {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let part = try file.read(upToCount: min(chunk, count - data.count)), !part.isEmpty else {
                    throw ArchiveError.invalidBackup
                }
                data.append(part)
            }
        }
        return data
    }

    static func hash(_ file: FileHandle, count: Int, output: FileHandle? = nil) throws -> Data {
        var digest = SHA256()
        var left = count
        while left > 0 {
            try Task.checkCancellation()
            try autoreleasepool {
                let part = try exact(file, min(chunk, left))
                digest.update(data: part)
                if let output { try output.write(contentsOf: part) }
                left -= part.count
            }
        }
        return Data(digest.finalize())
    }

    static func hex(_ value: Data) -> String { value.map { String(format: "%02x", $0) }.joined() }

    static func header(_ manifest: StreamingManifest) throws -> Data {
        let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
        let bytes = try encoder.encode(manifest)
        guard bytes.count <= manifestLimit else { throw ArchiveError.tooLarge }
        var size = UInt64(bytes.count).bigEndian
        var result = magic
        withUnsafeBytes(of: &size) { result.append(contentsOf: $0) }
        result.append(Data(SHA256.hash(data: bytes)))
        result.append(bytes)
        return result
    }

    static func readManifest(_ file: FileHandle) throws -> StreamingManifest {
        guard try exact(file, magic.count) == magic else { throw ArchiveError.invalidBackup }
        let raw = try exact(file, 8)
        let count = raw.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard count > 0, count <= UInt64(manifestLimit) else { throw ArchiveError.invalidBackup }
        let expected = try exact(file, 32)
        let data = try exact(file, Int(count))
        guard Data(SHA256.hash(data: data)) == expected else { throw ArchiveError.invalidBackup }
        do { return try PropertyListDecoder().decode(StreamingManifest.self, from: data) }
        catch { throw ArchiveError.invalidBackup }
    }

    static func newFile(_ url: URL) throws -> FileHandle {
        let fd = open(url.path, O_WRONLY | O_CLOEXEC | O_NOFOLLOW | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else { throw ArchiveError.unavailable }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    /// Publish only a synchronized complete file, exclusively, without replacing an existing backup.
    static func write(to url: URL, body: (FileHandle) throws -> Void) throws {
        try Task.checkCancellation()
        guard url.isFileURL else { throw ArchiveError.unavailable }
        var existing = stat()
        guard lstat(url.path, &existing) != 0 else { throw ArchiveError.backupDestinationExists }
        guard errno == ENOENT else { throw ArchiveError.unavailable }
        let temp = url.deletingLastPathComponent().appendingPathComponent(".filament-backup-\(UUID().uuidString)")
        let handle = try newFile(temp)
        defer { try? handle.close(); _ = unlink(temp.path) }
        try body(handle)
        try handle.synchronize()
        try handle.close()
        try Task.checkCancellation()
        // Both paths are in the same directory. Exclusive rename publishes a complete
        // file without replacing an existing pathname. Some filesystems only support link.
        if renamex_np(temp.path, url.path, UInt32(RENAME_EXCL)) != 0 {
            if errno == EEXIST { throw ArchiveError.backupDestinationExists }
            guard errno == ENOTSUP || errno == EINVAL else { throw ArchiveError.unavailable }
            guard link(temp.path, url.path) == 0 else {
                throw errno == EEXIST ? ArchiveError.backupDestinationExists : ArchiveError.unavailable
            }
        }
    }
}

/// A private, independent staged copy is retained between preview and confirmation.
/// The snapshot contains metadata only. Media bytes are bounded and rechecked on consumption.
final class VerifiedStreamingBackup: @unchecked Sendable {
    let manifest: StreamingManifest
    private let directory: URL
    private let file: URL
    private let photoOffsets: [UUID: UInt64]
    private let originalOffsets: [String: (UInt64, Int)]

    private init(manifest: StreamingManifest, directory: URL, file: URL,
                 photoOffsets: [UUID: UInt64], originalOffsets: [String: (UInt64, Int)]) {
        self.manifest = manifest; self.directory = directory; self.file = file
        self.photoOffsets = photoOffsets; self.originalOffsets = originalOffsets
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    static func stage(_ source: URL, configuration: Configuration) throws -> VerifiedStreamingBackup {
        try Task.checkCancellation()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("filament-restore-\(UUID().uuidString)", isDirectory: true)
        guard mkdir(dir.path, 0o700) == 0 else { throw ArchiveError.unavailable }
        do {
            let copy = dir.appendingPathComponent("backup")
            let (input, total) = try StreamingBackup.opened(source)
            defer { try? input.close() }
            let declared = try StreamingBackup.readManifest(input)
            try declared.validate(configuration)
            var expected = try input.offset()
            for count in declared.photos.flatMap({ $0.photos.map(\.byteCount) }) + (try declared.originals(configuration).map(\.1)) {
                let (sum, overflow) = expected.addingReportingOverflow(UInt64(count))
                guard !overflow else { throw ArchiveError.invalidBackup }
                expected = sum
            }
            guard expected == total else { throw ArchiveError.invalidBackup }
            try input.seek(toOffset: 0)
            let output = try StreamingBackup.newFile(copy)
            defer { try? output.close() }
            var remaining = total
            while remaining > 0 {
                try autoreleasepool {
                    let piece = try StreamingBackup.exact(input, Int(min(remaining, UInt64(StreamingBackup.chunk))))
                    try output.write(contentsOf: piece)
                    remaining -= UInt64(piece.count)
                }
            }
            guard try input.read(upToCount: 1)?.isEmpty != false else { throw ArchiveError.invalidBackup }
            try output.synchronize(); try output.close()
            let (reader, copySize) = try StreamingBackup.opened(copy)
            defer { try? reader.close() }
            guard copySize == total else { throw ArchiveError.invalidBackup }
            let manifest = try StreamingBackup.readManifest(reader)
            try manifest.validate(configuration)
            // Decode no unbounded media allocation; validate exact sizes, hashes, image format and all links.
            var photoOffsets: [UUID: UInt64] = [:]
            var originalOffsets: [String: (UInt64, Int)] = [:]
            for group in manifest.photos {
                for item in group.photos {
                    photoOffsets[item.id] = try reader.offset()
                    let bytes = try StreamingBackup.exact(reader, item.byteCount)
                    try PrintPhoto(id: item.id, bytes: bytes, digest: item.digest).verify(configuration: configuration)
                }
            }
            for (digest, size) in try manifest.originals(configuration) {
                originalOffsets[digest] = (try reader.offset(), size)
                guard StreamingBackup.hex(try StreamingBackup.hash(reader, count: size)) == digest else { throw ArchiveError.invalidBackup }
            }
            guard try reader.offset() == total, try reader.read(upToCount: 1)?.isEmpty != false else { throw ArchiveError.invalidBackup }
            try Task.checkCancellation()
            return Self(manifest: manifest, directory: dir, file: copy, photoOffsets: photoOffsets, originalOffsets: originalOffsets)
        } catch { try? FileManager.default.removeItem(at: dir); throw error }
    }

    func photo(_ item: PhotoIndex.Item, configuration: Configuration) throws -> PrintPhoto {
        guard let offset = photoOffsets[item.id] else { throw ArchiveError.invalidBackup }
        let (reader, _) = try StreamingBackup.opened(file)
        defer { try? reader.close() }
        try reader.seek(toOffset: offset)
        let photo = PrintPhoto(id: item.id, bytes: try StreamingBackup.exact(reader, item.byteCount), digest: item.digest)
        try photo.verify(configuration: configuration)
        return photo
    }

    func copyOriginal(_ digest: String, to destination: FileHandle) throws {
        guard let (offset, size) = originalOffsets[digest] else { throw ArchiveError.invalidBackup }
        let (reader, _) = try StreamingBackup.opened(file)
        defer { try? reader.close() }
        try reader.seek(toOffset: offset)
        guard StreamingBackup.hex(try StreamingBackup.hash(reader, count: size, output: destination)) == digest else { throw ArchiveError.invalidBackup }
    }
}
