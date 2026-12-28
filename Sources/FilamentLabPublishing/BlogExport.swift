import Darwin
import Foundation

extension BlogEdition {
    package static func exportDestination(in parent: URL, named input: String) throws -> URL {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard parent.isFileURL, !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0")
        else { throw BlogError.invalidExportName }
        return parent.appendingPathComponent(name, isDirectory: true)
    }

    package func export(to destination: URL, reserve: Int,
                        progress: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws {
        guard destination.isFileURL, !destination.lastPathComponent.isEmpty else { throw BlogError.workspace }
        let parent = destination.deletingLastPathComponent()
        var existing = stat()
        guard lstat(destination.path, &existing) != 0 else { throw BlogError.exportExists }
        guard errno == ENOENT else { throw BlogStaging.ioError() }
        try BlogStaging.checkSpace(parent, bytes: byteCount, reserve: reserve)
        let output = try BlogStaging(parent: parent, reserve: reserve)
        for (index, file) in files.enumerated() {
            try Task.checkCancellation()
            let writer = try output.writer(file.path)
            try read(file) { try writer.append($0) }
            guard try writer.finish() == file else { throw BlogError.stale }
            await progress(index + 1, files.count)
        }
        try Task.checkCancellation()
        // The destination may have appeared since selection. Never overwrite a previous edition.
        guard renameatx_np(AT_FDCWD, output.directory.path, AT_FDCWD, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            if errno == EEXIST { throw BlogError.exportExists }
            throw BlogStaging.ioError()
        }
    }
}
