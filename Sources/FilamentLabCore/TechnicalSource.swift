import CryptoKit
import Foundation

package enum WikiTopic: String, Codable, Hashable, CaseIterable, Sendable {
    case printer, material, color, outcome, layer, speed, nozzle, bed, infill, supports
    case duration, grams, cost, observation, comparison

    // Both languages participate in search. Canonical field and unit stay independent of locale.
    var terms: String {
        switch self {
        case .printer: "printer stampante stampanti"
        case .material: "materiale material filament filamento"
        case .color: "colore color colour"
        case .outcome: "esito outcome risultato riuscita riuscite riuscito successo success failed fallita falliti errore error errori"
        case .layer: "layer strato altezza height"
        case .speed: "speed velocita veloce mm/s"
        case .nozzle: "ugello nozzle temperatura temperature"
        case .bed: "piano piatto bed temperatura temperature"
        case .infill: "infill riempimento"
        case .supports: "support supports supporti"
        case .duration: "durata durate tempo tempi duration durations time times minuti minutes minute minuto"
        case .grams: "grammi grams consumo consumi consumption usage peso mass weight"
        case .cost: "cost costo costi prezzo price"
        case .observation: "nota note osservazioni observations problemi problems difetti defects errore error errori failed failure"
        case .comparison: "confronto comparison differenze differences"
        }
    }

    init?(_ field: PrintParameter) {
        switch field {
        case let .measurement(measurement): self.init(rawValue: measurement.rawValue)
        case .supports: self = .supports
        case let .attemptText(field): self.init(rawValue: field.rawValue)
        case .date: return nil
        }
    }

    func unit(currency: String) -> String {
        switch self {
        case .layer: "mm"
        case .speed: "mm/s"
        case .nozzle, .bed: "°C"
        case .infill: "%"
        case .duration: "min"
        case .grams: "g"
        case .cost: currency
        default: ""
        }
    }
}

package struct WikiFact: Codable, Equatable, Sendable {
    package enum Basis: String, Codable, Sendable {
        case recorded, unspecified, measured, estimate, profile, setpoint, slicerEstimate, unavailable, note
    }

    package struct Origin: Codable, Equatable, Sendable {
        package let attachmentID: UUID
        package let observationID: String
        package let scope: String
        package let format: OriginalFormat
        package let corrected: Bool

        init(_ value: ImportedPrintSetting.Source) {
            attachmentID = value.attachmentID
            observationID = value.observationID
            scope = value.scope
            format = value.format
            corrected = value.isCorrection
        }
    }

    package let topic: WikiTopic
    package let value: String
    package let unit: String
    package let basis: Basis
    package let origin: Origin?

    init(topic: WikiTopic, value: String, unit: String = "", basis: Basis, origin: Origin? = nil) {
        self.topic = topic
        self.value = value
        self.unit = unit
        self.basis = basis
        self.origin = origin
    }

    init?(field: PrintParameter, value: PrintParameter.Value, basis: Basis,
          origin: Origin?, currency: String) {
        guard let topic = WikiTopic(field) else { return nil }
        let text: String
        switch value {
        case let .number(number): text = String(number)
        case let .text(value): text = value
        case let .flag(flag): text = flag ? "true" : "false"
        case .date: return nil
        }
        self.init(topic: topic, value: text, unit: topic.unit(currency: currency), basis: basis, origin: origin)
    }
}

package struct WikiReference: Codable, Hashable, Sendable {
    package let attemptID: UUID
    package let revision: String
}

package struct WikiSource: Codable, Equatable, Identifiable, Sendable {
    package struct Record: Codable, Equatable, Sendable {
        package let modelID: UUID
        package let attemptID: UUID
        package let modelTitle: String
        package let date: Date?
        package let archived: Bool
        package let context: PrintComparisonContext?
        package let facts: [WikiFact]
    }

    package let record: Record
    package let revision: String
    package var reference: WikiReference { .init(attemptID: record.attemptID, revision: revision) }
    package var id: WikiReference { reference }
    package var filename: String { "\(record.attemptID.uuidString.lowercased())-\(revision).md" }

    package init(model: PrintModel, attempt: PrintAttempt, comparison: ComparisonNote?) throws {
        guard model.id == attempt.modelID else { throw ArchiveError.invalidEntry }
        let column = ComparisonColumn(attempt)
        let order: [PrintParameter] = [.attemptText(.printer), .attemptText(.material), .attemptText(.color)] +
            PrintMeasurement.allCases.map(PrintParameter.measurement) + [.supports]
        var facts = order.compactMap { parameter -> WikiFact? in
            guard let evidence = column.fields[parameter] else { return nil }
            let basis: WikiFact.Basis = switch evidence.basis {
            case .enteredSetting: .recorded
            case .unspecified: .unspecified
            case .measured: .measured
            case .enteredEstimate: .estimate
            case .profile: .profile
            case .setpoint: .setpoint
            case .slicerEstimate: .slicerEstimate
            case .unavailable: .unavailable
            }
            return WikiFact(field: parameter, value: evidence.value, basis: basis,
                            origin: evidence.source.map(WikiFact.Origin.init), currency: attempt.currency)
        }
        facts += column.estimates.compactMap { estimate in
            WikiFact(field: estimate.field, value: estimate.value, basis: .slicerEstimate,
                     origin: WikiFact.Origin(estimate.source), currency: attempt.currency)
        }
        if attempt.outcome != .unknown {
            facts.append(.init(topic: .outcome, value: attempt.outcome.rawValue, basis: .recorded))
        }
        if !attempt.notes.isEmpty { facts.append(.init(topic: .observation, value: attempt.notes, basis: .note)) }
        if let comparison, comparison.modelID == model.id, comparison.attemptIDs.contains(attempt.id) {
            facts.append(.init(topic: .comparison, value: comparison.text, basis: .note))
        }
        record = Record(modelID: model.id, attemptID: attempt.id, modelTitle: model.title, date: attempt.date,
                        archived: attempt.archived || model.archived, context: attempt.comparisonContext, facts: facts)
        revision = try Self.digest(record)
    }

    func validate(modelID: UUID, limits: WikiLimits) throws {
        guard record.modelID == modelID, record.facts.count <= limits.factsPerSource,
              record.date?.timeIntervalSinceReferenceDate.isFinite != false,
              !record.modelTitle.isEmpty, try Fields.text(record.modelTitle, limit: 200) == record.modelTitle,
              try record.context?.normalized() == record.context,
              try Self.digest(record) == revision else { throw ArchiveError.invalidEntry }
        for fact in record.facts {
            guard !fact.value.isEmpty, fact.value.utf8.count <= ComparisonNote.textBytes,
                  !fact.value.contains("\0"), fact.unit.utf8.count <= 12, !fact.unit.contains("\0"),
                  fact.origin.map({ $0.scope.utf8.count <= 1_024 && $0.observationID.utf8.count <= 2_500 &&
                      !$0.observationID.isEmpty && !$0.scope.contains("\0") && !$0.observationID.contains("\0") }) != false
            else { throw ArchiveError.invalidEntry }
        }
    }

    private static func digest(_ record: Record) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try SHA256.hash(data: encoder.encode(record)).map { String(format: "%02x", $0) }.joined()
    }
}
