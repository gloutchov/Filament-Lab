import CryptoKit
import Darwin
import Foundation

final class BlogStaging: Sendable {
    private static let prefix = ".filament-blog-"
    let directory: URL
    private let reserve: Int

    init(parent: URL, reserve: Int) throws {
        try Self.checkSpace(parent, bytes: 0, reserve: reserve)
        let directory = parent.appendingPathComponent(Self.prefix + UUID().uuidString, isDirectory: true)
        guard mkdir(directory.path, 0o700) == 0 else { throw Self.ioError() }
        self.directory = directory
        self.reserve = reserve
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    // The app calls this after taking the archive lock and before opening the blog.
    static func recover(in parent: URL) throws {
        let names = try FileManager.default.contentsOfDirectory(atPath: parent.path)
        for name in names where name.hasPrefix(prefix) && UUID(uuidString: String(name.dropFirst(prefix.count))) != nil {
            let item = parent.appendingPathComponent(name)
            var info = stat()
            guard lstat(item.path, &info) == 0, info.st_uid == geteuid(),
                  info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0 else { continue }
            try FileManager.default.removeItem(at: item)
        }
    }

    func writer(_ path: String) throws -> BlogResourceWriter {
        guard BlogEdition.validPath(path) else { throw BlogError.workspace }
        let fd = open(directory.appendingPathComponent(path).path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw Self.ioError() }
        return BlogResourceWriter(path: path, handle: FileHandle(fileDescriptor: fd, closeOnDealloc: true), staging: self)
    }

    func checkSpace(for bytes: Int) throws {
        try Self.checkSpace(directory, bytes: bytes, reserve: reserve)
    }

    static func checkSpace(_ directory: URL, bytes: Int, reserve: Int) throws {
        var info = statfs()
        guard statfs(directory.path, &info) == 0 else { throw ioError() }
        let available = UInt64(info.f_bavail) * UInt64(info.f_bsize)
        guard available >= UInt64(reserve), available - UInt64(reserve) >= UInt64(bytes)
        else { throw BlogError.diskSpace }
    }

    static func ioError() -> BlogError {
        [ENOSPC, EDQUOT].contains(errno) ? .diskSpace : .workspace
    }

    static func ioError(_ error: Error) -> BlogError {
        let reason = error as NSError
        if reason.domain == NSCocoaErrorDomain && reason.code == NSFileWriteOutOfSpaceError
            || reason.domain == NSPOSIXErrorDomain && [Int(ENOSPC), Int(EDQUOT)].contains(reason.code) {
            return .diskSpace
        }
        if let underlying = reason.userInfo[NSUnderlyingErrorKey] as? NSError,
           underlying.domain == NSPOSIXErrorDomain, [Int(ENOSPC), Int(EDQUOT)].contains(underlying.code) {
            return .diskSpace
        }
        return .workspace
    }
}

final class BlogResourceWriter {
    private let path: String
    private let handle: FileHandle
    private let staging: BlogStaging
    private var hash = SHA256()
    private var count = 0

    init(path: String, handle: FileHandle, staging: BlogStaging) {
        self.path = path
        self.handle = handle
        self.staging = staging
    }

    func append(_ text: String) throws { try append(Data(text.utf8)) }

    func append(_ data: Data) throws {
        try Task.checkCancellation()
        try staging.checkSpace(for: data.count)
        do { try handle.write(contentsOf: data) }
        catch { throw BlogStaging.ioError(error) }
        hash.update(data: data)
        count += data.count
    }

    func finish() throws -> BlogEdition.Resource {
        do { try handle.close() }
        catch { throw BlogStaging.ioError(error) }
        return .init(path: path, sha256: BlogEdition.hex(hash.finalize()), bytes: count)
    }
}
