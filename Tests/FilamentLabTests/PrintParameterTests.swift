import Foundation
import Testing
import FilamentLabCore

struct PrintParameterTests {
    @Test func curaPrefillsOnlyUnambiguousValuesWithProvenance() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try ImportFixtures.prepared(ImportFixtures.cura(), name: "synthetic.gcode", root: root)
        let choices = ImportedPrintSetting.candidates(from: [file.attachment])
        let fields = Dictionary(uniqueKeysWithValues: choices.map { ($0.field, $0) })
        #expect(fields[.measurement(.layer)]?.value == .number(0.2))
        #expect(fields[.measurement(.bed)]?.value == .number(50))
        #expect(fields[.measurement(.infill)]?.value == .number(18))
        #expect(fields[.supports]?.value == .flag(false))
        #expect(fields[.measurement(.duration)]?.value == .number(2))
        #expect(fields[.measurement(.duration)]?.source.kind == .estimate)
        #expect(fields[.measurement(.nozzle)] == nil)
        #expect(fields[.measurement(.speed)] == nil)
        #expect(fields[.measurement(.grams)] == nil)

        var attempt = PrintAttempt(modelID: UUID())
        var parameters = PrintParameterDraft(attempt: attempt, locale: Locale(identifier: "en_US"))
        parameters.updateAttachments(before: [], after: [file.attachment])
        try parameters.save(into: &attempt)
        let normalized = try attempt.normalized()
        let roundTrip = try PropertyListDecoder().decode(PrintAttempt.self, from: PropertyListEncoder().encode(normalized))
        #expect(roundTrip == normalized)
        #expect(roundTrip.importedSettings?[.measurement(.duration)]?.format == .gcode)
        #expect(roundTrip.importedSettings?[.measurement(.layer)]?.kind == .profile)
        attempt.durationMinutes = 3
        #expect(try attempt.normalized().importedSettings?[.measurement(.duration)] == nil)

        let incomplete = try ImportFixtures.prepared(ImportFixtures.cura(end: false), name: "truncated.gcode", root: root)
        #expect(ImportedPrintSetting.candidates(from: [incomplete.attachment]).isEmpty)

        let generic = try ImportFixtures.prepared(Data("M104 S205\nG1 X1 F1200\n".utf8),
                                                  name: "unsupported.gcode", root: root)
        #expect(generic.attachment.report.warnings.contains(.unsupportedVariant))
        #expect(ImportedPrintSetting.candidates(from: [generic.attachment]).isEmpty)
    }

    @Test func parameterFormFillsBlankValuesAndRequiresConfirmationForChanges() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try ImportFixtures.prepared(ImportFixtures.cura(), name: "synthetic.gcode", root: root)
        let attachments = [file.attachment]
        var attempt = PrintAttempt(modelID: UUID())
        var form = PrintParameterDraft(attempt: attempt, locale: Locale(identifier: "it_IT"))
        form.setMeasurement("0,31", for: .layer)
        form.setSupports(true)
        form.updateAttachments(before: [], after: attachments)
        #expect(form.measurement(.layer) == "0,31")
        #expect(form.supports == true)
        #expect(form.measurement(.duration) == "2")
        #expect(form.overwrites.map(\.field) == [.measurement(.layer), .supports])
        #expect(form.overwrites.first?.proposed == .number("0,2"))

        var cancelled = form
        cancelled.discardOverwrites()
        try cancelled.save(into: &attempt)
        #expect(attempt.layerHeightMM == 0.31 && attempt.supports == true)
        #expect(attempt.durationMinutes == 2)

        var stale = form
        stale.setMeasurement("0,4", for: .layer)
        stale.confirmOverwrites(attachments: attachments)
        #expect(stale.measurement(.layer) == "0,4")

        form.confirmOverwrites(attachments: attachments)
        try form.save(into: &attempt)
        #expect(attempt.layerHeightMM == 0.2 && attempt.supports == false)
        form.updateAttachments(before: attachments, after: [])
        #expect(form.measurement(.layer) == "0,31" && form.supports == true)
        #expect(form.measurement(.duration).isEmpty)
        #expect(form.sources.isEmpty)
    }

    @Test func crealityProfilePrefillsWhenGeometryRequiresAnExtension() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let bytes = try zipFixture(ImportFixtures.project(requiredExtensions: true))
        let file = try ImportFixtures.prepared(bytes, name: "extended-geometry.3mf", root: root)
        #expect(file.attachment.report.reader == "creality-3mf/1")
        #expect(file.attachment.report.warnings.contains(.unsupportedVariant))

        var attempt = PrintAttempt(modelID: UUID())
        var form = PrintParameterDraft(attempt: attempt, locale: Locale(identifier: "it_IT"))
        form.updateAttachments(before: [], after: [file.attachment])
        #expect(form.measurement(.layer) == "0,16")
        #expect(form.measurement(.infill) == "20")
        #expect(form.supports == false)
        #expect(form.measurement(.nozzle).isEmpty)
        #expect(form.measurement(.duration).isEmpty)
        try form.save(into: &attempt)
        #expect(try attempt.normalized().importedSettings?[.measurement(.layer)]?.kind == .profile)
    }

    @Test func crealityProfilesAndSinglePlateEstimatesUseOnlyComparableValues() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = ImportFixtures.project(sliced: true)
        let multiple = try ImportFixtures.prepared(zipFixture(original), name: "multiple.3mf", root: root)
        var sources = ImportedPrintSetting.candidates(from: [multiple.attachment])
        #expect(sources.contains { $0.field == .measurement(.layer) && $0.value == .number(0.16) })
        #expect(!sources.contains { [.measurement(.bed), .measurement(.nozzle), .measurement(.duration),
                                    .measurement(.grams)].contains($0.field) })

        var single = original.filter { $0.path != "Metadata/model_settings.config" }
        single.append(ZipPart("Metadata/model_settings.config", "<config><plate/></config>"))
        let sliced = try ImportFixtures.prepared(zipFixture(single), name: "single.3mf", root: root)
        sources = ImportedPrintSetting.candidates(from: [sliced.attachment])
        #expect(sources.contains { $0.field == .measurement(.duration) && $0.value == .number(3) })
        #expect(sources.contains { $0.field == .measurement(.grams) && $0.value == .number(2.1) })

        let gcode = try ImportFixtures.prepared(ImportFixtures.cura(), name: "other.gcode", root: root)
        sources = ImportedPrintSetting.candidates(from: [sliced.attachment, gcode.attachment])
        #expect(!sources.contains { $0.field == .measurement(.layer) || $0.field == .measurement(.duration) })
        #expect(sources.contains { $0.field == .supports && $0.value == .flag(false) })
    }
}
