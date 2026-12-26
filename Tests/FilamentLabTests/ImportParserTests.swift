import Foundation
import Testing
import FilamentLabCore
import FilamentLabImport

@Suite("Synthetic print formats")
struct ImportParserTests {
    @Test func binarySTLAndGLBSniffBytesBeforeExtension() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let stl = try ImportFixtures.prepared(ImportFixtures.binarySTL(), name: "test.dat", root: root)
        #expect(stl.attachment.report.format == .stl)
        #expect(stl.attachment.report.observations.first?.value == "1")
        let partial = try ImportFixtures.prepared(ImportFixtures.binarySTL().dropLast(), name: "partial.stl", root: root)
        #expect(partial.attachment.report.warnings.contains(.truncated))
        let glb = try ImportFixtures.prepared(ImportFixtures.glb(), name: "scene.fixture", root: root).attachment.report
        #expect(glb.format == .glb && glb.warnings == [.externalReference])
        #expect(glb.observations.first(where: { $0.field == .meshCount })?.value == "1")
        let older = try ImportFixtures.prepared(ImportFixtures.glb(version: 1), name: "older.glb", root: root)
        #expect(older.attachment.report.warnings == [.unsupportedVariant])
    }

    @Test func objAndJpegKeepStatsOnly() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let obj = Data("mtllib absent.mtl\nv 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n".utf8)
        let report = try ImportFixtures.prepared(obj, name: "synthetic.mesh", root: root).attachment.report
        #expect(report.format == .obj && report.warnings == [.externalReference])
        #expect(report.observations.first(where: { $0.field == .vertices })?.value == "3")
        #expect(report.observations.first(where: { $0.field == .faces })?.value == "1")
        let image = try ImportFixtures.prepared(ImportFixtures.jpeg(), name: "synthetic.jpg", root: root).attachment
        #expect(image.role == .photograph)
        #expect(Set(image.report.observations.map(\.field)) == [.width, .height, .orientation])
        #expect(image.report.observations.first(where: { $0.field == .width })?.value == "9")
    }

    @Test func curaKeepsEstimatesSetpointsAndProfileSeparate() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let report = try ImportFixtures.prepared(ImportFixtures.cura(), name: "synthetic.gcode", root: root).attachment.report
        #expect(report.format == .gcode)
        #expect(report.warnings.isEmpty)
        let fields = report.observations
        #expect(fields.contains { $0.field == .duration && $0.value == "120" && $0.kind == .estimate && $0.unit == "s" })
        #expect(fields.contains { $0.field == .filamentLength && $0.value == "0.5" && $0.kind == .estimate })
        #expect(fields.contains { $0.field == .nozzle && $0.value == "210" && $0.scope == "print" })
        #expect(fields.contains { $0.field == .nozzle && $0.value == "0" && $0.scope == "off" })
        #expect(fields.contains { $0.field == .infill && $0.value == "18" && $0.kind == .profile && $0.scope == "T0" })
        #expect(fields.contains { $0.field == .support && $0.value == "false" })
        #expect(!fields.contains { $0.field == .printer })
        #expect(ObservationConflict.find(in: [report]).contains { $0.field == .nozzle && $0.scope == "start" })
        let partial = try ImportFixtures.prepared(ImportFixtures.cura(end: false), name: "partial.gcode", root: root)
        #expect(partial.attachment.report.warnings.contains(.truncated))
        #expect(partial.attachment.report.observations.contains { $0.field == .duration })
    }

    @Test func openAndSlicedThreeMF() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let project = try zipFixture(ImportFixtures.project(), deflated: true)
        let saved = try ImportFixtures.prepared(project, name: "sample.3mf", root: root).attachment
        let fields = saved.report.observations
        #expect(saved.role == .project)
        #expect(saved.report.warnings == [.missingPrintData])
        #expect(!fields.contains { [.duration, .filamentWeight, .filamentLength].contains($0.field) })
        #expect(fields.contains { $0.field == .printer && $0.value == "Synthetic KE" && $0.kind == .profile })
        #expect(fields.contains { $0.field == .nozzle && $0.value == "235" && $0.scope == "slot 2" })
        #expect(fields.contains { $0.field == .bed && $0.value == "45" && $0.scope == "slot 1" })
        #expect(fields.contains { $0.field == .support && $0.value == "false" })
        #expect(fields.contains { $0.field == .plates && $0.value == "2" })

        let core = try zipFixture(ImportFixtures.project(creality: false))
        let generic = try ImportFixtures.prepared(core, name: "generic.data", root: root).attachment.report
        #expect(generic.format == .threeMF && generic.reader == "opc-3mf/1")
        #expect(generic.observations.contains { $0.field == .unit && $0.value == "millimeter" })
        let sliced = try zipFixture(ImportFixtures.project(sliced: true))
        let output = try ImportFixtures.prepared(sliced, name: "sliced.3mf", root: root).attachment.report
        #expect(output.observations.contains { $0.field == .duration && $0.kind == .estimate && $0.scope == "plate 1" })
        #expect(output.observations.contains { $0.field == .filamentWeight && $0.kind == .estimate })
        #expect(output.observations.contains { $0.field == .embeddedInstructions })
    }

    @Test func rejectsInvalidZIPPathsCRCAndBudgets() throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let standard = ImportFixtures.project()
        var invalidCRC = standard
        invalidCRC[1].corrupt = true
        var link = ZipPart("external.bin", "unresolved")
        link.external = 0xA0000000
        let cases = [
            invalidCRC,
            ImportFixtures.project(target: "../outside.model"),
            ImportFixtures.project(dtd: true),
            standard + [ZipPart("3D/3DMODEL.MODEL", "duplicate")],
            standard + [ZipPart("../outside.fixture", "outside")],
            standard + [link]
        ]
        for (index, entries) in cases.enumerated() {
            let item = try ImportFixtures.prepared(zipFixture(entries), name: "invalid-\(index).3mf", root: root)
            #expect(item.attachment.report.warnings.contains(.damagedArchive))
            #expect(item.attachment.role == .opaque)
            #expect(item.attachment.report.observations.isEmpty)
        }
        var limited = ImportLimits()
        limited.zipEntries = 2
        let item = try ImportFixtures.prepared(zipFixture(standard), name: "budget.3mf", root: root, limits: limited)
        #expect(item.attachment.report.warnings.contains(.limitExceeded))
        #expect(throws: ArchiveError.tooLarge) {
            _ = try ImportFixtures.prepared(Data([1, 2, 3]), name: "too-big.bin", root: root, remaining: 2)
        }
        let unknown = try ImportFixtures.prepared(Data([1, 2, 3]), name: "unknown.fixture", root: root)
        #expect(unknown.attachment.report.requiresOpaqueConfirmation)
    }
}
