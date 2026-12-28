import Foundation
import simd
import FilamentLabCore

enum GLBMeshReader {
    private struct Container {
        let json: Data
        let binary: Data

        init(_ data: Data, input: MeshInput) throws {
            guard data.count >= 20, data.u32(0) == 0x4654_6c67, data.u32(8) == data.count else {
                throw GeometryError.malformed
            }
            guard data.u32(4) == 2 else { throw GeometryError.unsupported }
            let jsonBytes = data.u32(12)
            guard jsonBytes > 0, jsonBytes % 4 == 0, jsonBytes <= data.count - 20, data.u32(16) == 0x4e4f_534a
            else { throw GeometryError.malformed }
            guard jsonBytes <= input.limits.jsonBytes else { throw GeometryError.limit }
            let start = data.startIndex
            self.json = data[(start + 20)..<(start + 20 + jsonBytes)]
            var offset = 20 + jsonBytes
            var binary: Data?
            var chunks = 0
            while offset < data.count {
                try input.budget.check()
                guard chunks < 32 else { throw GeometryError.limit }
                guard data.count - offset >= 8 else { throw GeometryError.malformed }
                let length = data.u32(offset)
                guard length % 4 == 0, length <= data.count - offset - 8 else { throw GeometryError.malformed }
                if data.u32(offset + 4) == 0x004e_4942 {
                    guard chunks == 0, binary == nil else { throw GeometryError.malformed }
                    binary = data[(start + offset + 8)..<(start + offset + 8 + length)]
                }
                offset += 8 + length
                chunks += 1
            }
            guard let binary else { throw GeometryError.unsupported }
            self.binary = binary
        }
    }

    private struct Document: Decodable {
        struct Asset: Decodable { let version: String; let minVersion: String? }
        struct Buffer: Decodable { let byteLength: Int; let uri: String? }
        struct View: Decodable { let buffer: Int; let byteOffset: Int?; let byteLength: Int; let byteStride: Int? }
        struct Accessor: Decodable {
            // Decoding an empty marker lets us recognize sparse data without interpreting it.
            struct Sparse: Decodable {}
            let bufferView: Int?
            let byteOffset: Int?
            let componentType: Int
            let count: Int
            let type: String
            let normalized: Bool?
            let sparse: Sparse?
        }
        struct Primitive: Decodable {
            let attributes: [String: Int]
            let indices: Int?
            let mode: Int?
            let targets: [[String: Int]]?
        }
        struct Mesh: Decodable { let primitives: [Primitive] }
        struct Node: Decodable {
            let mesh: Int?
            let children: [Int]?
            let matrix: [Double]?
            let translation: [Double]?
            let rotation: [Double]?
            let scale: [Double]?
            let skin: Int?
        }
        struct Scene: Decodable { let nodes: [Int]? }

        let asset: Asset
        let buffers: [Buffer]
        let bufferViews: [View]
        let accessors: [Accessor]
        let meshes: [Mesh]
        let nodes: [Node]
        let scenes: [Scene]?
        let scene: Int?
        let extensionsRequired: [String]?
    }

    private struct Elements {
        let offset: Int
        let stride: Int
        let count: Int
        let component: Int

        init(_ index: Int, document: Document, byteCount: Int, positions: Bool) throws {
            guard document.accessors.indices.contains(index) else { throw GeometryError.malformed }
            let accessor = document.accessors[index]
            guard accessor.sparse == nil, accessor.normalized != true,
                  let viewID = accessor.bufferView else { throw GeometryError.unsupported }
            guard document.bufferViews.indices.contains(viewID), accessor.count > 0 else {
                throw GeometryError.malformed
            }
            let view = document.bufferViews[viewID]
            guard view.buffer == 0 else { throw GeometryError.unsupported }
            let width: Int
            if positions {
                guard accessor.type == "VEC3", accessor.componentType == 5126 else {
                    throw GeometryError.unsupported
                }
                width = 4
            } else {
                guard accessor.type == "SCALAR", view.byteStride == nil else { throw GeometryError.malformed }
                switch accessor.componentType {
                case 5121: width = 1
                case 5123: width = 2
                case 5125: width = 4
                default: throw GeometryError.malformed
                }
            }
            let elementBytes = positions ? width * 3 : width
            let step = view.byteStride ?? elementBytes
            let base = view.byteOffset ?? 0
            let start = accessor.byteOffset ?? 0
            guard base >= 0, base <= byteCount, view.byteLength >= elementBytes,
                  view.byteLength <= byteCount - base, start >= 0, start <= view.byteLength - elementBytes,
                  base % width == 0, start % width == 0, step >= elementBytes, step <= 252, step % width == 0,
                  accessor.count - 1 <= (view.byteLength - start - elementBytes) / step
            else { throw GeometryError.malformed }
            offset = base + start
            stride = step
            count = accessor.count
            component = width
        }
    }

    static func read(_ bytes: Data, input: MeshInput) throws -> GeometryMesh {
        let container = try Container(bytes, input: input)
        let document: Document
        do {
            try BoundedJSON.checkDepth(container.json)
            document = try JSONDecoder().decode(Document.self, from: container.json)
        } catch ImportReadError.limit {
            throw GeometryError.limit
        } catch { throw GeometryError.malformed }
        guard document.asset.version == "2.0", document.asset.minVersion.map({ $0 == "2.0" }) != false,
              document.extensionsRequired?.isEmpty != false, let buffer = document.buffers.first, buffer.uri == nil
        else { throw GeometryError.unsupported }
        guard buffer.byteLength > 0, buffer.byteLength <= container.binary.count,
              container.binary.count - buffer.byteLength <= 3 else { throw GeometryError.malformed }
        guard document.nodes.count <= input.limits.sceneNodes else { throw GeometryError.limit }
        guard let scenes = document.scenes, !scenes.isEmpty else { throw GeometryError.unsupported }
        let sceneID = document.scene ?? 0
        guard scenes.indices.contains(sceneID) else { throw GeometryError.malformed }

        var children = Set<Int>()
        for node in document.nodes {
            for child in node.children ?? [] {
                guard document.nodes.indices.contains(child), children.insert(child).inserted else {
                    throw GeometryError.malformed
                }
            }
        }
        let roots = scenes[sceneID].nodes ?? []
        guard roots.allSatisfy({ document.nodes.indices.contains($0) && !children.contains($0) }) else {
            throw GeometryError.malformed
        }
        var pending = roots.reversed().map { ($0, matrix_identity_double4x4) }
        var visited = Set<Int>()
        var output = GeometryMesh()
        while let (id, parent) = pending.popLast() {
            try input.budget.check()
            guard visited.insert(id).inserted else { throw GeometryError.malformed }
            let node = document.nodes[id]
            let world = parent * (try transform(node))
            if let meshID = node.mesh {
                guard document.meshes.indices.contains(meshID) else { throw GeometryError.malformed }
                guard node.skin == nil else { throw GeometryError.unsupported }
                for primitive in document.meshes[meshID].primitives {
                    try append(primitive, world: world, document: document, data: container.binary,
                               byteCount: buffer.byteLength, input: input, mesh: &output)
                }
            }
            pending.append(contentsOf: (node.children ?? []).reversed().map { ($0, world) })
        }
        return output
    }

    private static func append(_ primitive: Document.Primitive, world: simd_double4x4, document: Document,
                               data: Data, byteCount: Int, input: MeshInput, mesh: inout GeometryMesh) throws {
        guard primitive.mode ?? 4 == 4, primitive.targets?.isEmpty != false,
              let positionID = primitive.attributes["POSITION"] else { throw GeometryError.unsupported }
        let vertices = try Elements(positionID, document: document, byteCount: byteCount, positions: true)
        let indices = try primitive.indices.map { try Elements($0, document: document, byteCount: byteCount, positions: false) }
        let count = indices?.count ?? vertices.count
        guard count >= 3, count % 3 == 0 else { throw GeometryError.malformed }
        guard vertices.count <= input.limits.vertices - mesh.positions.count,
              count / 3 <= input.limits.triangles - mesh.indices.count / 3 else { throw GeometryError.limit }
        let base = UInt32(mesh.positions.count)
        let reflected = simd_determinant(world) < 0
        mesh.positions.reserveCapacity(mesh.positions.count + vertices.count)
        mesh.indices.reserveCapacity(mesh.indices.count + count)
        try data.withUnsafeBytes { bytes in
            func float(_ offset: Int) -> Double {
                Double(Float(bitPattern: UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self))))
            }
            for index in 0..<vertices.count {
                try input.budget.check(index)
                let offset = vertices.offset + index * vertices.stride
                let point = world * SIMD4(float(offset), float(offset + 4), float(offset + 8), 1)
                _ = try mesh.add(input.position(point.x, point.y, point.z), limits: input.limits)
            }
            func vertex(_ index: Int) throws -> UInt32 {
                guard let indices else { return base + UInt32(index) }
                let at = indices.offset + index * indices.stride
                let value: UInt32
                switch indices.component {
                case 1: value = UInt32(bytes[at])
                case 2: value = UInt32(UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: at, as: UInt16.self)))
                default: value = UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: at, as: UInt32.self))
                }
                guard value < vertices.count else { throw GeometryError.malformed }
                return base + value
            }
            for face in 0..<(count / 3) {
                try input.budget.check(face)
                let index = face * 3
                let a = try vertex(index), b = try vertex(index + 1), c = try vertex(index + 2)
                try mesh.triangle(a, reflected ? c : b, reflected ? b : c, limits: input.limits)
            }
        }
    }

    private static func transform(_ node: Document.Node) throws -> simd_double4x4 {
        if let m = node.matrix {
            guard m.count == 16, m.allSatisfy(\.isFinite), node.translation == nil, node.rotation == nil,
                  node.scale == nil, m[3] == 0, m[7] == 0, m[11] == 0, m[15] == 1
            else { throw GeometryError.malformed }
            return simd_double4x4(SIMD4(m[0], m[1], m[2], m[3]), SIMD4(m[4], m[5], m[6], m[7]),
                                  SIMD4(m[8], m[9], m[10], m[11]), SIMD4(m[12], m[13], m[14], m[15]))
        }
        let t = node.translation ?? [0, 0, 0]
        let r = node.rotation ?? [0, 0, 0, 1]
        let s = node.scale ?? [1, 1, 1]
        guard t.count == 3, r.count == 4, s.count == 3,
              t.allSatisfy(\.isFinite), r.allSatisfy(\.isFinite), s.allSatisfy(\.isFinite)
        else { throw GeometryError.malformed }
        let vector = SIMD4(r[0], r[1], r[2], r[3])
        let length = simd_length(vector)
        guard abs(length - 1) <= 1e-4 else { throw GeometryError.malformed }
        let rotation = simd_double4x4(simd_quatd(vector: vector / length))
        return simd_double4x4(rotation.columns.0 * s[0], rotation.columns.1 * s[1],
                              rotation.columns.2 * s[2], SIMD4(t[0], t[1], t[2], 1))
    }
}
