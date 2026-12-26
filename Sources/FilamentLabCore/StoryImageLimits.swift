package struct StoryImageLimits: Codable, Sendable {
    package let maxSide: Int
    package let maxPhotoBytes: Int
    package let maxPhotos: Int
    package let jpegQuality: Double

    package static let defaults = Self(maxSide: 1200, maxPhotoBytes: 524_288, maxPhotos: 6, jpegQuality: 0.82)

    package var isValid: Bool {
        (256...1600).contains(maxSide) && (32_768...1_048_576).contains(maxPhotoBytes) &&
            (1...6).contains(maxPhotos) && (0.5...0.92).contains(jpegQuality)
    }
}
