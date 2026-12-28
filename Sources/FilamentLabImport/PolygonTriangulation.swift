import simd
import FilamentLabCore

enum PolygonTriangulation {
    static func triangulate(_ points: [SIMD3<Double>], budget: GeometryBudget) throws -> [SIMD3<Int>] {
        let shifted = points.map { $0 - points[0] }
        let extent = shifted.map { max(abs($0.x), abs($0.y), abs($0.z)) }.max() ?? 0
        guard extent > 0 else { throw GeometryError.malformed }
        let normalized = shifted.map { $0 / extent }
        let normal = normalized.indices.reduce(into: SIMD3<Double>.zero) { sum, index in
            sum += simd_cross(normalized[index], normalized[(index + 1) % normalized.count])
        }
        let magnitude = simd_length(normal)
        guard magnitude > 1e-12 else { throw GeometryError.malformed }
        let direction = normal / magnitude
        guard normalized.allSatisfy({ abs(simd_dot(direction, $0)) <= 1e-6 }) else {
            throw GeometryError.unsupported
        }
        let axis = abs(direction)
        let polygon: [SIMD2<Double>]
        let counterclockwise: Bool
        if axis.x >= max(axis.y, axis.z) {
            polygon = normalized.map { SIMD2($0.y, $0.z) }
            counterclockwise = direction.x > 0
        } else if axis.y >= axis.z {
            polygon = normalized.map { SIMD2($0.z, $0.x) }
            counterclockwise = direction.y > 0
        } else {
            polygon = normalized.map { SIMD2($0.x, $0.y) }
            counterclockwise = direction.z > 0
        }

        guard Set(polygon).count == polygon.count else { throw GeometryError.malformed }
        for i in polygon.indices {
            try budget.check()
            let next = (i + 1) % polygon.count
            for j in (i + 1)..<polygon.count {
                let other = (j + 1) % polygon.count
                if next != j, i != other, intersects(polygon[i], polygon[next], polygon[j], polygon[other]) {
                    throw GeometryError.malformed
                }
            }
        }
        let winding = counterclockwise ? 1.0 : -1.0
        var remaining = Array(polygon.indices)
        var triangles: [SIMD3<Int>] = []
        while remaining.count > 3 {
            try budget.check()
            guard let ear = remaining.indices.first(where: { cursor in
                let a = remaining[(cursor + remaining.count - 1) % remaining.count]
                let b = remaining[cursor]
                let c = remaining[(cursor + 1) % remaining.count]
                guard winding * turn(polygon[a], polygon[b], polygon[c]) > 1e-12 else { return false }
                return !remaining.contains { other in
                    guard other != a, other != b, other != c else { return false }
                    let p = polygon[other]
                    return winding * turn(polygon[a], polygon[b], p) >= -1e-12 &&
                        winding * turn(polygon[b], polygon[c], p) >= -1e-12 &&
                        winding * turn(polygon[c], polygon[a], p) >= -1e-12
                }
            }) else { throw GeometryError.malformed }
            triangles.append(SIMD3(remaining[(ear + remaining.count - 1) % remaining.count],
                                   remaining[ear], remaining[(ear + 1) % remaining.count]))
            remaining.remove(at: ear)
        }
        triangles.append(SIMD3(remaining[0], remaining[1], remaining[2]))
        return triangles
    }

    private static func intersects(_ a: SIMD2<Double>, _ b: SIMD2<Double>,
                                   _ c: SIMD2<Double>, _ d: SIMD2<Double>) -> Bool {
        guard max(a.x, b.x) >= min(c.x, d.x), max(c.x, d.x) >= min(a.x, b.x),
              max(a.y, b.y) >= min(c.y, d.y), max(c.y, d.y) >= min(a.y, b.y)
        else { return false }
        let x = turn(a, b, c), y = turn(a, b, d), z = turn(c, d, a), w = turn(c, d, b)
        return min(x, y) <= 1e-12 && max(x, y) >= -1e-12 && min(z, w) <= 1e-12 && max(z, w) >= -1e-12
    }

    private static func turn(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>) -> Double {
        let u = b - a, v = c - a
        return u.x * v.y - u.y * v.x
    }
}
