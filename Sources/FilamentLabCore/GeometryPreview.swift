import Foundation

package struct GeometryLimits: Codable, Sendable {
    package let inputBytes: Int
    package let jsonBytes: Int
    package let vertices: Int
    package let triangles: Int
    package let topologyTriangles: Int
    package let sceneNodes: Int
    package let faceVertices: Int
    package let seconds: Int

    package static let defaults = Self(inputBytes: 64 * 1024 * 1024, jsonBytes: 4 * 1024 * 1024,
                                      vertices: 1_500_000, triangles: 2_500_000, topologyTriangles: 350_000,
                                      sceneNodes: 4_096, faceVertices: 128, seconds: 30)

    var isValid: Bool {
        (1_024...96 * 1024 * 1024).contains(inputBytes) &&
            (1_024...min(inputBytes, 8 * 1024 * 1024)).contains(jsonBytes) &&
            (3...2_000_000).contains(vertices) && (1...3_000_000).contains(triangles) &&
            (1...min(500_000, triangles)).contains(topologyTriangles) &&
            (1...8_192).contains(sceneNodes) && (3...256).contains(faceVertices) && (1...60).contains(seconds)
    }
}

package enum GeometryError: Error, Equatable, Sendable {
    case unsupported, malformed, empty, limit, timedOut
}

extension OriginalFormat {
    package var canPreviewGeometry: Bool {
        self == .stl || self == .obj || self == .glb
    }
}

package enum GeometryUnit: String, CaseIterable, Identifiable, Sendable {
    case unspecified, millimeter, centimeter, meter, inch

    package var id: Self { self }

    package var millimeters: Double? {
        switch self {
        case .unspecified: nil
        case .millimeter: 1
        case .centimeter: 10
        case .meter: 1_000
        case .inch: 25.4
        }
    }
}

package struct GeometryReport: Sendable {
    package enum Issue: Hashable, Sendable {
        case openEdges, nonManifoldEdges, inconsistentWinding, degenerateFaces, multipleShells, unreliableVolume
    }

    package struct Topology: Sendable {
        package let openEdges: Int
        package let nonManifoldEdges: Int
        package let inconsistentEdges: Int
        package let shells: Int

        package init(openEdges: Int, nonManifoldEdges: Int, inconsistentEdges: Int, shells: Int) {
            self.openEdges = openEdges
            self.nonManifoldEdges = nonManifoldEdges
            self.inconsistentEdges = inconsistentEdges
            self.shells = shells
        }
    }

    package let dimensions: SIMD3<Double>
    package let vertexCount: Int
    package let triangleCount: Int
    package let degenerateFaces: Int
    package let sourceUnit: GeometryUnit
    package let topology: Topology?
    package let volume: Double?
    package let issues: Set<Issue>

    package init(dimensions: SIMD3<Double>, vertexCount: Int, triangleCount: Int, degenerateFaces: Int,
                 sourceUnit: GeometryUnit, topology: Topology?, volume: Double?, issues: Set<Issue>) {
        self.dimensions = dimensions
        self.vertexCount = vertexCount
        self.triangleCount = triangleCount
        self.degenerateFaces = degenerateFaces
        self.sourceUnit = sourceUnit
        self.topology = topology
        self.volume = volume
        self.issues = issues
    }
}

package struct GeometryPreview: Sendable {
    package let positions: [SIMD3<Float>]
    package let normals: [SIMD3<Float>]
    package let triangleIndices: [UInt32]
    package let report: GeometryReport

    package init(positions: [SIMD3<Float>], normals: [SIMD3<Float>], triangleIndices: [UInt32], report: GeometryReport) {
        self.positions = positions
        self.normals = normals
        self.triangleIndices = triangleIndices
        self.report = report
    }
}
