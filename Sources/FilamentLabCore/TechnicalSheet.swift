import Foundation

package struct StorySheet: Equatable, Sendable {
    package struct Line: Equatable, Sendable {
        package let label: String
        package let value: String
        package let group: String?

        package init(label: String, value: String, group: String? = nil) {
            self.label = label
            self.value = value
            self.group = group
        }
    }

    package let heading: String
    package let lines: [Line]

    package init(heading: String, lines: [Line]) {
        self.heading = heading
        self.lines = lines
    }
}

package struct PrintDataSelection: Equatable, Sendable {
    package var enabled = false
    package var includeEmpty = false
    package var selected: Set<PrintParameter> = []

    package init() {}
}

package struct PrintDataCatalog: Sendable {
    package struct Row: Identifiable, Sendable {
        package let id: PrintParameter
        package let label: String
        package let value: String
        let isEmpty: Bool
    }

    private let heading: String
    private let rows: [Row]

    package func visibleRows(for selection: PrintDataSelection) -> [Row] {
        rows.filter { selection.includeEmpty || !$0.isEmpty }
    }

    package func sheet(for selection: PrintDataSelection) -> StorySheet? {
        guard selection.enabled else { return nil }
        let lines = visibleRows(for: selection).compactMap { row -> StorySheet.Line? in
            guard selection.selected.contains(row.id) else { return nil }
            return StorySheet.Line(label: row.label, value: row.value)
        }
        guard !lines.isEmpty else { return nil }
        return StorySheet(heading: heading, lines: lines)
    }

    package init(attempt: PrintAttempt, locale: Locale) {
        let italian = locale.language.languageCode?.identifier == "it"
        func text(_ it: String, _ en: String) -> String { italian ? it : en }
        let fields: [(PrintMeasurement, String, String)] = [
            (.layer, text("Altezza layer", "Layer height"), "mm"),
            (.speed, text("Velocità", "Speed"), "mm/s"),
            (.nozzle, text("Ugello", "Nozzle"), "°C"),
            (.bed, text("Piano", "Bed"), "°C"),
            (.infill, text("Riempimento", "Infill"), "%"),
            (.duration, text("Durata", "Duration"), "min"),
            (.grams, text("Quantità filamento", "Filament amount"), "g"),
            (.cost, text("Costo", "Cost"), attempt.currency)
        ]

        func provenance(for field: PrintParameter) -> String {
            guard let source = attempt.importedSettings?[field], source.value == field.value(in: attempt) else {
                return text(" · inserito", " · entered")
            }
            let kind = switch source.kind {
            case .declared: text("dichiarato", "declared")
            case .counted: text("conteggio", "counted")
            case .profile: text("profilo", "profile")
            case .setpoint: text("richiesto", "requested")
            case .estimate: text("stima", "estimate")
            case .fileModification: text("ultima modifica del file", "file last modified")
            }
            let format = source.format == .gcode ? "G-code" : "3MF"
            var parts = [format, kind]
            if !source.scope.isEmpty { parts.append(source.scope) }
            if source.isCorrection { parts.append(text("corretto", "corrected")) }
            return " (" + parts.joined(separator: ", ") + ")"
        }

        let measurements = fields.map { measurement, label, unit in
            let field = PrintParameter.measurement(measurement)
            let value = attempt[keyPath: measurement.property].map { number in
                let digits = number.formatted(.number.precision(.fractionLength(0...6)).locale(locale))
                return [digits, unit].filter { !$0.isEmpty }.joined(separator: " ") + provenance(for: field)
            }
            return Row(id: field, label: label, value: value ?? "—", isEmpty: value == nil)
        }
        let support = attempt.supports.map { ($0 ? text("Sì", "Yes") : text("No", "No")) + provenance(for: .supports) }
        self.heading = text("Scheda tecnica", "Technical sheet")
        self.rows = measurements + [Row(id: .supports, label: text("Supporti", "Supports"),
                                        value: support ?? "—", isEmpty: support == nil)]
    }
}
