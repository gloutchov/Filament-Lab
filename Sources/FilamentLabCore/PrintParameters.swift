import Foundation

package enum PrintMeasurement: String, CaseIterable, Identifiable, Codable, Sendable {
    case layer, speed, nozzle, bed, infill, duration, grams, cost

    package var id: Self { self }

    package var property: WritableKeyPath<PrintAttempt, Double?> {
        switch self {
        case .layer: \.layerHeightMM
        case .speed: \.speedMMPerSecond
        case .nozzle: \.nozzleCelsius
        case .bed: \.bedCelsius
        case .infill: \.infillPercent
        case .duration: \.durationMinutes
        case .grams: \.filamentGrams
        case .cost: \.cost
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .layer: 0.001...100
        case .speed: 0...100_000
        case .nozzle, .bed: 0...1_000
        case .infill: 0...100
        case .duration, .grams, .cost: 0...1_000_000
        }
    }
}

package enum PrintAttemptTextField: String, CaseIterable, Codable, Sendable {
    case printer, material, color

    var property: WritableKeyPath<PrintAttempt, String> {
        switch self {
        case .printer: \.printer
        case .material: \.material
        case .color: \.filamentColor
        }
    }

    init?(metadata: MetadataField) {
        switch metadata {
        case .printer: self = .printer
        case .filamentType: self = .material
        case .filamentColor: self = .color
        default: return nil
        }
    }
}

package enum PrintParameter: Hashable, Codable, Sendable {
    case measurement(PrintMeasurement)
    case supports
    case attemptText(PrintAttemptTextField)
    case date

    package enum Value: Hashable, Codable, Sendable {
        case number(Double)
        case flag(Bool)
        case text(String)
        case date(Date)
    }

    package func value(in attempt: PrintAttempt) -> Value? {
        switch self {
        case let .measurement(measurement): attempt[keyPath: measurement.property].map(Value.number)
        case .supports: attempt.supports.map(Value.flag)
        case let .attemptText(field): .text(attempt[keyPath: field.property])
        case .date: attempt.date.map(Value.date)
        }
    }

    func apply(_ value: Value, to attempt: inout PrintAttempt) {
        switch (self, value) {
        case let (.measurement(measurement), .number(number)): attempt[keyPath: measurement.property] = number
        case let (.supports, .flag(flag)): attempt.supports = flag
        case let (.attemptText(field), .text(raw)): attempt[keyPath: field.property] = raw
        case let (.date, .date(date)): attempt.date = date
        default: break
        }
    }
}

package struct ImportedPrintSetting: Equatable, Sendable {
    package struct Source: Codable, Equatable, Sendable {
        package let attachmentID: UUID
        package let format: OriginalFormat
        package let kind: ObservationKind
        package let scope: String
        package let isCorrection: Bool
        package let observationID: String
        package let value: PrintParameter.Value

        var isValid: Bool {
            let dateSource: Bool
            if case .date = value { dateSource = true } else { dateSource = false }
            return dateSource == (kind == .fileModification) &&
                (format == .gcode || format == .threeMF) && scope.utf8.count <= 1_024 &&
                !scope.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) &&
                !observationID.isEmpty && observationID.utf8.count <= 2_500
        }
    }

    package let field: PrintParameter
    package let value: PrintParameter.Value
    package let source: Source

    package static func candidates(from attachments: [PrintAttachment], calendar: Calendar = .current) -> [Self] {
        let groups = Dictionary(grouping: readings(from: attachments, calendar: calendar), by: \.field)
        let order = [.date] + PrintAttemptTextField.allCases.map(PrintParameter.attemptText)
            + PrintMeasurement.allCases.map(PrintParameter.measurement) + [.supports]
        return order.compactMap { field in
            guard let matches = groups[field], let first = matches.first,
                  matches.allSatisfy({ $0.value == first.value }) else { return nil }
            return first
        }
    }

    package static func readings(from attachments: [PrintAttachment], calendar: Calendar = .current) -> [Self] {
        readings(from: attachments, calendar: calendar, scopedEstimates: false)
    }

    static func scopedEstimates(from attachments: [PrintAttachment]) -> [Self] {
        readings(from: attachments.filter(\.confirmed), calendar: .current, scopedEstimates: true)
            .filter { $0.source.kind == .estimate }
    }

    private static func readings(from attachments: [PrintAttachment], calendar: Calendar,
                                 scopedEstimates: Bool) -> [Self] {
        let unsafe: Set<ImportWarning> = [.truncated, .malformed, .damagedArchive,
                                          .unknownFormat, .empty, .limitExceeded]
        var results: [Self] = []
        for attachment in attachments where attachment.role == .instructions || attachment.role == .project {
            guard unsafe.isDisjoint(with: attachment.report.warnings) else { continue }
            let readings = attachment.report.observations
            let partialVariant = attachment.report.warnings.contains(.unsupportedVariant)
            if (!partialVariant || attachment.report.format == .threeMF),
               let modifiedAt = attachment.fileModifiedAt {
                let value = PrintParameter.Value.date(calendar.startOfDay(for: modifiedAt))
                let source = Source(attachmentID: attachment.id, format: attachment.report.format,
                                    kind: .fileModification, scope: "", isCorrection: false,
                                    observationID: "fileModification", value: value)
                results.append(Self(field: .date, value: value, source: source))
            }
            let scopes = Set(readings.compactMap { observation -> String? in
                guard observation.scope.hasPrefix("plate ") else { return nil }
                return observation.scope.split(separator: " ").dropFirst().first.map(String.init)
            })
            let multiplePlates = scopes.count > 1 || readings.contains { $0.field == .plates && (Int($0.value) ?? 0) > 1 }
            for observation in readings {
                // A 3MF geometry extension or nested archive is independent of the scanned slicer profile.
                if partialVariant && (attachment.report.format != .threeMF || observation.kind != .profile) { continue }
                guard let candidate = candidate(observation, attachment: attachment, multiplePlates: multiplePlates,
                                                scopedEstimates: scopedEstimates) else { continue }
                results.append(candidate)
            }
        }
        return results
    }

    private static func candidate(_ observation: MetadataObservation, attachment: PrintAttachment,
                                  multiplePlates: Bool, scopedEstimates: Bool) -> Self? {
        let correction = observation.correction?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let raw = correction.isEmpty ? observation.value.trimmingCharacters(in: .whitespacesAndNewlines) : correction
        let scope = observation.scope
        let kind = observation.kind
        let unit = observation.unit
        let field: PrintParameter
        let value: PrintParameter.Value
        if let attemptField = PrintAttemptTextField(metadata: observation.field) {
            guard kind == .profile || (attemptField == .printer && kind == .declared),
                  !raw.isEmpty, raw.utf8.count <= 500,
                  !raw.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
                  !["unknown", "undefined", "n/a"].contains(raw.lowercased()) else { return nil }
            field = .attemptText(attemptField)
            value = .text(raw)
        } else if observation.field == .support {
            guard kind == .profile else { return nil }
            switch raw.lowercased() {
            case "true", "1": value = .flag(true)
            case "false", "0": value = .flag(false)
            default: return nil
            }
            field = .supports
        } else {
            guard let input = Double(raw), input.isFinite else { return nil }
            let measurement: PrintMeasurement
            var number = input
            switch observation.field {
            case .nominalLayer where kind == .profile && unit == "mm": measurement = .layer
            case .feedRate where kind == .profile && unit == "mm/s" && (scope.isEmpty || scope == "outer wall"):
                measurement = .speed
            case .nozzle where unit == "°C" && input > 0 && (kind == .profile || kind == .setpoint):
                measurement = .nozzle
            case .bed where unit == "°C" && input > 0 && (kind == .profile || kind == .setpoint):
                measurement = .bed
            case .infill where kind == .profile && unit == "%": measurement = .infill
            case .duration where kind == .estimate && (unit == "s" || unit == "min") &&
                (!multiplePlates || scopedEstimates):
                measurement = .duration
                if unit == "s" { number /= 60 }
            case .filamentWeight where kind == .estimate && unit == "g" &&
                (scopedEstimates || (!multiplePlates && (scope.isEmpty || scope == "plate 1"))): measurement = .grams
            default: return nil
            }
            guard measurement.range.contains(number) else { return nil }
            field = .measurement(measurement)
            value = .number(number)
        }
        let source = Source(attachmentID: attachment.id, format: attachment.report.format,
                            kind: kind, scope: scope, isCorrection: !correction.isEmpty,
                            observationID: observation.id, value: value)
        return Self(field: field, value: value, source: source)
    }
}
