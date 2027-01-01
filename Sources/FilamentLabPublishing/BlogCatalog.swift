import Foundation
import FilamentLabCore

package struct BlogCatalog: Sendable {
    package enum Group: CaseIterable, Hashable, Sendable {
        case attempt, settings

        package func label(locale: Locale) -> String {
            let italian = locale.language.languageCode?.identifier == "it"
            switch self {
            case .attempt: return italian ? "Tentativo di stampa" : "Print attempt"
            case .settings: return italian ? "Parametri inseriti a mano" : "Manually entered settings"
            }
        }
    }

    package struct Field: Identifiable, Sendable {
        package let group: Group
        package let id: String
        package let label: String
        package let value: String
        let isEmpty: Bool
        let isReading: Bool
    }

    private let fields: [Field]
    private let heading: String
    private let locale: Locale

    package init(attempt: PrintAttempt, locale: Locale) {
        self.locale = locale
        let italian = locale.language.languageCode?.identifier == "it"
        func text(_ it: String, _ en: String) -> String { italian ? it : en }
        heading = text("Scheda tecnica", "Technical sheet")
        var showAll = PrintDataSelection()
        showAll.includeEmpty = true
        let primary = PrintDataCatalog(attempt: attempt, locale: locale).visibleRows(for: showAll)
        let readings = Dictionary(grouping: ImportedPrintSetting.readings(from: attempt.attachments ?? []), by: \.field)
        var result: [Field] = []

        // Use semantic identifiers: omissions must not depend on which rows are populated
        // or on the order in which posts were selected.
        func append(_ id: String, _ label: String, _ value: String?, group: Group, parameter: PrintParameter? = nil) {
            let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines)
            let populated = raw.flatMap { $0.isEmpty || $0 == "—" ? nil : $0 }
            var displayed = populated ?? "—"
            if group == .attempt, populated != nil, let parameter,
               let source = attempt.importedSettings?[parameter], source.value == parameter.value(in: attempt) {
                displayed = Self.description(field: parameter, value: source.value, source: source,
                                             locale: locale, italian: italian)
            }
            result.append(Field(group: group, id: id, label: label, value: displayed,
                                isEmpty: populated == nil, isReading: false))
            var seen: Set<String> = [displayed]
            if let parameter {
                for reading in readings[parameter] ?? [] {
                    let value = Self.description(field: reading.field, value: reading.value, source: reading.source, locale: locale, italian: italian)
                    guard seen.insert(value).inserted else { continue }
                    let identity = BlogEdition.digest(Data(value.utf8))
                    result.append(Field(group: group, id: "\(id)-\(identity)", label: label, value: value,
                                        isEmpty: false, isReading: true))
                }
            }
        }

        let outcome: String? = switch attempt.outcome {
        case .unknown: nil
        case .succeeded: text("Riuscito", "Succeeded")
        case .partial: text("Parziale", "Partial")
        case .failed: text("Fallito", "Failed")
        case .interrupted: text("Interrotto", "Interrupted")
        }
        append("attempt-date", text("Data", "Date"), attempt.date?.formatted(.dateTime.year().month().day().locale(locale)),
               group: .attempt, parameter: .date)
        append("attempt-printer", text("Stampante", "Printer"), attempt.printer,
               group: .attempt, parameter: .attemptText(.printer))
        append("attempt-material", text("Materiale", "Material"), attempt.material,
               group: .attempt, parameter: .attemptText(.material))
        append("attempt-maker", text("Produttore filamento", "Filament maker"), attempt.filamentMaker, group: .attempt)
        append("attempt-color", text("Colore", "Color"), attempt.filamentColor,
               group: .attempt, parameter: .attemptText(.color))
        append("attempt-outcome", text("Esito", "Outcome"), outcome, group: .attempt)
        for row in primary {
            let key: String = switch row.id {
            case let .measurement(measurement): measurement.rawValue
            case .supports: "supports"
            default: preconditionFailure("Unexpected measurement")
            }
            append("setting-\(key)", row.label, row.value, group: .settings, parameter: row.id)
        }
        fields = result
    }

    package func visible(for selection: BlogSelection) -> [Field] {
        fields.filter { (selection.includeEmpty || !$0.isEmpty) && (selection.showReadings || !$0.isReading) }
    }

    func sheet(for selection: BlogSelection) -> StorySheet? {
        guard selection.includePrintData else { return nil }
        let rows = visible(for: selection).filter { !selection.omittedFields.contains($0.id) }
        guard !rows.isEmpty else { return nil }
        return StorySheet(heading: heading, lines: rows.map { .init(label: $0.label, value: $0.value, group: $0.group.label(locale: locale)) })
    }

    private static func description(field: PrintParameter, value: PrintParameter.Value,
                                    source: ImportedPrintSetting.Source, locale: Locale, italian: Bool) -> String {
        let unit: String = switch field {
        case .measurement(.layer): "mm"
        case .measurement(.speed): "mm/s"
        case .measurement(.nozzle), .measurement(.bed): "°C"
        case .measurement(.infill): "%"
        case .measurement(.duration): "min"
        case .measurement(.grams): "g"
        default: ""
        }
        let displayed: String = switch value {
        case let .number(number): [number.formatted(.number.precision(.fractionLength(0...6)).locale(locale)), unit]
            .filter { !$0.isEmpty }.joined(separator: " ")
        case let .flag(flag): flag ? (italian ? "Sì" : "Yes") : "No"
        case let .text(value): value
        case let .date(value): value.formatted(.dateTime.year().month().day().locale(locale))
        }
        let kind: String = switch source.kind {
        case .profile: italian ? "profilo" : "profile"
        case .setpoint: italian ? "richiesto" : "requested"
        case .estimate: italian ? "stima" : "estimate"
        case .fileModification: italian ? "ultima modifica del file" : "file last modified"
        default: italian ? "dichiarato" : "declared"
        }
        var parts = [source.format == .gcode ? "G-code" : "3MF", kind]
        if !source.scope.isEmpty { parts.append(source.scope) }
        if source.isCorrection { parts.append(italian ? "corretto" : "corrected") }
        return displayed + " (" + parts.joined(separator: ", ") + ")"
    }
}
