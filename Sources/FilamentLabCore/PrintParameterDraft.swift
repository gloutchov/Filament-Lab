import Foundation

package struct PrintParameterDraft {
    package enum Input: Equatable {
        case number(String)
        case support(Bool?)
        case text(String)
        case date(Date?, defaulted: Bool)

        var hasValue: Bool {
            switch self {
            case let .number(raw), let .text(raw): raw.contains { !$0.isWhitespace }
            case let .support(value): value != nil
            case let .date(value, defaulted): !defaulted && value != nil
            }
        }
    }

    package struct Overwrite {
        let setting: ImportedPrintSetting
        package let current: Input
        package let proposed: Input
        package var field: PrintParameter { setting.field }
    }

    private let format: FloatingPointFormatStyle<Double>
    private let calendar: Calendar
    private var measurements: [PrintMeasurement: String]
    private var attemptFields: [PrintAttemptTextField: String]
    private var dateInput: Input
    private var previousInputs: [PrintParameter: Input] = [:]
    package private(set) var supports: Bool?
    package private(set) var sources: [PrintParameter: ImportedPrintSetting.Source]
    package private(set) var overwrites: [Overwrite] = []

    package init(attempt: PrintAttempt, locale: Locale, defaultDate: Date? = nil, calendar: Calendar = .current) {
        let format = FloatingPointFormatStyle<Double>.number.locale(locale)
            .precision(.fractionLength(0...8))
        self.format = format
        self.calendar = calendar
        self.measurements = Dictionary(uniqueKeysWithValues: PrintMeasurement.allCases.compactMap { measurement in
            attempt[keyPath: measurement.property].map { (measurement, $0.formatted(format)) }
        })
        self.attemptFields = Dictionary(uniqueKeysWithValues: PrintAttemptTextField.allCases.map { field in
            (field, attempt[keyPath: field.property])
        })
        self.dateInput = .date(attempt.date ?? defaultDate.map { calendar.startOfDay(for: $0) },
                               defaulted: attempt.date == nil && defaultDate != nil)
        self.supports = attempt.supports
        self.sources = attempt.importedSettings ?? [:]
    }

    package func measurement(_ field: PrintMeasurement) -> String { measurements[field, default: ""] }

    package mutating func setMeasurement(_ raw: String, for field: PrintMeasurement) {
        updateManually(.number(raw), field: .measurement(field))
    }

    package mutating func setSupports(_ value: Bool?) {
        updateManually(.support(value), field: .supports)
    }

    package func text(_ field: PrintAttemptTextField) -> String { attemptFields[field, default: ""] }

    package mutating func setText(_ raw: String, for field: PrintAttemptTextField) {
        updateManually(.text(raw), field: .attemptText(field))
    }

    package var date: Date? {
        guard case let .date(value, _) = dateInput else { return nil }
        return value
    }

    package mutating func setDate(_ date: Date?) {
        updateManually(.date(date.map { calendar.startOfDay(for: $0) }, defaulted: false), field: .date)
    }

    package mutating func updateAttachments(before: [PrintAttachment], after: [PrintAttachment]) {
        let candidates = ImportedPrintSetting.candidates(from: after, calendar: calendar)
        let byField = Dictionary(uniqueKeysWithValues: candidates.map { ($0.field, $0) })
        for (field, previous) in previousInputs {
            if let candidate = byField[field], sources[field]?.value == candidate.value {
                sources[field] = candidate.source
            } else {
                updateManually(previous, field: field)
            }
        }
        let oldIDs = Set(before.map(\.id))
        let removedIDs = oldIDs.subtracting(after.map(\.id))
        sources = sources.filter { !removedIDs.contains($0.value.attachmentID) }
        let added = after.filter { !oldIDs.contains($0.id) }
        guard !added.isEmpty else { return }
        let offered = Set(ImportedPrintSetting.candidates(from: added, calendar: calendar).map(\.field))
        overwrites = []
        for candidate in candidates where offered.contains(candidate.field) {
            let current = input(candidate.field)
            if agrees(current, with: candidate.value) { continue }
            let proposed = formatted(candidate.value)
            if current.hasValue {
                overwrites.append(Overwrite(setting: candidate, current: current, proposed: proposed))
            } else {
                apply(candidate, proposed: proposed, replacing: current)
            }
        }
    }

    package mutating func confirmOverwrites(attachments: [PrintAttachment]) {
        let valid = ImportedPrintSetting.candidates(from: attachments, calendar: calendar)
        for replacement in overwrites where input(replacement.field) == replacement.current && valid.contains(replacement.setting) {
            apply(replacement.setting, proposed: replacement.proposed, replacing: replacement.current)
        }
        discardOverwrites()
    }

    package mutating func discardOverwrites() { overwrites = [] }

    package func save(into attempt: inout PrintAttempt) throws {
        for field in PrintMeasurement.allCases {
            if let source = sources[.measurement(field)] {
                PrintParameter.measurement(field).apply(source.value, to: &attempt)
                continue
            }
            let input = measurement(field).trimmingCharacters(in: .whitespacesAndNewlines)
            if input.isEmpty {
                attempt[keyPath: field.property] = nil
            } else {
                guard let number = try? format.parseStrategy.parse(input) else { throw ArchiveError.invalidEntry }
                attempt[keyPath: field.property] = number
            }
        }
        attempt.supports = supports
        for field in PrintAttemptTextField.allCases {
            attempt[keyPath: field.property] = text(field)
        }
        attempt.date = date
        attempt.importedSettings = sources.isEmpty ? nil : sources
    }

    private mutating func apply(_ setting: ImportedPrintSetting, proposed: Input, replacing previous: Input) {
        previousInputs[setting.field] = previous
        sources[setting.field] = setting.source
        write(proposed, field: setting.field)
    }

    private mutating func updateManually(_ input: Input, field: PrintParameter) {
        write(input, field: field)
        sources.removeValue(forKey: field)
        previousInputs.removeValue(forKey: field)
    }

    private mutating func write(_ input: Input, field: PrintParameter) {
        switch (field, input) {
        case let (.measurement(measurement), .number(raw)): measurements[measurement] = raw
        case let (.supports, .support(value)): supports = value
        case let (.attemptText(field), .text(raw)): attemptFields[field] = raw
        case (.date, .date): dateInput = input
        default: break
        }
    }

    private func input(_ field: PrintParameter) -> Input {
        switch field {
        case let .measurement(measurement): .number(self.measurement(measurement))
        case .supports: .support(supports)
        case let .attemptText(field): .text(text(field))
        case .date: dateInput
        }
    }

    private func formatted(_ value: PrintParameter.Value) -> Input {
        switch value {
        case let .number(number): .number(number.formatted(format))
        case let .flag(flag): .support(flag)
        case let .text(raw): .text(raw)
        case let .date(date): .date(date, defaulted: false)
        }
    }

    private func agrees(_ input: Input, with value: PrintParameter.Value) -> Bool {
        switch (input, value) {
        case let (.number(raw), .number(number)):
            let current = try? format.parseStrategy.parse(raw.trimmingCharacters(in: .whitespacesAndNewlines))
            return current == number
        case let (.support(current), .flag(flag)): return current == flag
        case let (.text(raw), .text(value)): return raw.trimmingCharacters(in: .whitespacesAndNewlines) == value
        case let (.date(current, defaulted), .date(value)): return !defaulted && current == value
        default: return false
        }
    }
}
