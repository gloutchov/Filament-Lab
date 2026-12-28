import Foundation
import simd
import FilamentLabCore

enum MeshReaders {
    static func stl(_ bytes: Data, input: MeshInput, lineBytes: Int) throws -> GeometryMesh {
        var mesh = GeometryMesh()
        var vertices: [SIMD3<Double>: UInt32] = [:]
        func face(_ points: [SIMD3<Double>]) throws {
            let ids = try points.map { point -> UInt32 in
                if let id = vertices[point] { return id }
                let id = try mesh.add(point, limits: input.limits)
                vertices[point] = id
                return id
            }
            try mesh.triangle(ids[0], ids[1], ids[2], limits: input.limits)
        }

        if bytes.count >= 84, bytes.count == 84 + 50 * bytes.u32(80) {
            let count = bytes.u32(80)
            guard count <= input.limits.triangles else { throw GeometryError.limit }
            mesh.indices.reserveCapacity(count * 3)
            for index in 0..<count {
                try input.budget.check(index)
                let offset = 84 + index * 50 + 12
                try face((0..<3).map { vertex in
                    let base = offset + vertex * 12
                    return try input.position(
                        Double(Float(bitPattern: UInt32(bytes.u32(base)))),
                        Double(Float(bitPattern: UInt32(bytes.u32(base + 4)))),
                        Double(Float(bitPattern: UInt32(bytes.u32(base + 8))))
                    )
                })
            }
        } else {
            try asciiSTL(bytes, input: input, lineBytes: lineBytes, face: face)
        }
        return mesh
    }

    private static func asciiSTL(_ bytes: Data, input: MeshInput, lineBytes: Int,
                                 face: ([SIMD3<Double>]) throws -> Void) throws {
        enum Phase { case outside, solid, facet, loop, endLoop }
        var phase = Phase.outside
        var points: [SIMD3<Double>] = []
        try input.textLines(bytes, lineBytes: lineBytes) { line in
            let terms = line.split(whereSeparator: \.isWhitespace)
            guard let keyword = terms.first?.lowercased() else { return }
            switch (phase, keyword) {
            case (.outside, "solid"): phase = .solid
            case (.solid, "endsolid"): phase = .outside
            case (.solid, "facet") where terms.count == 5 && terms[1].lowercased() == "normal":
                _ = try input.position(Array(terms[2...]))
                phase = .facet
            case (.facet, "outer") where terms.count == 2 && terms[1].lowercased() == "loop":
                points.removeAll(keepingCapacity: true)
                phase = .loop
            case (.loop, "vertex") where points.count < 3:
                points.append(try input.position(Array(terms.dropFirst())))
            case (.loop, "endloop") where terms.count == 1 && points.count == 3:
                phase = .endLoop
            case (.endLoop, "endfacet") where terms.count == 1:
                try face(points)
                phase = .solid
            default: throw GeometryError.malformed
            }
        }
        guard phase == .outside else { throw GeometryError.malformed }
    }

    static func obj(_ bytes: Data, input: MeshInput, lineBytes: Int) throws -> GeometryMesh {
        var mesh = GeometryMesh()
        var continued = ""
        try input.textLines(bytes, lineBytes: lineBytes) { line in
            let code = line.prefix(while: { $0 != "#" }).trimmingCharacters(in: .whitespacesAndNewlines)
            guard continued.utf8.count + code.utf8.count <= lineBytes else { throw GeometryError.limit }
            if code.hasSuffix("\\") {
                continued += code.dropLast() + " "
                return
            }
            let terms = (continued + code).split(whereSeparator: \.isWhitespace)
            continued = ""
            guard let keyword = terms.first else { return }
            switch keyword {
            case "v":
                guard [4, 5, 7, 8].contains(terms.count) else { throw GeometryError.malformed }
                if terms.count == 5, Double(terms[4]) != 1 { throw GeometryError.unsupported }
                if terms.count > 5 {
                    guard terms.dropFirst(4).allSatisfy({ Double($0)?.isFinite == true })
                    else { throw GeometryError.malformed }
                }
                _ = try mesh.add(input.position(Array(terms[1...3])), limits: input.limits)
            case "f":
                guard terms.count >= 4 else { throw GeometryError.malformed }
                guard terms.count - 1 <= input.limits.faceVertices else { throw GeometryError.limit }
                let ids = try terms.dropFirst().map { token -> UInt32 in
                    guard let number = Int(token.prefix(while: { $0 != "/" })), number != 0,
                          number >= -mesh.positions.count, number <= mesh.positions.count
                    else { throw GeometryError.malformed }
                    return UInt32(number > 0 ? number - 1 : mesh.positions.count + number)
                }
                if ids.count == 3 {
                    try mesh.triangle(ids[0], ids[1], ids[2], limits: input.limits)
                } else {
                    let faces = try PolygonTriangulation.triangulate(ids.map { mesh.positions[Int($0)] }, budget: input.budget)
                    for face in faces {
                        try mesh.triangle(ids[face.x], ids[face.y], ids[face.z], limits: input.limits)
                    }
                }
            case "surf", "curv", "curv2": throw GeometryError.unsupported
            default: break // Object groups, materials, texture coordinates and supplied normals are inert.
            }
        }
        guard continued.isEmpty else { throw GeometryError.malformed }
        return mesh
    }
}
