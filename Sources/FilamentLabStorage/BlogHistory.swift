import Foundation
import FilamentLabCore

extension PrintStore {
    private var blogHistoryURL: URL { root.appendingPathComponent("blog-publications.json") }

    public func blogHistory() throws -> Data? {
        do {
            _ = try blogHistoryURL.resourceValues(forKeys: [.isRegularFileKey])
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
        return try LocalFiles.read(blogHistoryURL, maxBytes: 524_288)
    }

    public func saveBlogHistory(_ data: Data) throws {
        try checkWritable()
        guard data.count <= 524_288 else { throw ArchiveError.tooLarge }
        try data.write(to: blogHistoryURL, options: .atomic)
    }
}
