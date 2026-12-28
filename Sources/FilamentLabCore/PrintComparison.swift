import Foundation

package enum ComparisonFilter: Hashable, Sendable {
    case all, unspecified, value(String)

    package func includes(_ value: String) -> Bool {
        switch self {
        case .all: true
        case .unspecified: value.isEmpty
        case let .value(match): value == match
        }
    }
}

package enum ComparisonDimension: String, CaseIterable, Identifiable {
    case revision, part, plate, profile

    package var id: Self { self }

    package func value(in attempt: PrintAttempt) -> String {
        guard let context = attempt.comparisonContext else { return "" }
        switch self {
        case .revision: return context.revision
        case .part: return context.part
        case .plate: return context.plate
        case .profile: return context.profile
        }
    }
}

package struct ComparisonEvidence: Sendable {
    package enum Basis: Equatable, Sendable {
        case enteredSetting, unspecified, measured, enteredEstimate, profile, setpoint, slicerEstimate
        case unavailable
    }

    package let attemptID: UUID
    package let field: PrintParameter
    package let value: PrintParameter.Value
    package let basis: Basis
    package let source: ImportedPrintSetting.Source?
}

package struct ComparisonColumn: Identifiable, Sendable {
    package let attempt: PrintAttempt
    package let fields: [PrintParameter: ComparisonEvidence]
    package let estimates: [ImportedPrintSetting]
    package var id: UUID { attempt.id }

    package init(_ attempt: PrintAttempt) {
        self.attempt = attempt
        let attachments = (attempt.attachments ?? []).filter(\.confirmed)
        let readings = Dictionary(grouping: ImportedPrintSetting.readings(from: attachments), by: \.field)
        // A stored value may survive the removal or correction of its source.
        // Keep the value visible and verify the link against the current attachment.
        func evidence(for field: PrintParameter) -> ComparisonEvidence? {
            guard let value = field.value(in: attempt), value != .text("") else { return nil }
            if let source = attempt.importedSettings?[field], source.value == value {
                let exists = readings[field]?.contains { $0.source == source } == true
                let basis: ComparisonEvidence.Basis
                if exists {
                    switch source.kind {
                    case .profile: basis = .profile
                    case .setpoint: basis = .setpoint
                    case .estimate: basis = .slicerEstimate
                    default: basis = .enteredSetting
                    }
                } else {
                    basis = .unavailable
                }
                return .init(attemptID: attempt.id, field: field, value: value, basis: basis, source: source)
            }
            let basis: ComparisonEvidence.Basis
            switch field {
            case .measurement(.duration), .measurement(.grams):
                let recorded = field == .measurement(.duration) ? attempt.durationBasis : attempt.filamentBasis
                switch recorded {
                case .measured: basis = .measured
                case .estimated: basis = .enteredEstimate
                case nil: basis = .unspecified
                }
            default: basis = .enteredSetting
            }
            return .init(attemptID: attempt.id, field: field, value: value, basis: basis, source: nil)
        }
        let parameters = PrintMeasurement.allCases.map(PrintParameter.measurement)
            + PrintAttemptTextField.allCases.map(PrintParameter.attemptText) + [.supports]
        fields = Dictionary(uniqueKeysWithValues: parameters.compactMap { field in
            evidence(for: field).map { (field, $0) }
        })
        let current = fields
        estimates = ImportedPrintSetting.scopedEstimates(from: attachments)
            .filter { $0.source != current[$0.field]?.source }
    }

    package func difference(_ field: PrintMeasurement, from reference: ComparisonColumn) -> ComparisonDifference? {
        guard id != reference.id,
              let a = fields[.measurement(field)], case let .number(value) = a.value,
              let b = reference.fields[.measurement(field)], case let .number(base) = b.value else { return nil }
        if field == .cost {
            guard !attempt.currency.isEmpty, attempt.currency.uppercased() == reference.attempt.currency.uppercased()
            else { return .currency }
        }
        guard (attempt.comparisonContext ?? .init()) == (reference.attempt.comparisonContext ?? .init()),
              (a.source?.scope ?? "") == (b.source?.scope ?? "") else { return .scope }
        guard a.basis == b.basis, a.basis != .unspecified, a.basis != .unavailable else { return .basis }
        if field == .duration || field == .grams || field == .cost {
            guard !attempt.material.isEmpty, attempt.material.caseInsensitiveCompare(reference.attempt.material) == .orderedSame,
                  attempt.outcome == reference.attempt.outcome, attempt.outcome != .unknown else { return .scope }
        }
        // Compare decimal display increments with room for binary conversion noise.
        let delta = value - base
        let tolerance = field.comparisonTolerance
        return abs(delta) <= tolerance + max(value.ulp, base.ulp) ? .equal : .delta(delta)
    }
}

package enum ComparisonDifference: Equatable, Sendable {
    case equal, delta(Double), scope, basis, currency
}

extension PrintMeasurement {
    package var comparisonTolerance: Double {
        switch self {
        case .layer: 0.001
        case .speed, .nozzle, .bed, .infill: 0.1
        case .duration: 1.0 / 60
        case .grams, .cost: 0.01
        }
    }
}

package enum PrintComparison {
    package static func attempts(for modelID: UUID, in attempts: [PrintAttempt]) -> [PrintAttempt] {
        attempts.filter { $0.modelID == modelID }.sorted { a, b in
            let left = a.date ?? .distantPast
            let right = b.date ?? .distantPast
            if a.date == nil && b.date != nil { return false }
            if b.date == nil && a.date != nil { return true }
            if left != right { return left > right }
            return a.id.uuidString < b.id.uuidString
        }
    }
}
