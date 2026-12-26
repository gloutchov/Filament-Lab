import Foundation
import FilamentLabCore

enum CrealityMetadata {
    static func profile(_ bytes: Data, source: String) throws -> [MetadataObservation] {
        let data = try BoundedJSON.object(bytes)
        let bedControls: [String: String] = [
            "High Temp Plate": "hot_plate_temp", "Cool Plate": "cool_plate_temp",
            "Textured PEI Plate": "textured_plate_temp", "Engineering Plate": "eng_plate_temp"
        ]
        let activeBed = (data["curr_bed_type"] as? String).flatMap { bedControls[$0] }
        let keys: [(String, MetadataField, String?, Bool)] = [
            ("printer_model", .printer, nil, false), ("layer_height", .nominalLayer, "mm", true),
            ("sparse_infill_density", .infill, "%", true), ("sparse_infill_pattern", .pattern, nil, false),
            ("enable_support", .support, nil, false), ("support_type", .supportType, nil, false),
            ("filament_type", .filamentType, nil, false), ("filament_colour", .filamentColor, nil, false),
            ("nozzle_diameter", .diameter, "mm", true), ("nozzle_temperature", .nozzle, "°C", true),
            (activeBed ?? "bed_temperature", .bed, "°C", true),
            ("outer_wall_speed", .feedRate, "mm/s", true)
        ]
        var observations: [MetadataObservation] = []
        for (key, field, unit, numeric) in keys {
            guard let raw = data[key] else { continue }
            let values = raw as? [Any] ?? [raw]
            for (index, item) in values.prefix(12).enumerated() {
                let scope = raw is [Any] ? "slot \(index + 1)" : ""
                guard let string = item as? String ?? (item as? NSNumber)?.stringValue,
                      let value = normalized(string, field: field, numeric: numeric),
                      !value.isEmpty, value.utf8.count <= 512,
                      !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { continue }
                let location = scope.isEmpty ? key : "\(key)[\(index)]"
                let phase = key == "outer_wall_speed" ? "outer wall" : scope
                observations.append(MetadataObservation(field, value, unit: unit, kind: .profile,
                                                        scope: phase, source: "\(source) \(location)"))
            }
        }
        return observations
    }

    private static func normalized(_ raw: String, field: MetadataField, numeric: Bool) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if field == .support { return GCodeReader.boolean(value) }
        if field == .infill {
            let number = String(value.hasSuffix("%") ? value.dropLast() : Substring(value))
            guard let selected = GCodeReader.finite(number), (Double(selected) ?? 101) <= 100 else { return nil }
            return selected
        }
        return numeric ? GCodeReader.finite(value) : value
    }

    struct Sliced {
        private var depth: Int?
        private var plate = 0
        private var pending: [MetadataObservation] = []
        private(set) var observations: [MetadataObservation] = []

        mutating func start(_ name: String, attrs: [String: String], depth: Int) {
            if name == "plate", self.depth == nil {
                plate += 1
                self.depth = depth
                return
            }
            guard let parentDepth = self.depth, depth == parentDepth + 1, plate <= 32 else { return }
            if name == "metadata", let key = attrs["key"], let raw = attrs["value"] {
                if key == "prediction" { add(.duration, raw, unit: "s", label: key) }
                if key == "weight" { add(.filamentWeight, raw, unit: "g", label: key) }
            }
            if name == "filament", let slot = attrs["id"].flatMap(Int.init), (0...128).contains(slot) {
                if let raw = attrs["used_m"] { add(.filamentLength, raw, unit: "m", label: "used_m", slot: slot) }
                if let raw = attrs["used_g"] { add(.filamentWeight, raw, unit: "g", label: "used_g", slot: slot) }
            }
        }

        mutating func end(_ name: String, depth: Int) {
            if self.depth == depth && name == "plate" {
                observations += pending
                pending.removeAll(keepingCapacity: true)
                self.depth = nil
            }
        }

        private mutating func add(_ field: MetadataField, _ raw: String, unit: String, label: String, slot: Int? = nil) {
            guard observations.count + pending.count < 96, let value = GCodeReader.finite(raw), raw.utf8.count <= 40
            else { return }
            let scope = "plate \(plate)" + (slot.map { " slot \($0)" } ?? "")
            let source = "Metadata/slice_info.config \(label) \(scope)"
            guard !pending.contains(where: { $0.source == source }) else { return }
            pending.append(MetadataObservation(field, value, unit: unit, kind: .estimate, scope: scope, source: source))
        }
    }
}
