import Darwin
import Foundation
import FilamentLabCore

@MainActor
package enum ArchiveRelocation {
    package static func transfer(from source: PrintStore, to parent: URL, folderName: String,
                                 access: ArchiveFolderAccess? = nil,
                                 activate: (PrintStore, URL, UUID) throws -> Void) async throws {
        try Task.checkCancellation()
        try source.checkWritable()
        source.writesSuspended = true
        var activated = false
        defer { if !activated { source.writesSuspended = false } }

        let export = try source.archiveExportSource()
        let history = try source.blogHistory()
        let workspace = try RelocationWorkspace(parent: parent, folderName: folderName, source: source.root)
        defer { workspace.discardUnlessPublished() }
        let byteCounts = export.manifest.photos.flatMap { $0.photos.map(\.byteCount) } + export.attachments.map(\.byteCount)
        let mediaBytes = try byteCounts.reduce(0) { total, count in
            let (bytes, overflow) = total.addingReportingOverflow(count)
            guard !overflow else { throw ArchiveError.tooLarge }
            return bytes
        }
        try workspace.checkSpace(mediaBytes)
        try await populate(workspace.staging, from: export, history: history)
        let id = UUID()
        try ArchiveLocationRecord.mark(workspace.staging, id: id)
        try Task.checkCancellation()
        try workspace.publish()

        let target = try PrintStore(root: workspace.destination, configuration: source.configuration,
                                    locationID: id, folderAccess: access)
        let installed = try target.archiveExportSource()
        guard export.manifest.snapshot.matchesMetadata(of: installed.manifest.snapshot),
              export.manifest.photos.sorted(by: { $0.attemptID < $1.attemptID })
                == installed.manifest.photos.sorted(by: { $0.attemptID < $1.attemptID }),
              try target.blogHistory() == history else { throw ArchiveLocationError.copyMismatch }
        try await background { try installed.auditMedia() }
        try Task.checkCancellation()
        try activate(target, workspace.destination, id)
        workspace.keepCopy = true
        activated = true
    }

    private static func populate(_ root: URL, from source: ArchiveExportSource, history: Data?) async throws {
        let store = try PrintStore(root: root, configuration: source.configuration)
        let originals = store.originals
        try store.installRelocationMetadata(source.manifest.snapshot)
        if let history { try store.saveBlogHistory(history) }
        for group in source.manifest.photos {
            let photos = try await background {
                try group.photos.map { item in
                    try Task.checkCancellation()
                    return try source.photo(item, attemptID: group.attemptID)
                }
            }
            try Task.checkCancellation()
            try store.installRelocationPhotos(photos, attemptID: group.attemptID)
        }
        try await background {
            for attachment in source.attachments {
                try Task.checkCancellation()
                try originals.copy(attachment, from: source.originals)
            }
        }
    }

    private static func background<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        let worker = Task.detached(priority: .userInitiated, operation: operation)
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: { worker.cancel() }
    }
}

private final class RelocationWorkspace {
    let staging: URL
    let destination: URL
    private let parentFD: Int32
    private let identity: stat
    private var promoted = false
    var keepCopy = false

    init(parent selected: URL, folderName: String, source: URL) throws {
        guard selected.isFileURL, LocalFiles.isFileName(folderName) else { throw ArchiveLocationError.unavailable }
        let parent = selected.standardizedFileURL.resolvingSymlinksInPath()
        let origin = source.standardizedFileURL.resolvingSymlinksInPath()
        guard !parent.pathComponents.starts(with: origin.pathComponents) else { throw ArchiveLocationError.insideArchive }
        try ArchiveLocationRecord.checkVolume(parent)
        destination = parent.appendingPathComponent(folderName, isDirectory: true)
        let fd = open(parent.path, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw ArchiveLocationError.unavailable }
        do {
            var info = stat()
            guard fstatat(fd, folderName, &info, AT_SYMLINK_NOFOLLOW) != 0 else { throw ArchiveLocationError.occupied }
            guard errno == ENOENT else { throw ArchiveLocationError.unavailable }
            let name = ".filament-transfer-\(UUID().uuidString)"
            guard mkdirat(fd, name, 0o700) == 0 else { throw Self.ioError() }
            guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0, info.st_uid == geteuid(),
                  info.st_mode & S_IFMT == S_IFDIR, info.st_mode & 0o077 == 0 else {
                _ = unlinkat(fd, name, AT_REMOVEDIR)
                throw ArchiveLocationError.unsupportedVolume
            }
            staging = parent.appendingPathComponent(name, isDirectory: true)
            parentFD = fd
            identity = info
        } catch {
            close(fd)
            throw error
        }
    }

    deinit { close(parentFD) }

    func checkSpace(_ bytes: Int) throws {
        var space = statfs()
        guard fstatfs(parentFD, &space) == 0 else { throw ArchiveLocationError.unavailable }
        let (available, overflow) = UInt64(space.f_bavail).multipliedReportingOverflow(by: UInt64(space.f_bsize))
        guard overflow || available >= UInt64(bytes) else { throw ArchiveLocationError.diskSpace }
    }

    func publish() throws {
        guard matches(staging) else { throw ArchiveLocationError.unavailable }
        if renameatx_np(parentFD, staging.lastPathComponent, parentFD, destination.lastPathComponent, UInt32(RENAME_EXCL)) != 0 {
            if errno == EEXIST { throw ArchiveLocationError.occupied }
            if errno == ENOTSUP || errno == EINVAL { throw ArchiveLocationError.unsupportedVolume }
            throw Self.ioError()
        }
        promoted = true
        guard matches(destination) else { throw ArchiveLocationError.unavailable }
    }

    func discardUnlessPublished() {
        guard !keepCopy else { return }
        let path = promoted ? destination : staging
        if matches(path) { try? FileManager.default.removeItem(at: path) }
    }

    private func matches(_ entry: URL) -> Bool {
        var info = stat()
        return lstat(entry.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
            && info.st_dev == identity.st_dev && info.st_ino == identity.st_ino
    }

    private static func ioError() -> ArchiveLocationError {
        [ENOSPC, EDQUOT].contains(errno) ? .diskSpace : .unavailable
    }
}
