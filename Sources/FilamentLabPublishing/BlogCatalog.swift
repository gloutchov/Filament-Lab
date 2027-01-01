import Foundation
import FilamentLabCore

package struct BlogCatalog: Sendable {
    private enum Group {
        case attempt, settings

        func label(locale: Locale) -> String {
            let italian = locale.language.languageCode?.identifier == "it"
            switch self {
            case .attempt: return italian ? "Tentativo di stampa" : "Print attempt"
            case .settings: return italian ? "Parametri inseriti a mano" : "Manually entered settings"
            }
        }
    }

    private let fields: [StorySheet.Line]
    private let heading: String

    package init(attempt: PrintAttempt, locale: Locale) {
        let italian = locale.language.languageCode?.identifier == "it"
        func text(_ it: String, _ en: String) -> String { italian ? it : en }
        heading = text("Scheda tecnica", "Technical sheet")
        let primary = PrintDataCatalog(attempt: attempt, locale: locale).visibleRows(for: PrintDataSelection())
        var result: [StorySheet.Line] = []

        // Only the saved, populated primary values are public, not alternate readings.
        func append(_ label: String, _ value: String?, group: Group, parameter: PrintParameter? = nil) {
            guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty, raw != "—" else { return }
            var displayed = raw
            if group == .attempt, let parameter,
               let source = attempt.importedSettings?[parameter], source.value == parameter.value(in: attempt) {
                displayed = Self.description(field: parameter, value: source.value, source: source,
                                             locale: locale, italian: italian)
            }
            result.append(.init(label: label, value: displayed, group: group.label(locale: locale)))
        }

        let outcome: String? = switch attempt.outcome {
        case .unknown: nil
        case .succeeded: text("Riuscito", "Succeeded")
        case .partial: text("Parziale", "Partial")
        case .failed: text("Fallito", "Failed")
        case .interrupted: text("Interrotto", "Interrupted")
        }
        append(text("Data", "Date"), attempt.date?.formatted(.dateTime.year().month().day().locale(locale)),
               group: .attempt, parameter: .date)
        append(text("Stampante", "Printer"), attempt.printer,
               group: .attempt, parameter: .attemptText(.printer))
        append(text("Materiale", "Material"), attempt.material,
               group: .attempt, parameter: .attemptText(.material))
        append(text("Produttore filamento", "Filament maker"), attempt.filamentMaker, group: .attempt)
        append(text("Colore", "Color"), attempt.filamentColor,
               group: .attempt, parameter: .attemptText(.color))
        append(text("Esito", "Outcome"), outcome, group: .attempt)
        for row in primary {
            append(row.label, row.value, group: .settings)
        }
        fields = result
    }

    func sheet(for selection: BlogSelection) -> StorySheet? {
        guard selection.includePrintData, !fields.isEmpty else { return nil }
        return StorySheet(heading: heading, lines: fields)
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
