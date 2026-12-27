import Foundation
import FilamentLabCore

package struct BlogCatalog: Sendable {
    package struct Field: Identifiable, Sendable {
        package let id: String
        package let label: String
        package let value: String
        let isEmpty: Bool
        let isReading: Bool
    }

    private let fields: [Field]
    private let heading: String

    package init(attempt: PrintAttempt, locale: Locale) {
        let italian = locale.language.languageCode?.identifier == "it"
        heading = italian ? "Scheda tecnica" : "Technical sheet"
        var showAll = PrintDataSelection()
        showAll.includeEmpty = true
        let primary = PrintDataCatalog(attempt: attempt, locale: locale).visibleRows(for: showAll)
        let readings = Dictionary(grouping: ImportedPrintSetting.readings(from: attempt.attachments ?? []), by: \.field)
        var result: [Field] = []
        for (index, row) in primary.enumerated() {
            result.append(Field(id: "\(index)", label: row.label, value: row.value, isEmpty: row.value == "—", isReading: false))
            var seen: Set<String> = [row.value]
            for reading in readings[row.id] ?? [] {
                let value = Self.description(reading, locale: locale, italian: italian)
                guard seen.insert(value).inserted else { continue }
                let identity = BlogEdition.digest(Data(value.utf8))
                result.append(Field(id: "\(index)-\(identity)", label: row.label, value: value,
                                    isEmpty: false, isReading: true))
            }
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
        return StorySheet(heading: heading, lines: rows.map { .init(label: $0.label, value: $0.value) })
    }

    private static func description(_ reading: ImportedPrintSetting, locale: Locale, italian: Bool) -> String {
        let source = reading.source
        let unit: String = switch reading.field {
        case .measurement(.layer): "mm"
        case .measurement(.speed): "mm/s"
        case .measurement(.nozzle), .measurement(.bed): "°C"
        case .measurement(.infill): "%"
        case .measurement(.duration): "min"
        case .measurement(.grams): "g"
        default: ""
        }
        let displayed: String = switch reading.value {
        case let .number(number): [number.formatted(.number.precision(.fractionLength(0...6)).locale(locale)), unit]
            .filter { !$0.isEmpty }.joined(separator: " ")
        case let .flag(flag): flag ? (italian ? "Sì" : "Yes") : "No"
        case let .text(value): value
        case let .date(value): value.formatted(.dateTime.locale(locale))
        }
        let kind: String = switch source.kind {
        case .profile: italian ? "profilo" : "profile"
        case .setpoint: italian ? "richiesto" : "requested"
        case .estimate: italian ? "stima" : "estimate"
        default: italian ? "dichiarato" : "declared"
        }
        var parts = [source.format == .gcode ? "G-code" : "3MF", kind]
        if !source.scope.isEmpty { parts.append(source.scope) }
        if source.isCorrection { parts.append(italian ? "corretto" : "corrected") }
        return displayed + " (" + parts.joined(separator: ", ") + ")"
    }
}
