import Foundation

public enum ArchiveError: Error, Equatable, Sendable {
    case invalidEntry, invalidPhoto, invalidAttachment, tooLarge, invalidBackup, unsupportedBackup, unavailable, locked
    case modelDeletionChanged, attemptDeletionChanged, backupDestinationExists
}

public enum PrintOutcome: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case unknown, succeeded, partial, failed, interrupted

    public var id: String { rawValue }
}

public struct PrintModel: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var title = ""
    public var subject = ""
    public var creator = ""
    public var source = ""
    public var license = ""
    public var tags = ""
    public var notes = ""
    public var archived = false

    public init() {}

    public func normalized() throws -> Self {
        var result = self
        result.title = try Fields.text(title, limit: 200)
        result.subject = try Fields.text(subject)
        result.creator = try Fields.text(creator)
        result.source = try Fields.text(source)
        result.license = try Fields.text(license)
        result.tags = try Fields.text(tags, limit: 1000)
        result.notes = try Fields.text(notes, limit: 32_000)
        guard !result.title.isEmpty else { throw ArchiveError.invalidEntry }
        return result
    }
}

public struct PrintAttempt: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var modelID: UUID
    public var date: Date?
    public var printer = ""
    public var material = ""
    public var filamentMaker = ""
    public var filamentColor = ""
    public var outcome = PrintOutcome.unknown
    public var layerHeightMM: Double?
    public var speedMMPerSecond: Double?
    public var nozzleCelsius: Double?
    public var bedCelsius: Double?
    public var infillPercent: Double?
    public var supports: Bool?
    public var durationMinutes: Double?
    public var filamentGrams: Double?
    public var cost: Double?
    public var currency = ""
    public var notes = ""
    public var archived = false
    public var attachments: [PrintAttachment]?
    package var originalPhotoNames: [UUID: String]?
    package var importedSettings: [PrintParameter: ImportedPrintSetting.Source]?
    package var comparisonContext: PrintComparisonContext?
    package var durationBasis: RecordedQuantityBasis?
    package var filamentBasis: RecordedQuantityBasis?

    public init(modelID: UUID) { self.modelID = modelID }

    public func normalized() throws -> Self {
        var result = self
        result.printer = try Fields.text(printer)
        result.material = try Fields.text(material)
        result.filamentMaker = try Fields.text(filamentMaker)
        result.filamentColor = try Fields.text(filamentColor)
        result.notes = try Fields.text(notes, limit: 32_000)
        result.currency = try Fields.text(currency, limit: 12)
        guard date?.timeIntervalSinceReferenceDate.isFinite != false,
              PrintMeasurement.allCases.allSatisfy({ Fields.inRange(self[keyPath: $0.property], $0.range) }),
              importedSettings?.values.allSatisfy(\.isValid) != false else { throw ArchiveError.invalidEntry }
        let sources = importedSettings?.filter { $0.key.value(in: result) == $0.value.value }
        result.importedSettings = sources?.isEmpty == false ? sources : nil
        let context = try comparisonContext?.normalized()
        result.comparisonContext = context == PrintComparisonContext() ? nil : context
        if durationMinutes == nil || sources?[.measurement(.duration)] != nil { result.durationBasis = nil }
        if filamentGrams == nil || sources?[.measurement(.grams)] != nil { result.filamentBasis = nil }
        return result
    }
}

enum Fields {
    static func text(_ input: String, limit: Int = 500) throws -> String {
        guard input.utf8.count <= limit, !input.contains("\0") else { throw ArchiveError.invalidEntry }
        return input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func inRange(_ value: Double?, _ range: ClosedRange<Double>) -> Bool {
        guard let value else { return true }
        return range.contains(value)
    }
}
