package struct StoryImageLimits: Codable, Sendable {
    package let maxSide: Int

    package static let defaults = Self(maxSide: 1200)
    package var isValid: Bool { (256...1600).contains(maxSide) }
}
