import Darwin
import Foundation
import FilamentLabCore

package enum ArchiveLocationError: Error, Equatable, Sendable {
    case unavailable, preferences, occupied, insideArchive, unsupportedVolume, busy, copyMismatch, diskSpace
}

package final class ArchiveFolderAccess: Sendable {
    package let url: URL
    package let stale: Bool
    private let scoped: Bool

    package init(selected url: URL) {
        self.url = url
        stale = false
        scoped = url.startAccessingSecurityScopedResource()
    }

    package init(bookmark: Data) throws {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark,
                                 options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                 relativeTo: nil, bookmarkDataIsStale: &stale)
        else { throw ArchiveLocationError.unavailable }
        guard url.startAccessingSecurityScopedResource() else { throw ArchiveLocationError.unavailable }
        self.url = url
        self.stale = stale
        scoped = true
    }

    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }

    package func bookmark() throws -> Data {
        try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    }
}

package struct ArchiveLocationRecord: Codable, Equatable, Sendable {
    private static let maximum = 1024 * 1024
    private static let markerName = ".filament-archive-id"
    package let bookmark: Data
    package let id: UUID
    package let pathHint: String

    package init(bookmark: Data, id: UUID, pathHint: String) {
        self.bookmark = bookmark
        self.id = id
        self.pathHint = pathHint
    }

    package static func read(from file: URL) throws -> Self? {
        var info = stat()
        guard lstat(file.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw ArchiveLocationError.preferences
        }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid(), info.st_nlink == 1
        else { throw ArchiveLocationError.preferences }
        do {
            let record = try PropertyListDecoder().decode(Self.self, from: LocalFiles.read(file, maxBytes: maximum))
            guard !record.bookmark.isEmpty, record.pathHint.hasPrefix("/") else { throw ArchiveLocationError.preferences }
            return record
        } catch { throw ArchiveLocationError.preferences }
    }

    package func write(to file: URL) throws {
        let data = try PropertyListEncoder().encode(self)
        guard data.count <= Self.maximum else { throw ArchiveLocationError.preferences }
        let temporary = file.deletingLastPathComponent().appendingPathComponent(".archive-location-\(UUID().uuidString)")
        do {
            let output = try StreamingBackup.newFile(temporary)
            defer { try? output.close(); _ = unlink(temporary.path) }
            try output.write(contentsOf: data)
            try output.synchronize()
            try output.close()
            guard rename(temporary.path, file.path) == 0 else { throw ArchiveLocationError.preferences }
        } catch { throw ArchiveLocationError.preferences }
    }

    static func mark(_ root: URL, id: UUID) throws {
        let output = try StreamingBackup.newFile(root.appendingPathComponent(markerName))
        defer { try? output.close() }
        try output.write(contentsOf: Data(id.uuidString.utf8))
        try output.synchronize()
    }

    package static func verify(_ root: URL, id: UUID) throws {
        var info = stat()
        guard lstat(root.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              info.st_uid == geteuid(), info.st_mode & 0o077 == 0,
              lstat(root.appendingPathComponent("archive.store").path, &info) == 0,
              info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid(), info.st_nlink == 1, info.st_size > 0,
              let marker = try? LocalFiles.read(root.appendingPathComponent(markerName), maxBytes: 36),
              marker == Data(id.uuidString.utf8) else { throw ArchiveLocationError.unavailable }
    }

    package static func checkVolume(_ directory: URL) throws {
        guard let values = try? directory.resourceValues(forKeys: [.volumeIsLocalKey, .isDirectoryKey]),
              values.isDirectory == true else { throw ArchiveLocationError.unavailable }
        guard values.volumeIsLocal == true else { throw ArchiveLocationError.unsupportedVolume }
    }
}
