import Foundation
import Testing
import FilamentLabCore

@Suite("Print comparison")
struct PrintComparisonTests {
    @Test func measuredEstimatedAndMissingEvidenceAreDistinct() throws {
        let model = UUID()
        var measured = PrintAttempt(modelID: model)
        measured.printer = "Printer A"
        measured.material = "PLA"
        measured.outcome = .succeeded
        measured.durationMinutes = 21
        measured.durationBasis = .measured
        measured.filamentGrams = 13
        measured.layerHeightMM = 0.2
        measured.speedMMPerSecond = 45
        measured.cost = 2
        measured.currency = "EUR"

        var failed = PrintAttempt(modelID: model)
        failed.printer = "Printer B"
        failed.material = "PLA"
        failed.outcome = .failed
        failed.layerHeightMM = 0.201
        failed.speedMMPerSecond = 60
        failed.cost = 3
        failed.currency = "USD"
        let attachment = file(.gcode, [.init(.duration, "1200", unit: "s", kind: .estimate, source: "TIME")])
        failed.attachments = [attachment]
        let candidate = try #require(ImportedPrintSetting.candidates(from: [attachment]).first)
        failed.durationMinutes = 20
        failed.importedSettings = [candidate.field: candidate.source]

        let a = ComparisonColumn(measured)
        let b = ComparisonColumn(failed)
        let incomplete = ComparisonColumn(PrintAttempt(modelID: model))
        #expect(a.fields[.measurement(.duration)]?.basis == .measured)
        #expect(a.fields[.measurement(.grams)]?.basis == .unspecified)
        #expect(b.fields[.measurement(.duration)]?.basis == .slicerEstimate)
        #expect(b.fields[.measurement(.duration)]?.value == .number(20))
        #expect(b.estimates.isEmpty)
        #expect(b.difference(.duration, from: a) == .basis)
        #expect(b.difference(.cost, from: a) == .currency)
        #expect(b.difference(.layer, from: a) == .equal)
        #expect(b.difference(.speed, from: a) == .delta(15))
        #expect(a.difference(.speed, from: b) == .delta(-15))
        #expect(incomplete.fields[.measurement(.duration)] == nil)
        #expect(incomplete.difference(.speed, from: a) == nil)
    }

    @Test func scopeFiltersOrderingAndIncompatibleValues() throws {
        let model = UUID()
        var anAttempt = PrintAttempt(modelID: model)
        anAttempt.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        anAttempt.date = .distantPast
        anAttempt.comparisonContext = PrintComparisonContext()
        anAttempt.comparisonContext?.revision = "R1"
        anAttempt.comparisonContext?.part = "Bracket"
        anAttempt.comparisonContext?.plate = "1"
        anAttempt.comparisonContext?.profile = " Standard "
        anAttempt = try anAttempt.normalized()
        #expect(anAttempt.comparisonContext?.profile == "Standard")
        anAttempt.nozzleCelsius = 205
        anAttempt.durationMinutes = 60
        anAttempt.durationBasis = .measured
        anAttempt.material = "PLA"
        anAttempt.outcome = .succeeded

        var second = anAttempt
        second.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        second.nozzleCelsius = 215
        second.comparisonContext?.profile = "Fast"
        #expect(ComparisonColumn(second).difference(.nozzle, from: .init(anAttempt)) == .scope)
        second.comparisonContext = anAttempt.comparisonContext
        second.durationMinutes = 59
        second.material = "PETG"
        #expect(ComparisonColumn(second).difference(.duration, from: .init(anAttempt)) == .scope)
        second.material = "pla"
        #expect(ComparisonColumn(second).difference(.duration, from: .init(anAttempt)) == .delta(-1))

        let unknown = PrintAttempt(modelID: model)
        let foreign = PrintAttempt(modelID: UUID())
        #expect(PrintComparison.attempts(for: model, in: [unknown, second, foreign, anAttempt]).map(\.id)
                == [anAttempt.id, second.id, unknown.id])
        #expect(ComparisonFilter.value("Bracket").includes(ComparisonDimension.part.value(in: second)))
        #expect(!ComparisonFilter.unspecified.includes(ComparisonDimension.plate.value(in: second)))
        #expect(ComparisonFilter.unspecified.includes(ComparisonDimension.revision.value(in: unknown)))
    }

    @Test func multiplateEstimatesStayScopedWithOriginalUnits() {
        let attachment = file(.threeMF, [
            .init(.duration, "120", unit: "s", kind: .estimate, scope: "plate 1", source: "prediction"),
            .init(.duration, "2", unit: "min", kind: .estimate, scope: "plate 2", source: "prediction"),
            .init(.filamentWeight, "3", unit: "g", kind: .estimate, scope: "plate 2 slot 1", source: "used_g"),
            .init(.filamentWeight, "4", unit: "oz", kind: .estimate, scope: "plate 2 slot 2", source: "used_oz")
        ])
        var attempt = PrintAttempt(modelID: UUID())
        attempt.attachments = [attachment]
        #expect(ImportedPrintSetting.candidates(from: [attachment]).isEmpty)
        let column = ComparisonColumn(attempt)
        #expect(column.fields[.measurement(.duration)] == nil)
        #expect(column.estimates.map(\.value) == [.number(2), .number(2), .number(3)])
        #expect(column.estimates.map(\.source.scope) == ["plate 1", "plate 2", "plate 2 slot 1"])
        #expect(column.estimates[0].source.observationID == attachment.report.observations[0].id)
        var damaged = file(.gcode, attachment.report.observations, warnings: [.truncated])
        attempt.attachments = [damaged]
        #expect(ComparisonColumn(attempt).estimates.isEmpty)
        damaged.confirmed = false
        attempt.attachments = [damaged]
        #expect(ComparisonColumn(attempt).estimates.isEmpty)
    }

    @Test func syntheticCorpusLocatesCurrentEvidenceAndExposesUnansweredQuestions() throws {
        let model = UUID()
        let estimate = MetadataObservation(.duration, "120", unit: "s", kind: .estimate, source: "line 3")
        var initial = file(.gcode, [estimate])
        var actual = PrintAttempt(modelID: model)
        actual.durationMinutes = 3
        actual.durationBasis = .measured
        actual.outcome = .succeeded
        var failed = PrintAttempt(modelID: model)
        failed.durationMinutes = 2
        failed.outcome = .failed
        failed.attachments = [initial]
        let reading = try #require(ImportedPrintSetting.candidates(from: [initial]).first)
        failed.importedSettings = [reading.field: reading.source]
        let incomplete = PrintAttempt(modelID: model)
        let corpus = [actual, failed, incomplete].map(ComparisonColumn.init)
        let evidence = corpus.compactMap { $0.fields[.measurement(.duration)] }
        #expect(evidence.map(\.attemptID) == [actual.id, failed.id])
        #expect(evidence.map(\.basis) == [.measured, .slicerEstimate])
        #expect(corpus.compactMap { $0.fields[.measurement(.grams)] }.isEmpty)
        let citation = try #require(evidence.last?.source)
        #expect(citation.attachmentID == initial.id && citation.observationID == estimate.id)

        initial.report.observations[0].correction = "180"
        failed.attachments = [initial]
        let changed = ComparisonColumn(failed)
        #expect(changed.fields[.measurement(.duration)]?.basis == .unavailable)
        #expect(changed.estimates.first?.value == .number(3))
        #expect(changed.estimates.first?.source.isCorrection == true)
        failed.attachments = nil
        let removed = ComparisonColumn(failed)
        #expect(removed.fields[.measurement(.duration)]?.basis == .unavailable)
        #expect(removed.estimates.isEmpty)
    }

    private func file(_ format: OriginalFormat, _ observations: [MetadataObservation],
                      warnings: [ImportWarning] = []) -> PrintAttachment {
        var attachment = PrintAttachment(name: "synthetic", digest: String(repeating: "a", count: 64),
                                         byteCount: 1, report: .init(format, reader: "Fixture",
                                                                      observations: observations, warnings: warnings))
        attachment.confirmed = true
        return attachment
    }
}
