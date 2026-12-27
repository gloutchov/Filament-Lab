import Foundation

package struct BlogLimits: Codable, Sendable {
    package let articles: Int
    package let imageSide: Int
    package let imageQuality: Double
    package let imageBytes: Int
    package let editionBytes: Int
    package let assets: Int
    package let networkSeconds: Int

    static let defaults = Self(articles: 12, imageSide: 1440, imageQuality: 0.82,
                               imageBytes: 2_097_152, editionBytes: 64 * 1024 * 1024, assets: 120,
                               networkSeconds: 30)

    var isValid: Bool {
        (1...30).contains(articles) && (320...2048).contains(imageSide) && (0.5...0.95).contains(imageQuality)
            && (131_072...4_194_304).contains(imageBytes) && (imageBytes...96 * 1024 * 1024).contains(editionBytes)
            && (4...260).contains(assets) && (5...60).contains(networkSeconds)
    }
}
