import Foundation
import FilamentLabCore

struct GCodeReader {
    private var observations: [MetadataObservation] = []
    private var seen = Set<ObservationKey>()
    private var settings = ""
    private var firstSettingLine = 0
    private var warnings: [ImportWarning] = []
    private var validCommands = false
    private var recognizedCura = false
    private var recognizedMarlin = false
    private var hasLayer = false
    private var hasEnd = false
    private var motionUnit = "mm/min"

    static func recognizes(_ lines: ArraySlice<Substring>) -> Bool {
        lines.contains { line in
            line.hasPrefix(";FLAVOR:") || line.hasPrefix(";Generated with Cura") ||
                opcode(line)?.first.map { "GMT".contains($0) } == true
        }
    }

    static func scan(_ input: ImportInput, limits: ImportLimits) throws -> ImportReport {
        var reader = Self()
        do {
            try input.lines(limits: limits) { line, number in
                try reader.accept(line, number: number, maxSettings: limits.metadataBytes)
            }
        } catch ImportReadError.limit { reader.warnings.append(.limitExceeded) }
        catch ImportReadError.malformed { reader.warnings.append(.malformed) }
        return reader.finish()
    }

    private mutating func accept(_ line: String, number: Int, maxSettings: Int) throws {
        let cleaned = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.hasPrefix(";SETTING_3 ") {
            let content = line.last == "\r" ? line.dropLast() : Substring(line)
            let fragment = content.dropFirst(";SETTING_3 ".count)
            if firstSettingLine == 0 { firstSettingLine = number }
            guard settings.utf8.count + fragment.utf8.count <= maxSettings else { throw ImportReadError.limit }
            settings.append(contentsOf: fragment)
            return
        }
        if cleaned.hasPrefix(";") {
            comment(cleaned, number: number)
            return
        }
        let code = cleaned.split(separator: ";", maxSplits: 1).first ?? ""
        guard let command = Self.opcode(code) else { return }
        validCommands = true
        switch command {
        case "G20": motionUnit = "in/min"
        case "G21": motionUnit = "mm/min"
        case "M104", "M109", "M140", "M190", "G0", "G1":
            commandMetadata(command, code: code, number: number)
        default: break
        }
    }

    private mutating func comment(_ line: String, number: Int) {
        let source = "L\(number)"
        if line.hasPrefix(";Generated with Cura") {
            recognizedCura = true
            append(.slicer, String(line.dropFirst(";Generated with ".count)), source: source)
        }
        guard let separator = line.firstIndex(of: ":") else {
            if line.caseInsensitiveCompare(";End of Gcode") == .orderedSame { hasEnd = true }
            return
        }
        let name = line[line.index(after: line.startIndex)..<separator]
        let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
        switch name {
        case "FLAVOR":
            recognizedMarlin = value.lowercased().contains("marlin")
        case "TARGET_MACHINE.NAME":
            if value.lowercased() != "unknown" { append(.printer, value, kind: .declared, source: source) }
        case "LAYER": hasLayer = true
        case "TIME":
            if let value = Self.finite(value) { append(.duration, value, unit: "s", kind: .estimate, source: source) }
        case "Filament used":
            let tokens = value.split(separator: ",")
            for (index, token) in tokens.prefix(12).enumerated() {
                let v = token.trimmingCharacters(in: .whitespaces)
                let unit = v.hasSuffix("mm") ? "mm" : "m"
                guard v.hasSuffix(unit), let count = Self.finite(String(v.dropLast(unit.count))) else { continue }
                append(.filamentLength, count, unit: unit, kind: .estimate,
                       scope: tokens.count > 1 ? "T\(index)" : "", source: "\(source) [\(index)]")
            }
        case "Layer height":
            if let value = Self.finite(value) { append(.nominalLayer, value, unit: "mm", kind: .profile, source: source) }
        case "LAYER_COUNT":
            if let value = Int(value), value > 0 { append(.layers, String(value), source: source) }
        case "MINX", "MINY", "MINZ", "MAXX", "MAXY", "MAXZ":
            if let number = Double(value), number.isFinite {
                append(.bounds, value, unit: "mm", scope: String(name), source: source)
            }
        default: break
        }
    }

    private mutating func commandMetadata(_ opcode: String, code: Substring, number: Int) {
        let isMove = opcode == "G0" || opcode == "G1"
        let args = Self.arguments(code.dropFirst(opcode.count))
        guard let raw = args[isMove ? "F" : "S"] ?? (opcode == "M109" || opcode == "M190" ? args["R"] : nil),
              let value = Self.finite(raw) else { return }
        let start = hasLayer ? "print" : "start"
        if isMove {
            let scope = "\(start) \(opcode)"
            let key = ObservationKey(field: .feedRate, scope: scope, kind: .setpoint, value: "")
            guard seen.insert(key).inserted else { return }
            append(.feedRate, value, unit: motionUnit, kind: .setpoint, scope: scope, source: "L\(number) \(opcode)")
        } else {
            let field: MetadataField = opcode == "M104" || opcode == "M109" ? .nozzle : .bed
            let tool = args["T"].flatMap(Int.init).map { " T\($0)" } ?? ""
            let phase = Double(value) == 0 ? "off" : start
            append(field, value, unit: "°C", kind: .setpoint, scope: phase + tool, source: "L\(number) \(opcode)")
        }
    }

    private mutating func finish() -> ImportReport {
        guard validCommands || recognizedCura || recognizedMarlin else {
            return ImportReport(.unknown, reader: "gcode/1", warnings: warnings + [.unknownFormat])
        }
        if !recognizedCura && !recognizedMarlin {
            warnings.append(.unsupportedVariant)
            observations.removeAll { $0.kind != .setpoint }
        } else if !hasEnd && !warnings.contains(.malformed) {
            warnings.append(.truncated)
        }
        if !settings.isEmpty {
            do {
                let json = try BoundedJSON.object(Data(settings.utf8))
                if let profile = json["global_quality"] as? String { readSettings(profile, scope: "") }
                if let extruders = json["extruder_quality"] as? [String] {
                    for (index, profile) in extruders.prefix(12).enumerated() {
                        readSettings(profile, scope: "T\(index)")
                    }
                }
            } catch { warnings.append(.malformed) }
        }
        if !observations.contains(where: { $0.kind == .estimate }) { warnings.append(.missingPrintData) }
        let reader = recognizedCura ? "cura-marlin/1" : "gcode/1"
        return ImportReport(.gcode, reader: reader, observations: observations, warnings: uniqueWarnings)
    }

    private var uniqueWarnings: [ImportWarning] {
        var seen = Set<ImportWarning>()
        return warnings.filter { seen.insert($0).inserted }
    }

    private mutating func readSettings(_ serialized: String, scope: String) {
        let normalized = serialized.replacingOccurrences(of: "\\n", with: "\n")
        var inValues = false
        for line in normalized.split(whereSeparator: \.isNewline).prefix(2_000) {
            let cleaned = line.trimmingCharacters(in: .whitespaces)
            if cleaned.hasPrefix("[") { inValues = cleaned == "[values]"; continue }
            guard inValues else { continue }
            let pair = cleaned.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { continue }
            let key = pair[0].trimmingCharacters(in: .whitespaces)
            let value = pair[1].trimmingCharacters(in: .whitespaces)
            let source = "L\(firstSettingLine) SETTING_3 \(key)"
            switch key {
            case "infill_sparse_density":
                if let count = Self.finite(value), (Double(count) ?? 101) <= 100 {
                    append(.infill, count, unit: "%", kind: .profile, scope: scope, source: source)
                }
            case "infill_pattern": append(.pattern, value, kind: .profile, scope: scope, source: source)
            case "support_enable":
                if let flag = Self.boolean(value) { append(.support, flag, kind: .profile, scope: scope, source: source) }
            case "support_type": append(.supportType, value, kind: .profile, scope: scope, source: source)
            case "material_type": append(.filamentType, value, kind: .profile, scope: scope, source: source)
            case "material_color", "material_colour":
                append(.filamentColor, value, kind: .profile, scope: scope, source: source)
            default: break
            }
        }
    }

    private mutating func append(_ field: MetadataField, _ value: String, unit: String? = nil,
                                 kind: ObservationKind = .declared, scope: String = "", source: String) {
        guard !value.isEmpty, value.utf8.count <= 512,
              !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return }
        let key = ObservationKey(field: field, scope: scope, kind: kind, value: value)
        guard observations.count < 128, seen.insert(key).inserted else { return }
        observations.append(MetadataObservation(field, value, unit: unit, kind: kind, scope: scope, source: source))
    }

    static func finite(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespaces)
        guard let number = Double(value), number.isFinite, number >= 0 else { return nil }
        return value
    }

    static func boolean(_ value: String) -> String? {
        switch value.lowercased() {
        case "1", "true": "true"
        case "0", "false": "false"
        default: nil
        }
    }

    private static func opcode(_ line: Substring) -> String? {
        let trimmed = line.drop(while: \.isWhitespace)
        guard let first = trimmed.first, "GMT".contains(first) else { return nil }
        let digits = trimmed.dropFirst().prefix(while: \.isNumber)
        guard !digits.isEmpty, digits.count <= 4 else { return nil }
        return String(first) + digits
    }

    private static func arguments(_ tail: Substring) -> [Character: String] {
        var result: [Character: String] = [:]
        var key: Character?
        var value = ""
        for char in tail {
            if char.isUppercase {
                if let key, !value.isEmpty { result[key] = value }
                key = char
                value = ""
            } else if !char.isWhitespace, value.count < 40 {
                value.append(char)
            } else if char.isWhitespace, let previous = key, !value.isEmpty {
                result[previous] = value
                key = nil
                value = ""
            }
        }
        if let key, !value.isEmpty { result[key] = value }
        return result
    }

    private struct ObservationKey: Hashable {
        let field: MetadataField
        let scope: String
        let kind: ObservationKind
        let value: String
    }
}
