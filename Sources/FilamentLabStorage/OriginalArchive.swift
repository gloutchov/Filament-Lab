import CryptoKit
import Darwin
import Foundation
import FilamentLabCore
import FilamentLabImport

struct BackupOriginal: Codable, Sendable {
    let digest: String
    let bytes: Data

    static func hash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}

struct OriginalArchive: Sendable {
    let root: URL
    let staging: URL
    private let originals: URL

    init(root: URL) throws {
        self.root = root
        staging = try Self.protectedDirectory(root, "import-staging")
        originals = try Self.protectedDirectory(root, "originals")
    }

    func inspect(_ attachment: PrintAttachment) throws -> BackupOriginal {
        try inspect(attachment, deadline: nil)
    }

    func inspect(_ attachment: PrintAttachment, deadline: ContinuousClock.Instant?) throws -> BackupOriginal {
        let path = try path(for: attachment.digest)
        let fd = open(path.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw ArchiveError.invalidAttachment }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var state = stat()
        guard fstat(fd, &state) == 0, state.st_mode & S_IFMT == S_IFREG,
              state.st_uid == geteuid(), state.st_nlink == 1, state.st_mode & 0o077 == 0,
              state.st_size == attachment.byteCount, state.st_size >= 0 else {
            throw ArchiveError.invalidAttachment
        }

        var bytes = Data()
        bytes.reserveCapacity(attachment.byteCount)
        var checksum = SHA256()
        while bytes.count < attachment.byteCount {
            if let deadline {
                try Task.checkCancellation()
                guard .now < deadline else { throw GeometryError.timedOut }
            }
            guard let block = try handle.read(upToCount: min(attachment.byteCount - bytes.count, 256 * 1024)),
                  !block.isEmpty else { throw ArchiveError.invalidAttachment }
            checksum.update(data: block)
            bytes.append(block)
        }
        guard try handle.read(upToCount: 1)?.isEmpty != false,
              checksum.finalize().map({ String(format: "%02x", $0) }).joined() == attachment.digest
        else { throw ArchiveError.invalidAttachment }
        return BackupOriginal(digest: attachment.digest, bytes: bytes)
    }

    func write(_ attachment: PrintAttachment, to output: FileHandle? = nil) throws {
        let url = try path(for: attachment.digest)
        guard try verifyAttributes(url, count: attachment.byteCount) else { throw ArchiveError.invalidAttachment }
        let (reader, size) = try StreamingBackup.opened(url)
        defer { try? reader.close() }
        var info = stat()
        guard size == UInt64(attachment.byteCount), fstat(reader.fileDescriptor, &info) == 0,
              info.st_uid == geteuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0 else { throw ArchiveError.invalidAttachment }
        guard StreamingBackup.hex(try StreamingBackup.hash(reader, count: attachment.byteCount, output: output)) == attachment.digest,
              try reader.read(upToCount: 1)?.isEmpty != false else { throw ArchiveError.invalidAttachment }
    }

    func restoreStream(_ digest: String, size: Int, from backup: VerifiedStreamingBackup) throws -> Bool {
        try install(digest, size: size) { try backup.copyOriginal(digest, to: $0) }
    }

    func copy(_ attachment: PrintAttachment, from source: OriginalArchive) throws {
        _ = try install(attachment.digest, size: attachment.byteCount) { try source.write(attachment, to: $0) }
    }

    private func install(_ digest: String, size: Int, write: (FileHandle) throws -> Void) throws -> Bool {
        if try existing(digest, size: size) { return false }
        let temporary = staging.appendingPathComponent(UUID().uuidString)
        let output = try StreamingBackup.newFile(temporary)
        defer { try? output.close(); _ = unlink(temporary.path) }
        try write(output)
        try output.synchronize(); try output.close()
        try promote(temporary, digest: digest)
        return true
    }

    func add(_ attachment: PrintAttachment, from prepared: PreparedOriginal, seconds: Int) throws -> Bool {
        if try existing(attachment.digest, size: attachment.byteCount) { return false }
        let temporary = staging.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try prepared.materialize(to: temporary, matching: attachment, timeLimit: seconds)
        try promote(temporary, digest: attachment.digest)
        return true
    }

    func restore(_ previous: BackupOriginal) throws -> Bool {
        if try existing(previous.digest, size: previous.bytes.count) { return false }
        let temporary = staging.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard FileManager.default.createFile(atPath: temporary.path, contents: previous.bytes,
                                             attributes: [.posixPermissions: 0o600]) else {
            throw ArchiveError.unavailable
        }
        let handle = try FileHandle(forWritingTo: temporary)
        defer { try? handle.close() }
        try handle.synchronize()
        try promote(temporary, digest: previous.digest)
        return true
    }

    func rollback(_ promoted: Set<String>) {
        for digest in promoted {
            if let url = try? path(for: digest) { try? FileManager.default.removeItem(at: url) }
        }
    }

    func reconcile(_ referenced: Set<String>, clearStaging: Bool = false) throws {
        let urls = try FileManager.default.contentsOfDirectory(at: originals, includingPropertiesForKeys: nil)
        for url in urls where PrintAttachment.isDigest(url.lastPathComponent) && !referenced.contains(url.lastPathComponent) {
            Self.removeOwnedRegularFile(url)
        }
        if clearStaging {
            let temporary = try FileManager.default.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)
            for url in temporary where UUID(uuidString: url.lastPathComponent) != nil { Self.removeOwnedRegularFile(url) }
        }
    }

    private func existing(_ digest: String, size: Int) throws -> Bool {
        guard try verifyAttributes(path(for: digest), count: size) else { return false }
        // Verify the identity of a stored original using bounded chunks.
        let url = try path(for: digest)
        let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw ArchiveError.unavailable }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var state = stat()
        guard fstat(fd, &state) == 0, state.st_mode & S_IFMT == S_IFREG,
              state.st_uid == geteuid(), state.st_size == size, state.st_nlink == 1
        else { throw ArchiveError.invalidAttachment }
        var checksum = SHA256()
        var remaining = size
        while remaining > 0 {
            try autoreleasepool {
                guard let block = try handle.read(upToCount: min(remaining, 256 * 1024)), !block.isEmpty
                else { throw ArchiveError.invalidAttachment }
                remaining -= block.count
                checksum.update(data: block)
            }
        }
        guard checksum.finalize().map({ String(format: "%02x", $0) }).joined() == digest,
              try handle.read(upToCount: 1)?.isEmpty != false
        else { throw ArchiveError.invalidAttachment }
        return true
    }

    private func promote(_ temporary: URL, digest: String) throws {
        let final = try path(for: digest)
        guard link(temporary.path, final.path) == 0 else { throw ArchiveError.unavailable }
        // The temporary path is unlinked by the caller, leaving one managed pathname.
    }

    private func path(for digest: String) throws -> URL {
        guard PrintAttachment.isDigest(digest) else { throw ArchiveError.invalidAttachment }
        return originals.appendingPathComponent(digest)
    }

    private func verifyAttributes(_ url: URL, count: Int) throws -> Bool {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return false }
            throw ArchiveError.unavailable
        }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid(), info.st_nlink == 1,
              info.st_size == count, info.st_mode & 0o077 == 0 else { throw ArchiveError.invalidAttachment }
        return true
    }

    private static func protectedDirectory(_ root: URL, _ name: String) throws -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        guard mkdir(url.path, 0o700) == 0 || errno == EEXIST else { throw ArchiveError.unavailable }
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              info.st_uid == geteuid(), info.st_mode & 0o077 == 0 else { throw ArchiveError.unavailable }
        return url
    }

    private static func removeOwnedRegularFile(_ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid()
        else { return }
        _ = unlink(url.path)
    }
}
