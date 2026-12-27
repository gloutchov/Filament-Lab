import Foundation

package struct BlogLimits: Codable, Sendable {
    package let articles: Int
    package let imageSide: Int
    package let imageQuality: Double
    package let imageBytes: Int
    private let configuredCoverSide: Int?
    private let configuredCoverBytes: Int?
    package var coverSide: Int { configuredCoverSide ?? min(720, imageSide) }
    package var coverBytes: Int { configuredCoverBytes ?? min(80 * 1024, imageBytes) }

    private enum CodingKeys: String, CodingKey {
        case articles, imageSide, imageQuality, imageBytes, editionBytes, assets, networkSeconds
        case configuredCoverSide = "coverSide"
        case configuredCoverBytes = "coverBytes"
    }
    package let editionBytes: Int
    package let assets: Int
    package let networkSeconds: Int

    static let defaults = Self(articles: 30, imageSide: 1200, imageQuality: 0.76,
                               imageBytes: 256 * 1024, configuredCoverSide: 720, configuredCoverBytes: 80 * 1024, editionBytes: 64 * 1024 * 1024, assets: 260,
                               networkSeconds: 30)

    var isValid: Bool {
        (1...30).contains(articles) && (320...2048).contains(imageSide) && (0.5...0.95).contains(imageQuality)
            && (65_536...4_194_304).contains(imageBytes) && (imageBytes...96 * 1024 * 1024).contains(editionBytes)
            && (320...imageSide).contains(coverSide) && (16_384...imageBytes).contains(coverBytes)
            && (4...260).contains(assets) && (5...60).contains(networkSeconds)
    }
}
