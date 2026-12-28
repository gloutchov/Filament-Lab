import Foundation
import simd
import FilamentLabCore

package enum GeometryDecoder {
    package static func preview(_ bytes: Data, format: OriginalFormat, limits: GeometryLimits,
                                lineBytes: Int, deadline: ContinuousClock.Instant? = nil) throws -> GeometryPreview {
        guard format.canPreviewGeometry else { throw GeometryError.unsupported }
        guard !bytes.isEmpty else { throw GeometryError.empty }
        guard bytes.count <= limits.inputBytes else { throw GeometryError.limit }
        let budget = GeometryBudget(deadline: deadline ?? .now.advanced(by: .seconds(limits.seconds)))
        try budget.check()
        let input = MeshInput(limits: limits, budget: budget)
        let mesh: GeometryMesh
        switch format {
        case .stl: mesh = try MeshReaders.stl(bytes, input: input, lineBytes: lineBytes)
        case .obj: mesh = try MeshReaders.obj(bytes, input: input, lineBytes: lineBytes)
        case .glb: mesh = try GLBMeshReader.read(bytes, input: input)
        default: throw GeometryError.unsupported
        }
        return try MeshAnalysis.preview(mesh, unit: format == .glb ? .meter : .unspecified, input: input)
    }
}

struct GeometryBudget {
    let deadline: ContinuousClock.Instant

    func check() throws {
        try Task.checkCancellation()
        if .now >= deadline { throw GeometryError.timedOut }
    }

    func check(_ position: Int) throws {
        if position & 4_095 == 0 { try check() }
    }
}

struct MeshInput {
    let limits: GeometryLimits
    let budget: GeometryBudget

    func position(_ x: Double, _ y: Double, _ z: Double) throws -> SIMD3<Double> {
        // This bound keeps magnitudes, cross products and unit conversions representable.
        guard [x, y, z].allSatisfy({ $0.isFinite && abs($0) <= 1e12 }) else {
            throw GeometryError.malformed
        }
        return SIMD3(x, y, z)
    }

    func position(_ tokens: [Substring]) throws -> SIMD3<Double> {
        guard tokens.count == 3, let x = Double(tokens[0]), let y = Double(tokens[1]),
              let z = Double(tokens[2]) else { throw GeometryError.malformed }
        return try position(x, y, z)
    }

    func textLines(_ data: Data, lineBytes: Int, visit: (String) throws -> Void) throws {
        try data.withUnsafeBytes { bytes in
            var start = 0
            for index in bytes.indices {
                try budget.check(index)
                guard index - start <= lineBytes else { throw GeometryError.limit }
                if bytes[index] == 10 {
                    guard let text = String(bytes: bytes[start..<index], encoding: .utf8) else {
                        throw GeometryError.malformed
                    }
                    try visit(text)
                    start = index + 1
                }
            }
            if start < bytes.count {
                guard let text = String(bytes: bytes[start...], encoding: .utf8) else {
                    throw GeometryError.malformed
                }
                try visit(text)
            }
        }
    }
}

struct GeometryMesh {
    var positions: [SIMD3<Double>] = []
    var indices: [UInt32] = []

    mutating func add(_ point: SIMD3<Double>, limits: GeometryLimits) throws -> UInt32 {
        guard positions.count < limits.vertices else { throw GeometryError.limit }
        let index = UInt32(positions.count)
        positions.append(point)
        return index
    }

    mutating func triangle(_ a: UInt32, _ b: UInt32, _ c: UInt32, limits: GeometryLimits) throws {
        guard indices.count / 3 < limits.triangles else { throw GeometryError.limit }
        indices.append(a)
        indices.append(b)
        indices.append(c)
    }
}
