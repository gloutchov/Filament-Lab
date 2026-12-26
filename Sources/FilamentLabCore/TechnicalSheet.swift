import Foundation

public struct StorySheet: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public let label: String
        public let value: String
    }

    public let heading: String
    public let lines: [Line]

    public static let empty = StorySheet(heading: "", lines: [])

    public static func make(from attempt: PrintAttempt, locale: Locale) -> StorySheet {
        let italian = locale.language.languageCode?.identifier == "it"
        func text(_ it: String, _ en: String) -> String { italian ? it : en }
        var lines: [Line] = []
        func add(_ label: String, _ value: String) {
            if !value.isEmpty { lines.append(Line(label: label, value: value)) }
        }
        func measured(_ label: String, _ value: Double?, _ unit: String = "") {
            guard let value else { return }
            let formatted = value.formatted(.number.precision(.fractionLength(0...6)).locale(locale))
            add(label, [formatted, unit, text("· inserito", "· entered")].filter { !$0.isEmpty }.joined(separator: " "))
        }
        if let date = attempt.date {
            add(text("Data", "Date"), date.formatted(.dateTime.year().month().day().locale(locale)))
        }
        add(text("Stampante", "Printer"), attempt.printer)
        add(text("Materiale", "Material"), attempt.material)
        add(text("Produttore filamento", "Filament maker"), attempt.filamentMaker)
        add(text("Colore", "Color"), attempt.filamentColor)
        let outcome = switch attempt.outcome {
        case .unknown: ""
        case .succeeded: text("Riuscito", "Succeeded")
        case .partial: text("Parziale", "Partial")
        case .failed: text("Fallito", "Failed")
        case .interrupted: text("Interrotto", "Interrupted")
        }
        add(text("Esito", "Outcome"), outcome)
        measured(text("Altezza layer", "Layer height"), attempt.layerHeightMM, "mm")
        measured(text("Velocità", "Speed"), attempt.speedMMPerSecond, "mm/s")
        measured(text("Ugello", "Nozzle"), attempt.nozzleCelsius, "°C")
        measured(text("Piano", "Bed"), attempt.bedCelsius, "°C")
        measured(text("Riempimento", "Infill"), attempt.infillPercent, "%")
        measured(text("Durata", "Duration"), attempt.durationMinutes, "min")
        measured(text("Quantità filamento", "Filament amount"), attempt.filamentGrams, "g")
        measured(text("Costo", "Cost"), attempt.cost, attempt.currency)
        if let supports = attempt.supports {
            add(text("Supporti", "Supports"), supports ? text("Sì", "Yes") : text("No", "No"))
        }

        let fields: [MetadataField: String] = [
            .printer: text("Stampante", "Printer"), .duration: text("Durata", "Duration"),
            .filamentLength: text("Lunghezza filamento", "Filament length"),
            .filamentWeight: text("Massa filamento", "Filament mass"),
            .nominalLayer: text("Altezza layer", "Layer height"), .layers: "Layer",
            .nozzle: text("Ugello", "Nozzle"), .bed: text("Piano", "Bed"),
            .feedRate: text("Velocità", "Feed rate"), .diameter: text("Diametro ugello", "Nozzle diameter"),
            .filamentType: text("Tipo di filamento", "Filament type"), .infill: text("Riempimento", "Infill"),
            .support: text("Supporti", "Supports")
        ]
        for (index, item) in (attempt.attachments ?? []).enumerated() where item.confirmed && item.role != .opaque {
            for observation in item.report.observations {
                guard let label = fields[observation.field] else { continue }
                let kind = switch observation.kind {
                case .declared: text("dichiarato", "declared")
                case .counted: text("conteggio", "counted")
                case .profile: text("profilo", "profile")
                case .setpoint: text("richiesto", "requested")
                case .estimate: text("stima", "estimate")
                }
                let source = text("allegato", "attachment") + " \(index + 1)"
                var value = [observation.value, observation.unit ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
                if let change = observation.correction {
                    value += " · " + text("correzione", "correction") + " " + change
                }
                let scope = observation.scope
                add(label, value + " (" + [kind, source, scope].filter { !$0.isEmpty }.joined(separator: ", ") + ")")
            }
        }
        if lines.isEmpty { add(text("Dati", "Data"), text("Nessun dato registrato.", "No data recorded.")) }
        return StorySheet(heading: text("Scheda tecnica", "Technical sheet"), lines: lines)
    }
}
