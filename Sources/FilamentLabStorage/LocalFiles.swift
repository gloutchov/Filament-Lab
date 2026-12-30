import Darwin
import Foundation
import FilamentLabCore

public enum LocalFiles {
    static func isFileName(_ value: String) -> Bool {
        !value.isEmpty && value != "." && value != ".." && value.utf8.count <= 512
            && !value.contains("/") && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    public static func read(_ url: URL, maxBytes: Int) throws -> Data {
        guard url.isFileURL, maxBytes > 0 else { throw ArchiveError.unavailable }
        let descriptor = url.withUnsafeFileSystemRepresentation { path in
            path.map { open($0, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK) } ?? -1
        }
        guard descriptor >= 0 else { throw ArchiveError.unavailable }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var attributes = stat()
        guard fstat(descriptor, &attributes) == 0,
              attributes.st_mode & S_IFMT == S_IFREG,
              attributes.st_size >= 0 else { throw ArchiveError.unavailable }
        guard attributes.st_size <= maxBytes else { throw ArchiveError.tooLarge }
        let bytes = try handle.read(upToCount: maxBytes + 1) ?? Data()
        guard bytes.count <= maxBytes else { throw ArchiveError.tooLarge }
        guard bytes.count == attributes.st_size else { throw ArchiveError.unavailable }
        return bytes
    }
}

final class ArchiveLock {
    private let descriptor: Int32

    init(root: URL, existingOnly: Bool = false) throws {
        guard root.isFileURL else { throw ArchiveError.unavailable }
        let path = root.path
        guard existingOnly || mkdir(path, 0o700) == 0 || errno == EEXIST else {
            throw ArchiveError.unavailable
        }
        var info = stat()
        guard lstat(path, &info) == 0, info.st_uid == geteuid(),
              info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0 else {
            throw ArchiveError.unavailable
        }
        let fd = open(root.appendingPathComponent("archive.lock").path,
                      O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK, 0o600)
        guard fd >= 0 else { throw ArchiveError.unavailable }
        do {
            guard fstat(fd, &info) == 0, Self.ownedFile(info), info.st_mode & 0o077 == 0 else {
                throw ArchiveError.unavailable
            }
            guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw ArchiveError.locked }
            for name in ["archive.store", "archive.store-wal", "archive.store-shm", "archive.store-journal"] {
                if lstat(root.appendingPathComponent(name).path, &info) == 0 {
                    guard Self.ownedFile(info) else { throw ArchiveError.unavailable }
                } else if errno != ENOENT || (existingOnly && name == "archive.store") {
                    throw ArchiveError.unavailable
                }
            }
        } catch {
            close(fd)
            throw error
        }
        descriptor = fd
    }

    private static func ownedFile(_ info: stat) -> Bool {
        info.st_uid == geteuid() && info.st_mode & S_IFMT == S_IFREG && info.st_nlink == 1
    }

    deinit { close(descriptor) }
}
