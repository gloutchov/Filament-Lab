import Foundation
import simd
import Testing
import FilamentLabCore
import FilamentLabImport
import FilamentLabStorage

struct GeometryTests {
    private static let box: [SIMD3<Float>] = [
        .init(0, 0, 0), .init(2, 0, 0), .init(2, 3, 0), .init(0, 3, 0),
        .init(0, 0, 4), .init(2, 0, 4), .init(2, 3, 4), .init(0, 3, 4)
    ]
    private static let faces = [
        [0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7],
        [0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5],
        [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7]
    ]

    @Test func stlVariantsHaveKnownDimensionsAndClosedVolume() throws {
        for data in [Self.stl(), Self.asciiSTL()] {
            let preview = try read(data, .stl)
            #expect(preview.report.dimensions == SIMD3(2, 3, 4))
            #expect(preview.report.vertexCount == 8)
            #expect(preview.report.triangleCount == 12)
            #expect(preview.report.sourceUnit == .unspecified)
            #expect(preview.report.issues.isEmpty)
            #expect(preview.report.topology?.shells == 1)
            #expect(abs((preview.report.volume ?? 0) - 24) < 1e-8)
            #expect(preview.positions.allSatisfy { abs($0.x) <= 0.5 && abs($0.y) <= 0.5 && abs($0.z) <= 0.5 })
            #expect(preview.normals.allSatisfy { abs(simd_length($0) - 1) < 0.001 })
        }
        #expect(throws: GeometryError.malformed) { try read(Self.stl().dropLast(), .stl) }
    }

    @Test func openInconsistentAndNonManifoldSurfacesWithholdVolume() throws {
        let open = try read(Self.stl(faces: Array(Self.faces.dropLast())), .stl).report
        #expect(open.topology?.openEdges == 3)
        #expect(open.issues.contains(.openEdges))
        #expect(open.volume == nil)

        var flipped = Self.faces
        flipped[0].swapAt(0, 1)
        let inconsistent = try read(Self.stl(faces: flipped), .stl).report
        #expect(inconsistent.topology?.inconsistentEdges == 3)
        #expect(inconsistent.volume == nil)

        let duplicate = try read(Self.stl(faces: Self.faces + [Self.faces[0]]), .stl).report
        #expect(duplicate.topology?.nonManifoldEdges == 3)
        #expect(duplicate.volume == nil)

        let degenerate = try read(Self.stl(faces: Self.faces + [[0, 0, 1]]), .stl).report
        #expect(degenerate.degenerateFaces == 1)
        #expect(degenerate.volume == nil)

        let shifted = Self.box.map { $0 + SIMD3(10, 0, 0) }
        let combined = try read(Self.stl(positions: Self.box + shifted,
                                         faces: Self.faces + Self.faces.map { $0.map { $0 + 8 } }), .stl).report
        #expect(combined.dimensions == SIMD3(12, 3, 4))
        #expect(combined.topology?.shells == 2)
        #expect(combined.volume == nil)
    }

    @Test func objSupportsConcaveFacesAndRelativeIndicesWithoutResolvingMaterials() throws {
        let input = """
        mtllib https://example.invalid/missing.mtl
        v 0 0 0
        v 3 0 0
        v 3 1 0
        v 1 1 0
        v 1 3 0
        v 0 3 0
        f -6 -5 -4 -3 -2 -1
        """
        let preview = try read(Data(input.utf8), .obj)
        #expect(preview.report.dimensions == SIMD3(3, 3, 0))
        #expect(preview.report.triangleCount == 4)
        #expect(preview.report.topology?.openEdges == 6)
        var area: Float = 0
        for index in stride(from: 0, to: preview.triangleIndices.count, by: 3) {
            let p = preview.positions[Int(preview.triangleIndices[index])]
            let q = preview.positions[Int(preview.triangleIndices[index + 1])]
            let r = preview.positions[Int(preview.triangleIndices[index + 2])]
            area += simd_length(simd_cross(q - p, r - p)) * 9 / 2
        }
        #expect(abs(area - 5) < 0.0001)
        #expect(throws: GeometryError.malformed) { try read(Data((input + "\nf 1 2 99").utf8), .obj) }
        #expect(throws: GeometryError.unsupported) { try read(Data((input + "\nsurf 1 2").utf8), .obj) }
    }

    @Test func glbUsesTheActiveSceneWithStridedPositionsAndWorldTransforms() throws {
        let preview = try read(Self.glb(), .glb)
        let report = preview.report
        #expect(report.sourceUnit == .meter)
        #expect(simd_length(report.dimensions - SIMD3(9, 4, 16)) < 1e-8)
        #expect(abs((report.volume ?? 0) - 576) < 1e-7)
        #expect(report.triangleCount == 12)
        #expect(report.issues.isEmpty)
        #expect(!preview.positions.contains { !$0.x.isFinite || !$0.y.isFinite || !$0.z.isFinite })
    }

    @Test func glbBlocksExternalBuffersAndInvalidRangesHierarchyAndNumbers() throws {
        #expect(throws: GeometryError.unsupported) { try read(Self.glb(external: true), .glb) }
        #expect(throws: GeometryError.malformed) { try read(Self.glb(badRange: true), .glb) }
        #expect(throws: GeometryError.malformed) { try read(Self.glb(badIndex: true), .glb) }
        #expect(throws: GeometryError.malformed) { try read(Self.glb(cycle: true), .glb) }
        var vertices = Self.box
        vertices[0].x = .nan
        #expect(throws: GeometryError.malformed) { try read(Self.stl(positions: vertices), .stl) }
        #expect(throws: GeometryError.unsupported) { try read(Data("G28\n".utf8), .gcode) }
    }

    @Test func oversizedTopologyKeepsThePreviewWhileHardLimitsAndCancellationStopWork() async throws {
        let configuration = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Configuration.defaults))
        var json = try #require(configuration as? [String: Any])
        var geometry = try #require(json["geometry"] as? [String: Any])
        geometry["topologyTriangles"] = 6
        json["geometry"] = geometry
        let config = Configuration.load(try JSONSerialization.data(withJSONObject: json))
        #expect(!config.usedFallback)
        let preview = try read(Self.stl(), .stl, limits: config.configuration.geometryLimits)
        #expect(preview.report.dimensions == SIMD3(2, 3, 4))
        #expect(preview.report.topology == nil)
        #expect(preview.report.volume == nil)
        #expect(preview.triangleIndices.count == 36)

        geometry["triangles"] = 10
        json["geometry"] = geometry
        let tighter = Configuration.load(try JSONSerialization.data(withJSONObject: json))
        #expect(throws: GeometryError.limit) { try read(Self.stl(), .stl, limits: tighter.configuration.geometryLimits) }
        #expect(throws: GeometryError.timedOut) {
            try GeometryDecoder.preview(Self.stl(), format: .stl, limits: .defaults, lineBytes: 64_000, deadline: .now)
        }
        let task = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return try GeometryDecoder.preview(Self.stl(), format: .stl, limits: .defaults, lineBytes: 64_000)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @MainActor
    @Test func previewReadsTheConfirmedOriginalWithoutChangingIt() async throws {
        let root = try ImportFixtures.temp()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try PrintStore(root: root, configuration: .defaults)
        let file = root.appendingPathComponent("Synthetic.stl")
        let bytes = Self.stl()
        try bytes.write(to: file)
        let prepared = try PreparedOriginal.prepare(file, staging: store.importStaging,
                                                    limits: Configuration.defaults.imports, remainingBytes: bytes.count)
        var draft = AttachmentDraft(prepared)
        draft.attachment.confirmed = true
        var model = PrintModel()
        model.title = "Modello sintetico"
        let attempt = PrintAttempt(modelID: model.id)
        try store.save(model: model, attempt: attempt, photos: [], attachments: [draft])
        let original = root.appendingPathComponent("originals").appendingPathComponent(draft.attachment.digest)
        let result = try await store.geometryPreview(attachmentID: draft.id, attemptID: attempt.id)
        #expect(result.report.dimensions == SIMD3(2, 3, 4))
        #expect(try Data(contentsOf: original) == bytes)
        #expect(try store.contents().attempts.first?.attachments == [draft.attachment])
        await #expect(throws: ArchiveError.invalidAttachment) {
            try await store.geometryPreview(attachmentID: draft.id, attemptID: UUID())
        }
        var changed = bytes
        changed[0] = 100
        try changed.write(to: original)
        await #expect(throws: ArchiveError.invalidAttachment) {
            try await store.geometryPreview(attachmentID: draft.id, attemptID: attempt.id)
        }
    }

    private func read(_ bytes: Data, _ format: OriginalFormat, limits: GeometryLimits = .defaults) throws -> GeometryPreview {
        try GeometryDecoder.preview(bytes, format: format, limits: limits, lineBytes: 64_000)
    }

    private static func stl(positions: [SIMD3<Float>] = box, faces: [[Int]] = faces) -> Data {
        var result = Data(repeating: 0, count: 80)
        append(UInt32(faces.count), to: &result)
        for face in faces {
            result.append(Data(repeating: 0, count: 12))
            for vertex in face {
                let p = positions[vertex]
                for value in [p.x, p.y, p.z] { append(value.bitPattern, to: &result) }
            }
            append(UInt16(0), to: &result)
        }
        return result
    }

    private static func asciiSTL() -> Data {
        let triangles = faces.map { face in
            let lines = face.map { id in
                let p = box[id]
                return "vertex \(p.x) \(p.y) \(p.z)"
            }.joined(separator: "\n")
            return "facet normal 0 0 0\nouter loop\n" + lines + "\nendloop\nendfacet"
        }
        return Data(("solid sample\n" + triangles.joined(separator: "\n") + "\nendsolid sample\n").utf8)
    }

    private static func glb(external: Bool = false, badRange: Bool = false,
                            badIndex: Bool = false, cycle: Bool = false) throws -> Data {
        var payload = Data()
        for vertex in box {
            for value in [vertex.x, vertex.y, vertex.z, 7] { append(value.bitPattern, to: &payload) }
        }
        let indexStart = payload.count
        for (index, vertex) in faces.flatMap({ $0 }).enumerated() {
            append(UInt16(badIndex && index == 0 ? 99 : vertex), to: &payload)
        }
        var buffer: [String: Any] = ["byteLength": payload.count]
        if external { buffer["uri"] = "https://example.invalid/geometry.bin" }
        let child: [String: Any] = [
            "mesh": 0, "rotation": [0.0, 0, sqrt(0.5), sqrt(0.5)], "scale": [-2, 3, 4],
            "children": cycle ? [0] : [],
        ]
        let json: [String: Any] = [
            "asset": ["version": "2.0"], "buffers": [buffer],
            "bufferViews": [
                ["buffer": 0, "byteLength": indexStart, "byteStride": 16],
                ["buffer": 0, "byteOffset": indexStart, "byteLength": payload.count - indexStart],
            ],
            "accessors": [
                ["bufferView": 0, "byteOffset": badRange ? 128 : 0, "componentType": 5126, "count": box.count, "type": "VEC3"],
                ["bufferView": 1, "componentType": 5123, "count": faces.count * 3, "type": "SCALAR"],
            ],
            "meshes": [["primitives": [["attributes": ["POSITION": 0], "indices": 1]]]],
            "nodes": [["translation": [100, 4, 50], "children": [1]], child, ["mesh": 0]],
            "scenes": [["nodes": [2]], ["nodes": [0]]],
            "scene": 1,
        ]
        var chunk = try JSONSerialization.data(withJSONObject: json)
        while chunk.count % 4 != 0 { chunk.append(32) }
        var result = Data()
        append(UInt32(0x4654_6c67), to: &result)
        append(UInt32(2), to: &result)
        append(UInt32(28 + chunk.count + payload.count), to: &result)
        append(UInt32(chunk.count), to: &result)
        append(UInt32(0x4e4f_534a), to: &result)
        result.append(chunk)
        append(UInt32(payload.count), to: &result)
        append(UInt32(0x004e_4942), to: &result)
        result.append(payload)
        return result
    }

    private static func append<T: FixedWidthInteger>(_ number: T, to data: inout Data) {
        withUnsafeBytes(of: number.littleEndian) { data.append(contentsOf: $0) }
    }
}
