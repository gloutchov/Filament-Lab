package struct DraftLength: Codable, Equatable, Sendable {
    package let minimum: Int
    package let maximum: Int
    package let initial: Int

    package static let defaults = Self(minimum: 100, maximum: 600, initial: 100)

    package var range: ClosedRange<Int> { minimum...maximum }
    package var isValid: Bool { 1 <= minimum && minimum <= initial && initial <= maximum && maximum <= 1_000 }

    package func bounded(_ words: Int) -> Int { min(max(words, minimum), maximum) }
}
