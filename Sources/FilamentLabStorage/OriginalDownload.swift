import Foundation
import FilamentLabCore

package enum OriginalSelection: Sendable {
    case attachment(UUID)
    case photo(UUID)
}

enum OriginalDownload: Sendable {
    case attachment(PrintAttachment, OriginalArchive)
    case photo(PrintPhoto, savedName: String?)

    func save(in directory: URL, archiveRoot: URL, configuration: Configuration) throws -> String {
        try Task.checkCancellation()
        let scoped = directory.startAccessingSecurityScopedResource()
        defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
        let folder = directory.standardizedFileURL.resolvingSymlinksInPath()
        let archive = archiveRoot.standardizedFileURL.resolvingSymlinksInPath()
        guard folder.isFileURL, !folder.pathComponents.starts(with: archive.pathComponents) else {
            throw ArchiveError.unavailable
        }

        let name: String
        switch self {
        case .attachment(let attachment, _):
            try attachment.validate(maxBytes: configuration.imports.fileBytes)
            name = attachment.name
        case .photo(let photo, let savedName):
            name = try photo.downloadName(savedName: savedName, configuration: configuration)
        }
        let fileName = name as NSString
        let stem = fileName.deletingPathExtension
        let suffix = fileName.pathExtension
        return try ExclusiveFileExport.write(in: folder, temporaryPrefix: ".filament-download-", name: { index in
            guard index < 1000 else { return nil }
            if index == 0 { return name }
            let numbered = "\(stem) (\(index + 1))"
            return suffix.isEmpty ? numbered : "\(numbered).\(suffix)"
        }) { output in
            switch self {
            case .attachment(let attachment, let originals):
                try originals.write(attachment, to: output)
            case .photo(let photo, _):
                try output.write(contentsOf: photo.bytes)
            }
        }
    }
}
