import Darwin
import Foundation
import FilamentLabCore

enum ExclusiveFileExport {
    struct DestinationExists: Error {}

    static func write(in directory: URL, temporaryPrefix: String,
                      name: (Int) -> String?, body: (FileHandle) throws -> Void) throws -> String {
        try Task.checkCancellation()
        guard directory.isFileURL else { throw ArchiveError.unavailable }
        let folder = open(directory.path, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW)
        guard folder >= 0 else { throw ArchiveError.unavailable }
        defer { close(folder) }

        let temporary = temporaryPrefix + UUID().uuidString
        let fd = openat(folder, temporary, O_WRONLY | O_CLOEXEC | O_NOFOLLOW | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else { throw ArchiveError.unavailable }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close(); _ = unlinkat(folder, temporary, 0) }
        try body(handle)
        try handle.synchronize()
        try handle.close()

        var index = 0
        while let candidate = name(index) {
            try Task.checkCancellation()
            guard LocalFiles.isFileName(candidate) else { throw ArchiveError.unavailable }
            if try publish(temporary, as: candidate, in: folder) { return candidate }
            index += 1
        }
        throw DestinationExists()
    }

    private static func publish(_ temporary: String, as name: String, in folder: Int32) throws -> Bool {
        if renameatx_np(folder, temporary, folder, name, UInt32(RENAME_EXCL)) == 0 { return true }
        if errno == EEXIST { return false }
        // Some filesystems provide exclusive link but lack exclusive rename.
        guard errno == ENOTSUP || errno == EINVAL else { throw ArchiveError.unavailable }
        if linkat(folder, temporary, folder, name, 0) == 0 { return true }
        if errno == EEXIST { return false }
        throw ArchiveError.unavailable
    }
}
