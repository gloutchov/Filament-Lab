import Foundation

public struct ImportLimits: Codable, Equatable, Sendable {
    public var fileBytes = 256 * 1024 * 1024
    public var batchBytes = 1024 * 1024 * 1024
    public var files = 24
    public var lineBytes = 64 * 1024
    public var lines = 10_000_000
    public var zipEntries = 1024
    public var zipEntryBytes = 128 * 1024 * 1024
    public var zipTotalBytes = 512 * 1024 * 1024
    public var zipRatio = 200
    public var metadataBytes = 4 * 1024 * 1024
    public var secondsPerFile = 45

    public init() {}

    var isValid: Bool {
        (1024...256 * 1024 * 1024).contains(fileBytes) &&
            (fileBytes...1024 * 1024 * 1024).contains(batchBytes) &&
            (1...48).contains(files) &&
            (1024...64 * 1024).contains(lineBytes) &&
            (100...10_000_000).contains(lines) &&
            (1...2048).contains(zipEntries) &&
            (1024...128 * 1024 * 1024).contains(zipEntryBytes) &&
            (zipEntryBytes...512 * 1024 * 1024).contains(zipTotalBytes) &&
            (1...200).contains(zipRatio) &&
            (1024...4 * 1024 * 1024).contains(metadataBytes) &&
            (1...120).contains(secondsPerFile)
    }
}
