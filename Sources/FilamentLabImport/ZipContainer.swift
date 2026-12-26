import Foundation
import zlib
import FilamentLabCore

struct ZipContainer {
    struct Entry {
        let path: String
        let method: Int
        let flags: Int
        let checksum: Int
        let compressed: Int
        let expanded: Int
        let dataOffset: Int
    }

    private let input: ImportInput
    private let byPath: [String: Entry]
    var names: [String] { byPath.keys.sorted() }

    init(_ input: ImportInput, limits: ImportLimits) throws {
        self.input = input
        let end = try Self.endRecord(input)
        let totalEntries = end.header.u16(10)
        let bytes = end.header.u32(12)
        let start = end.header.u32(16)
        guard end.header.u16(4) == 0, end.header.u16(6) == 0,
              end.header.u16(8) == totalEntries,
              start <= end.offset, bytes == end.offset - start else { throw ImportReadError.unsafeArchive }
        guard totalEntries <= limits.zipEntries, bytes <= limits.metadataBytes else { throw ImportReadError.limit }
        let directory = try input.read(at: start, count: bytes)
        var entries: [String: Entry] = [:]
        var normalized = Set<String>()
        var ranges: [Range<Int>] = []
        var cursor = 0
        var total = 0
        for _ in 0..<totalEntries {
            try input.budget.check()
            let record = try Self.index(directory, at: cursor)
            cursor = record.next
            let comparison = record.path.precomposedStringWithCanonicalMapping.lowercased()
            guard normalized.insert(comparison).inserted else { throw ImportReadError.unsafeArchive }
            guard record.expanded <= limits.zipEntryBytes,
                  record.expanded <= limits.zipTotalBytes - total,
                  record.expanded <= max(record.compressed, 1) * limits.zipRatio else { throw ImportReadError.limit }
            total += record.expanded
            let entry = try Self.validateLocal(record, input: input, centralOffset: start)
            ranges.append(record.offset..<(entry.dataOffset + entry.compressed))
            entries[entry.path] = entry
        }
        guard cursor == directory.count else { throw ImportReadError.malformed }
        let sorted = ranges.sorted { $0.lowerBound < $1.lowerBound }
        for (lhs, rhs) in zip(sorted, sorted.dropFirst()) where lhs.upperBound > rhs.lowerBound {
            throw ImportReadError.unsafeArchive
        }
        self.byPath = entries
    }

    func capture(_ path: String, limit: Int) throws -> Data? {
        guard let entry = byPath[path] else { return nil }
        guard entry.expanded <= limit else { throw ImportReadError.limit }
        var result = Data()
        result.reserveCapacity(entry.expanded)
        try contents(entry) { result.append($0) }
        return result
    }

    func verifyRemaining(excluding alreadyChecked: Set<String>) throws {
        for entry in byPath.values where !alreadyChecked.contains(entry.path) {
            try contents(entry) { _ in }
        }
    }

    static func canonical(_ path: String, directory: Bool = false) -> String? {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"), !path.contains(":"),
              !path.contains("%"), path.utf8.count <= 512,
              !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        let candidate = directory && path.hasSuffix("/") ? String(path.dropLast()) : path
        let components = candidate.split(separator: "/", omittingEmptySubsequences: false)
        guard components.allSatisfy({ !$0.isEmpty && $0 != ".." && $0 != "." }) else { return nil }
        return candidate
    }

    private static func endRecord(_ input: ImportInput) throws -> (header: Data, offset: Int) {
        let length = min(input.size, 65_557)
        guard length >= 22 else { throw ImportReadError.malformed }
        let start = input.size - length
        let tail = try input.read(at: start, count: length)
        for offset in stride(from: length - 22, through: 0, by: -1) where tail.u32(offset) == 0x06054b50 {
            if offset + 22 + tail.u16(offset + 20) == length {
                return (tail.subdata(in: offset..<(offset + 22)), start + offset)
            }
        }
        throw ImportReadError.malformed
    }

    private struct CentralRecord {
        let name: Data
        let path: String
        let method: Int
        let flags: Int
        let checksum: Int
        let compressed: Int
        let expanded: Int
        let offset: Int
        let next: Int
    }

    private static func index(_ bytes: Data, at cursor: Int) throws -> CentralRecord {
        guard bytes.count - cursor >= 46, bytes.u32(cursor) == 0x02014b50 else { throw ImportReadError.malformed }
        let flags = bytes.u16(cursor + 8)
        let method = bytes.u16(cursor + 10)
        let compressed = bytes.u32(cursor + 20)
        let expanded = bytes.u32(cursor + 24)
        let mode = (bytes.u32(cursor + 38) >> 16) & 0xF000
        guard flags & ~0x080E == 0, method == 0 || method == 8,
              mode == 0 || mode == 0x4000 || mode == 0x8000,
              bytes.u16(cursor + 34) == 0 else { throw ImportReadError.unsafeArchive }
        let nameStart = cursor + 46
        let nameEnd = nameStart + bytes.u16(cursor + 28)
        let next = nameEnd + bytes.u16(cursor + 30) + bytes.u16(cursor + 32)
        guard next <= bytes.count else { throw ImportReadError.malformed }
        let name = bytes.subdata(in: nameStart..<nameEnd)
        guard let text = String(data: name, encoding: .utf8), let path = canonical(text, directory: true),
              (mode != 0x4000 && !text.hasSuffix("/")) || expanded == 0
        else { throw ImportReadError.unsafeArchive }
        return CentralRecord(name: name, path: path, method: method, flags: flags,
                             checksum: bytes.u32(cursor + 16), compressed: compressed, expanded: expanded,
                             offset: bytes.u32(cursor + 42), next: next)
    }

    private static func validateLocal(_ record: CentralRecord, input: ImportInput, centralOffset: Int) throws -> Entry {
        guard record.offset <= centralOffset - 30 else { throw ImportReadError.malformed }
        let header = try input.read(at: record.offset, count: 30)
        let nameLength = header.u16(26)
        let dataOffset = record.offset + 30 + nameLength + header.u16(28)
        guard header.u32(0) == 0x04034b50, header.u16(6) == record.flags, header.u16(8) == record.method,
              dataOffset <= centralOffset, record.compressed <= centralOffset - dataOffset,
              record.name == (try input.read(at: record.offset + 30, count: nameLength))
        else { throw ImportReadError.unsafeArchive }
        if record.flags & 8 == 0 {
            guard header.u32(14) == record.checksum, header.u32(18) == record.compressed,
                  header.u32(22) == record.expanded else { throw ImportReadError.malformed }
        }
        return Entry(path: record.path, method: record.method, flags: record.flags, checksum: record.checksum,
                     compressed: record.compressed, expanded: record.expanded, dataOffset: dataOffset)
    }

    private func contents(_ entry: Entry, consume: (Data) -> Void) throws {
        var checksum = crc32(0, nil, 0)
        var produced = 0
        func accept(_ chunk: Data) throws {
            guard chunk.count <= entry.expanded - produced else { throw ImportReadError.limit }
            produced += chunk.count
            checksum = chunk.withUnsafeBytes { crc32(checksum, $0.bindMemory(to: UInt8.self).baseAddress, uInt(chunk.count)) }
            consume(chunk)
        }
        if entry.method == 0 {
            guard entry.compressed == entry.expanded else { throw ImportReadError.malformed }
            for start in stride(from: 0, to: entry.compressed, by: 65_536) {
                try accept(input.read(at: entry.dataOffset + start, count: min(65_536, entry.compressed - start)))
            }
        } else {
            try inflateEntry(entry, accept)
        }
        guard produced == entry.expanded, Int(checksum) == entry.checksum else { throw ImportReadError.malformed }
    }

    private func inflateEntry(_ entry: Entry, _ accept: (Data) throws -> Void) throws {
        var stream = z_stream()
        guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK
        else { throw ImportReadError.malformed }
        defer { inflateEnd(&stream) }
        var out = [UInt8](repeating: 0, count: 65_536)
        var ended = false
        for start in stride(from: 0, to: entry.compressed, by: 65_536) {
            guard !ended else { throw ImportReadError.malformed }
            let size = min(65_536, entry.compressed - start)
            var compressed = try input.read(at: entry.dataOffset + start, count: size)
            try compressed.withUnsafeMutableBytes { pointer in
                stream.next_in = pointer.bindMemory(to: UInt8.self).baseAddress
                stream.avail_in = uInt(size)
                repeat {
                    try input.budget.check()
                    let previous = stream.avail_in
                    let status = out.withUnsafeMutableBufferPointer { output in
                        stream.next_out = output.baseAddress
                        stream.avail_out = uInt(output.count)
                        return inflate(&stream, Z_NO_FLUSH)
                    }
                    let written = out.count - Int(stream.avail_out)
                    if written > 0 { try accept(Data(out.prefix(written))) }
                    if status == Z_STREAM_END {
                        guard stream.avail_in == 0 else { throw ImportReadError.malformed }
                        ended = true
                        break
                    }
                    if status == Z_BUF_ERROR && stream.avail_in == 0 && written == 0 { break }
                    guard status == Z_OK, written > 0 || stream.avail_in < previous else {
                        throw ImportReadError.malformed
                    }
                } while stream.avail_in > 0 || stream.avail_out == 0
            }
        }
        guard ended else { throw ImportReadError.malformed }
    }
}
