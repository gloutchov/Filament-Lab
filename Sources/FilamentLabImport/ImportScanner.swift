import Foundation
import ImageIO
import FilamentLabCore

enum ImportScanner {
    static func scan(_ input: ImportInput, extension hint: String, limits: ImportLimits) throws -> ImportReport {
        let head = try input.read(at: 0, count: min(input.size, 65_536))
        let ext = hint.lowercased()
        if head.starts(with: [0x67, 0x6C, 0x54, 0x46]) { return try glb(input, limits: limits) }
        if head.starts(with: [0xFF, 0xD8, 0xFF]) {
            if input.size > limits.metadataBytes * 8 { return ImportReport(.jpeg, reader: "imageio/1", warnings: [.limitExceeded]) }
            return try jpeg(input)
        }
        if head.count >= 4, [0x04034b50, 0x06054b50, 0x08074b50].contains(head.u32(0)) {
            return try ThreeMFReader.scan(input, limits: limits, extensionHint: ext == "3mf")
        }

        if head.count >= 84, head.u32(80) > 0, 84 + 50 * head.u32(80) == input.size {
            let observation = MetadataObservation(.triangles, String(head.u32(80)), source: "STL @ 80")
            return ImportReport(.stl, reader: "binary-stl/1", observations: [observation])
        }
        if ext == "stl", head.count >= 84, head.prefix(84).contains(0) {
            let expected = 84 + 50 * head.u32(80)
            return ImportReport(.stl, reader: "binary-stl/1", warnings: [expected > input.size ? .truncated : .malformed])
        }
        if let text = String(data: head, encoding: .utf8)
            ?? String(data: head.dropLast(min(4, head.count)), encoding: .utf8) {
            let lines = text.split(whereSeparator: \.isNewline).prefix(250)
            if GCodeReader.recognizes(lines) || ext == "gcode" || ext == "gco" {
                return try GCodeReader.scan(input, limits: limits)
            }
            if ext == "stl", lines.first?.split(whereSeparator: \.isWhitespace).first?.lowercased() == "solid" {
                return ImportReport(.stl, reader: "ascii-stl/1")
            }
            let tokens = lines.compactMap { $0.split(whereSeparator: \.isWhitespace).first }
            if tokens.contains("v") || tokens.contains("f") || ext == "obj" {
                return try obj(input, limits: limits)
            }
        }
        if ext == "stl", !head.isEmpty {
            return ImportReport(.stl, reader: "binary-stl/1", warnings: [.truncated])
        }
        return ImportReport(.unknown, reader: "detector/1",
                            warnings: head.isEmpty ? [.empty, .unknownFormat] : [.unknownFormat])
    }

    private static func glb(_ input: ImportInput, limits: ImportLimits) throws -> ImportReport {
        let format = OriginalFormat.glb
        let reader = "glb/1"
        guard input.size >= 20 else { return ImportReport(format, reader: reader, warnings: [.truncated]) }
        let header = try input.read(at: 0, count: 20)
        let version = MetadataObservation(.version, String(header.u32(4)), source: "GLB header")
        guard header.u32(4) == 2 else {
            return ImportReport(format, reader: reader, observations: [version], warnings: [.unsupportedVariant])
        }
        let jsonBytes = header.u32(12)
        guard header.u32(8) == input.size, jsonBytes <= input.size - 20 else {
            return ImportReport(format, reader: reader, observations: [version], warnings: [.truncated])
        }
        guard jsonBytes <= limits.metadataBytes else {
            return ImportReport(format, reader: reader, observations: [version], warnings: [.limitExceeded])
        }
        guard header.u32(16) == 0x4e4f534a, jsonBytes % 4 == 0,
              let json = try? BoundedJSON.object(input.read(at: 20, count: jsonBytes)),
              let asset = json["asset"] as? [String: Any], (asset["version"] as? String) == "2.0"
        else { return ImportReport(format, reader: reader, observations: [version], warnings: [.malformed]) }
        var offset = 20 + jsonBytes
        var unusual = false
        var chunkCount = 0
        while offset < input.size {
            let chunk = try input.read(at: offset, count: min(8, input.size - offset))
            guard chunk.count == 8, chunk.u32(0) % 4 == 0, chunk.u32(0) <= input.size - offset - 8,
                  chunkCount < 32 else {
                return ImportReport(format, reader: reader, observations: [version], warnings: [.malformed])
            }
            unusual = unusual || chunk.u32(4) != 0x004e4942 || chunkCount > 0
            offset += 8 + chunk.u32(0)
            chunkCount += 1
        }
        let external = ["buffers", "images"].contains { key in
            (json[key] as? [[String: Any]])?.contains { $0["uri"] != nil } == true
        }
        var warnings: [ImportWarning] = []
        if unusual { warnings.append(.unsupportedVariant) }
        if external { warnings.append(.externalReference) }
        let observations = [version,
            MetadataObservation(.meshCount, String((json["meshes"] as? [Any])?.count ?? 0),
                                kind: .counted, source: "JSON meshes"),
            MetadataObservation(.scenes, String((json["scenes"] as? [Any])?.count ?? 0),
                                kind: .counted, source: "JSON scenes"),
            MetadataObservation(.unit, "m", source: "glTF 2.0")
        ]
        return ImportReport(format, reader: reader, observations: observations, warnings: warnings)
    }

    private static func obj(_ input: ImportInput, limits: ImportLimits) throws -> ImportReport {
        let keys: [(String, MetadataField)] = [("v", .vertices), ("vn", .normals), ("vt", .textureCoordinates),
                                                ("f", .faces), ("mtllib", .materialLibraries)]
        var counts: [String: Int] = [:]
        var warnings: [ImportWarning] = []
        do {
            try input.lines(limits: limits) { line, _ in
                if let keyword = line.split(maxSplits: 1, whereSeparator: \.isWhitespace).first,
                   keys.contains(where: { $0.0 == keyword }) {
                    counts[String(keyword), default: 0] += 1
                }
            }
        } catch ImportReadError.limit { warnings.append(.limitExceeded) }
        catch ImportReadError.malformed { warnings.append(.malformed) }
        guard counts["v"] != nil || counts["f"] != nil else {
            return ImportReport(.unknown, reader: "obj/1", warnings: warnings + [.unknownFormat])
        }
        if counts["mtllib"] != nil { warnings.append(.externalReference) }
        return ImportReport(.obj, reader: "obj/1", observations: keys.map { keyword, field in
            MetadataObservation(field, String(counts[keyword, default: 0]), kind: .counted, source: "OBJ " + keyword)
        }, warnings: warnings)
    }

    private static func jpeg(_ input: ImportInput) throws -> ImportReport {
        let image = try input.read(at: 0, count: input.size)
        guard let source = CGImageSourceCreateWithData(image as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let values = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return ImportReport(.jpeg, reader: "imageio/1", warnings: [.malformed]) }
        let fields: [(CFString, MetadataField, String?)] = [
            (kCGImagePropertyPixelWidth, .width, "px"), (kCGImagePropertyPixelHeight, .height, "px"),
            (kCGImagePropertyOrientation, .orientation, nil)
        ]
        return ImportReport(.jpeg, reader: "imageio/1", observations: fields.compactMap { key, field, unit in
            (values[key] as? Int).map { MetadataObservation(field, String($0), unit: unit, source: "Image I/O") }
        }, warnings: CGImageSourceGetStatus(source) == .statusComplete ? [] : [.truncated])
    }
}

enum BoundedJSON {
    static func object(_ data: Data) throws -> [String: Any] {
        try checkDepth(data)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw ImportReadError.malformed }
        return json
    }

    static func checkDepth(_ data: Data) throws {
        var depth = 0
        var quoted = false
        var escaped = false
        for byte in data {
            if quoted {
                if escaped { escaped = false }
                else if byte == 92 { escaped = true }
                else if byte == 34 { quoted = false }
            } else {
                switch byte {
                case 34: quoted = true
                case 123, 91:
                    depth += 1
                    guard depth <= 32 else { throw ImportReadError.limit }
                case 125, 93: depth -= 1
                default: break
                }
            }
        }
        guard !quoted, depth == 0 else { throw ImportReadError.malformed }
    }
}
