import Foundation
import SwiftUI
import UniformTypeIdentifiers
import FilamentLabStorage

struct BackupFile: FileDocument {
    static let type = UTType(exportedAs: "it.glaucosilvestri.filamentlab.backup", conformingTo: .data)
    static var readableContentTypes: [UTType] { [type] }

    let bytes: Data

    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        // Imports use the bounded file reader before parsing.
        throw CocoaError(.fileReadUnsupportedScheme)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}
