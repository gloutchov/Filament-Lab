import Darwin
import Foundation
import CryptoKit
import FilamentLabCore

public final class PreparedOriginal: Sendable {
    public let attachment: PrintAttachment
    private let stagedURL: URL

    private init(attachment: PrintAttachment, stagedURL: URL) {
        self.attachment = attachment
        self.stagedURL = stagedURL
    }

    deinit { try? FileManager.default.removeItem(at: stagedURL) }

    public static func prepare(_ url: URL, staging: URL, limits: ImportLimits,
                               remainingBytes: Int) throws -> PreparedOriginal {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        let name = url.lastPathComponent
        guard name.caseInsensitiveCompare(".DS_Store") != .orderedSame,
              !name.isEmpty, name.utf8.count <= 512,
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw ArchiveError.invalidAttachment }

        let budget = ReadBudget(seconds: limits.secondsPerFile)
        let temporary = staging.appendingPathComponent(UUID().uuidString)
        do {
            let input = try ImportInput(url, limit: min(limits.fileBytes, remainingBytes), budget: budget)
            let digest = try input.copy(to: temporary)
            let staged = try ImportInput(temporary, limit: input.size, budget: budget)
            let report = try ImportScanner.scan(staged, extension: url.pathExtension, limits: limits)
            try Task.checkCancellation()
            let printFile = report.format == .gcode || report.format == .threeMF
            return Self(attachment: PrintAttachment(name: name, digest: digest,
                                                     byteCount: input.size, report: report,
                                                     fileModifiedAt: printFile ? input.modifiedAt : nil),
                        stagedURL: temporary)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    public func materialize(to output: URL, matching attachment: PrintAttachment, timeLimit: Int) throws {
        guard self.attachment.digest == attachment.digest,
              self.attachment.byteCount == attachment.byteCount,
              self.attachment.name == attachment.name else { throw ArchiveError.invalidAttachment }
        let input = try ImportInput(stagedURL, limit: attachment.byteCount, budget: ReadBudget(seconds: timeLimit))
        guard input.size == attachment.byteCount else { throw ArchiveError.invalidAttachment }
        let digest = try input.copy(to: output)
        guard digest == attachment.digest else { throw ArchiveError.invalidAttachment }
    }
}

public struct AttachmentDraft: Identifiable, Sendable {
    public var attachment: PrintAttachment
    public let prepared: PreparedOriginal?
    public var id: UUID { attachment.id }

    public init(existing: PrintAttachment) {
        attachment = existing
        prepared = nil
    }

    public init(_ prepared: PreparedOriginal) {
        attachment = prepared.attachment
        self.prepared = prepared
    }
}

struct ReadBudget {
    let deadline: ContinuousClock.Instant

    init(seconds: Int) {
        deadline = .now.advanced(by: .seconds(seconds))
    }

    func check() throws {
        try Task.checkCancellation()
        if .now >= deadline { throw ArchiveError.tooLarge }
    }
}

enum ImportReadError: Error {
    case malformed, limit, unsafeArchive
}

final class ImportInput {
    let handle: FileHandle
    let size: Int
    let modifiedAt: Date
    let budget: ReadBudget

    init(_ url: URL, limit: Int, budget: ReadBudget) throws {
        guard url.isFileURL, limit >= 0 else { throw ArchiveError.tooLarge }
        let fd = url.withUnsafeFileSystemRepresentation { path in
            path.map { open($0, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK) } ?? -1
        }
        guard fd >= 0 else { throw ArchiveError.unavailable }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_size >= 0,
              info.st_mode & S_IFMT == S_IFREG else { throw ArchiveError.unavailable }
        guard info.st_size <= limit else { throw ArchiveError.tooLarge }
        self.size = Int(info.st_size)
        let timestamp = info.st_mtimespec
        self.modifiedAt = Date(timeIntervalSince1970: Double(timestamp.tv_sec) + Double(timestamp.tv_nsec) / 1e9)
        self.handle = handle
        self.budget = budget
    }

    func read(at offset: Int, count: Int) throws -> Data {
        guard offset >= 0, count >= 0, offset <= size, count <= size - offset else {
            throw ImportReadError.malformed
        }
        try budget.check()
        try handle.seek(toOffset: UInt64(offset))
        guard count != 0 else { return Data() }
        guard let data = try handle.read(upToCount: count), data.count == count else {
            throw ImportReadError.malformed
        }
        return data
    }

    func copy(to output: URL) throws -> String {
        let fd = output.withUnsafeFileSystemRepresentation { path in
            path.map { open($0, O_WRONLY | O_CLOEXEC | O_NOFOLLOW | O_CREAT | O_EXCL, 0o600) } ?? -1
        }
        guard fd >= 0 else { throw ArchiveError.unavailable }
        let out = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? out.close() }
        var hash = SHA256()
        for offset in stride(from: 0, to: size, by: 256 * 1024) {
            try autoreleasepool {
                let data = try read(at: offset, count: min(size - offset, 256 * 1024))
                try out.write(contentsOf: data)
                hash.update(data: data)
            }
        }
        try handle.seek(toOffset: UInt64(size))
        guard try handle.read(upToCount: 1)?.isEmpty != false else { throw ArchiveError.unavailable }
        try out.synchronize()
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func lines(limits: ImportLimits, receive: (String, Int) throws -> Void) throws {
        var pending = Data()
        var line = 0
        func accept(_ bytes: Data) throws {
            line += 1
            guard line <= limits.lines, bytes.count <= limits.lineBytes else { throw ImportReadError.limit }
            guard let text = String(data: bytes, encoding: .utf8) else { throw ImportReadError.malformed }
            try receive(text, line)
        }

        for offset in stride(from: 0, to: size, by: 64 * 1024) {
            let data = try read(at: offset, count: min(size - offset, 64 * 1024))
            var start = data.startIndex
            for index in data.indices where data[index] == 10 {
                if pending.isEmpty {
                    try accept(Data(data[start..<index]))
                } else {
                    pending.append(contentsOf: data[start..<index])
                    try accept(pending)
                    pending.removeAll(keepingCapacity: true)
                }
                start = index + 1
            }
            pending.append(contentsOf: data[start...])
            guard pending.count <= limits.lineBytes else { throw ImportReadError.limit }
        }
        if !pending.isEmpty { try accept(pending) }
    }
}

extension Data {
    func u16(_ offset: Int) -> Int {
        let base = startIndex + offset
        return Int(self[base]) | Int(self[base + 1]) << 8
    }

    func u32(_ offset: Int) -> Int {
        u16(offset) | u16(offset + 2) << 16
    }
}
