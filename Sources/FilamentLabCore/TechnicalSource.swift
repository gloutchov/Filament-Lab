import CryptoKit
import Foundation

package enum WikiTopic: String, Codable, Hashable, CaseIterable, Sendable {
    case printer, material, color, outcome, layer, speed, nozzle, bed, infill, supports
    case duration, grams, cost, observation, comparison
    case tag, article, articleTitle, maker, imported, context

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
        case .tag: "tag hashtag etichette"
        case .article: "articolo article racconto storia story blog"
        case .articleTitle: "titolo title"
        case .maker: "marca brand produttore manufacturer"
        case .imported: "metadati metadata estratti imported"
        case .context: "contesto context revisione revision parte part piatto plate profilo profile"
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
        case recorded, unspecified, measured, estimate, profile, setpoint, slicerEstimate, unavailable, note, declared, counted, fileModification
    }

    package struct Origin: Codable, Equatable, Sendable {
        package let attachmentID: UUID
        package let observationID: String
        package let scope: String
        package let format: OriginalFormat
        package let corrected: Bool

        init(_ value: MetadataObservation, attachment: PrintAttachment) {
            attachmentID = attachment.id
            observationID = value.id
            scope = value.scope
            format = attachment.report.format
            corrected = value.correction != nil
        }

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

    package let fieldName: String?

    init(topic: WikiTopic, value: String, unit: String = "", basis: Basis,
         origin: Origin? = nil, fieldName: String? = nil) {
        self.topic = topic
        self.value = value
        self.unit = unit
        self.basis = basis
        self.origin = origin
        self.fieldName = fieldName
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

    package init(model: PrintModel, attempt: PrintAttempt, comparison: ComparisonNote?,
                 article: Article? = nil, includeMemory: Bool = false) throws {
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
        if includeMemory {
            facts += Self.memoryFacts(attempt: attempt, article: article, existing: facts)
        }
        record = Record(modelID: model.id, attemptID: attempt.id, modelTitle: model.title, date: attempt.date,
                        archived: attempt.archived || model.archived, context: attempt.comparisonContext, facts: facts)
        revision = try Self.digest(record)
    }

    private static func memoryFacts(attempt: PrintAttempt, article: Article?, existing: [WikiFact]) -> [WikiFact] {
        var facts: [WikiFact] = []
        if !attempt.filamentMaker.isEmpty {
            facts.append(.init(topic: .maker, value: attempt.filamentMaker, basis: .recorded))
        }
        if let context = attempt.comparisonContext {
            let fields = [("revision", context.revision), ("part", context.part),
                          ("plate", context.plate), ("profile", context.profile)]
            facts += fields.filter { !$0.1.isEmpty }.map {
                WikiFact(topic: .context, value: $0.1, basis: .recorded, fieldName: $0.0)
            }
        }
        if let article {
            let story = ArticleTags.scan(article.story)
            facts += (story.tags.isEmpty ? article.generatedTags ?? [] : story.tags).map {
                WikiFact(topic: .tag, value: $0, basis: .recorded)
            }
            facts.append(.init(topic: .articleTitle, value: article.title, basis: .note))
            // Split long text into passages for retrieval; retain the complete article locally.
            let narrative = story.prose.runs.map { run in
                if case let .text(value, _) = run { return value }
                return " "
            }.joined()
            facts += Self.passages(narrative).map { .init(topic: .article, value: $0, basis: .note) }
        }
        let represented = Set(existing.compactMap { fact in
            fact.origin.map { [$0.attachmentID.uuidString, $0.observationID] }
        })
        for attachment in attempt.attachments ?? [] {
            for observation in attachment.report.observations {
                let value = observation.correction ?? observation.value
                guard !value.isEmpty,
                      !represented.contains([attachment.id.uuidString, observation.id]) else { continue }
                let basis: WikiFact.Basis = switch observation.kind {
                case .declared: .declared
                case .counted: .counted
                case .profile: .profile
                case .setpoint: .setpoint
                case .estimate: .slicerEstimate
                case .fileModification: .fileModification
                }
                facts.append(.init(topic: .imported, value: value, unit: observation.unit ?? "",
                                   basis: basis, origin: .init(observation, attachment: attachment),
                                   fieldName: observation.field.rawValue))
            }
        }
        return facts
    }

    private static func passages(_ value: String) -> [String] {
        var passages: [String] = []
        for paragraph in value.split(separator: "\n") {
            var rest = paragraph[...]
            while !rest.isEmpty {
                let end = rest.index(rest.startIndex, offsetBy: 400, limitedBy: rest.endIndex) ?? rest.endIndex
                let split = end == rest.endIndex ? end : rest[..<end].lastIndex(where: \.isWhitespace) ?? end
                let boundary = split == rest.startIndex ? end : split
                let passage = rest[..<boundary].trimmingCharacters(in: .whitespacesAndNewlines)
                if !passage.isEmpty { passages.append(passage) }
                rest = rest[boundary...]
            }
        }
        return passages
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
