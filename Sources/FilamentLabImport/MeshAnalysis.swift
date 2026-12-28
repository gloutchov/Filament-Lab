import simd
import FilamentLabCore

enum MeshAnalysis {
    static func preview(_ mesh: GeometryMesh, unit: GeometryUnit, input: MeshInput) throws -> GeometryPreview {
        guard let first = mesh.indices.first else { throw GeometryError.empty }
        var used = [Bool](repeating: false, count: mesh.positions.count)
        var minimum = mesh.positions[Int(first)]
        var maximum = minimum
        var vertexCount = 0
        for (index, id) in mesh.indices.enumerated() {
            try input.budget.check(index)
            let vertex = Int(id)
            guard !used[vertex] else { continue }
            used[vertex] = true
            vertexCount += 1
            minimum = simd_min(minimum, mesh.positions[vertex])
            maximum = simd_max(maximum, mesh.positions[vertex])
        }
        let dimensions = maximum - minimum
        let span = max(dimensions.x, dimensions.y, dimensions.z)
        guard span > 0 else { throw GeometryError.empty }
        let center = minimum + dimensions / 2

        var positions = [SIMD3<Float>](repeating: .zero, count: mesh.positions.count)
        var normals = positions
        for index in mesh.positions.indices where used[index] {
            try input.budget.check(index)
            positions[index] = SIMD3<Float>((mesh.positions[index] - center) / span)
        }

        let triangleCount = mesh.indices.count / 3
        var topology = triangleCount <= input.limits.topologyTriangles ? MeshTopology(vertexCount: mesh.positions.count,
                                                                                      faceCount: triangleCount) : nil
        var degenerate = 0
        var sum = CompensatedVolume()
        for face in 0..<triangleCount {
            try input.budget.check(face)
            let index = face * 3
            let a = Int(mesh.indices[index]), b = Int(mesh.indices[index + 1]), c = Int(mesh.indices[index + 2])
            let p = (mesh.positions[a] - center) / span
            let q = (mesh.positions[b] - center) / span
            let r = (mesh.positions[c] - center) / span
            let normal = simd_cross(q - p, r - p)
            guard simd_length_squared(normal) > 0 else {
                degenerate += 1
                continue
            }
            let weight = SIMD3<Float>(normal)
            normals[a] += weight
            normals[b] += weight
            normals[c] += weight
            if topology != nil {
                topology?.face(a, b, c, face: face, positions: mesh.positions)
                sum.add(simd_dot(p, simd_cross(q, r)) / 6)
            }
        }
        for index in normals.indices {
            try input.budget.check(index)
            let length = simd_length(normals[index])
            normals[index] = length > 0 ? normals[index] / length : SIMD3(0, 1, 0)
        }

        let checks = try topology?.report(budget: input.budget)
        var issues = Set<GeometryReport.Issue>()
        if degenerate > 0 { issues.insert(.degenerateFaces) }
        if let checks {
            if checks.openEdges > 0 { issues.insert(.openEdges) }
            if checks.nonManifoldEdges > 0 { issues.insert(.nonManifoldEdges) }
            if checks.inconsistentEdges > 0 { issues.insert(.inconsistentWinding) }
            if checks.shells > 1 { issues.insert(.multipleShells) }
        }
        var volume: Double?
        if checks?.shells == 1, issues.isEmpty {
            let estimate = abs(sum.value) * span * span * span
            let boxVolume = dimensions.x * dimensions.y * dimensions.z
            if abs(sum.value) > sum.absolute * 64 * Double.ulpOfOne, estimate > 0,
               estimate.isFinite, estimate <= boxVolume * (1 + 1e-8) {
                volume = estimate
            } else {
                issues.insert(.unreliableVolume)
            }
        }
        return GeometryPreview(positions: positions, normals: normals, triangleIndices: mesh.indices,
                               report: .init(dimensions: dimensions, vertexCount: vertexCount,
                                             triangleCount: triangleCount, degenerateFaces: degenerate,
                                             sourceUnit: unit, topology: checks, volume: volume, issues: issues))
    }
}

private struct CompensatedVolume {
    private(set) var value = 0.0
    private(set) var absolute = 0.0
    private var rounding = 0.0

    mutating func add(_ value: Double) {
        let term = value - rounding
        let next = self.value + term
        rounding = (next - self.value) - term
        self.value = next
        absolute += abs(value)
    }
}

private struct MeshTopology {
    private struct Edge {
        let face: Int
        let forward: Bool
        var occurrences: UInt8 = 1
        var inconsistent = false
    }

    private var byPosition: [SIMD3<Double>: UInt32] = [:]
    private var vertices: [UInt32]
    private var edges: [UInt64: Edge] = [:]
    private var parents: [Int]
    private var ranks: [UInt8]
    private var shells = 0

    init(vertexCount: Int, faceCount: Int) {
        vertices = Array(repeating: UInt32.max, count: vertexCount)
        parents = Array(0..<faceCount)
        ranks = Array(repeating: 0, count: faceCount)
    }

    mutating func face(_ a: Int, _ b: Int, _ c: Int, face: Int, positions: [SIMD3<Double>]) {
        let x = welded(a, position: positions[a]), y = welded(b, position: positions[b])
        let z = welded(c, position: positions[c])
        shells += 1
        addEdge(x, y, face: face)
        addEdge(y, z, face: face)
        addEdge(z, x, face: face)
    }

    func report(budget: GeometryBudget) throws -> GeometryReport.Topology {
        var open = 0, nonManifold = 0, inconsistent = 0
        for (index, edge) in edges.values.enumerated() {
            try budget.check(index)
            switch edge.occurrences {
            case 1: open += 1
            case 2: if edge.inconsistent { inconsistent += 1 }
            default: nonManifold += 1
            }
        }
        return .init(openEdges: open, nonManifoldEdges: nonManifold, inconsistentEdges: inconsistent, shells: shells)
    }

    private mutating func welded(_ index: Int, position: SIMD3<Double>) -> UInt32 {
        if vertices[index] == UInt32.max {
            let id = byPosition[position] ?? UInt32(byPosition.count)
            byPosition[position] = id
            vertices[index] = id
        }
        return vertices[index]
    }

    private mutating func addEdge(_ a: UInt32, _ b: UInt32, face: Int) {
        let forward = a < b
        let key = UInt64(min(a, b)) << 32 | UInt64(max(a, b))
        if var previous = edges[key] {
            previous.occurrences = min(3, previous.occurrences + 1)
            previous.inconsistent = previous.forward == forward
            edges[key] = previous
            union(face, previous.face)
        } else {
            edges[key] = Edge(face: face, forward: forward)
        }
    }

    private mutating func root(_ item: Int) -> Int {
        var node = item
        while parents[node] != node {
            parents[node] = parents[parents[node]]
            node = parents[node]
        }
        return node
    }

    private mutating func union(_ a: Int, _ b: Int) {
        var left = root(a), right = root(b)
        guard left != right else { return }
        if ranks[left] < ranks[right] { swap(&left, &right) }
        parents[right] = left
        if ranks[left] == ranks[right] { ranks[left] += 1 }
        shells -= 1
    }
}
