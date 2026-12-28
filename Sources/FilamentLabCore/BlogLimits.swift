import Foundation

package struct BlogLimits: Codable, Sendable {
    package let imageSide: Int
    package let imageQuality: Double
    package let imageBytes: Int
    private let configuredCoverSide: Int?
    private let configuredCoverBytes: Int?
    private let configuredDiskReserveBytes: Int?
    package var coverSide: Int { configuredCoverSide ?? min(720, imageSide) }
    package var coverBytes: Int { configuredCoverBytes ?? min(80 * 1024, imageBytes) }

    private enum CodingKeys: String, CodingKey {
        case imageSide, imageQuality, imageBytes, networkSeconds
        case configuredCoverSide = "coverSide"
        case configuredCoverBytes = "coverBytes"
        case configuredDiskReserveBytes = "diskReserveBytes"
    }
    package var diskReserveBytes: Int { configuredDiskReserveBytes ?? 64 * 1024 * 1024 }
    package let networkSeconds: Int

    static let defaults = Self(imageSide: 1200, imageQuality: 0.76, imageBytes: 256 * 1024,
                               configuredCoverSide: 720, configuredCoverBytes: 80 * 1024,
                               configuredDiskReserveBytes: nil, networkSeconds: 30)

    var isValid: Bool {
        (320...2048).contains(imageSide) && (0.5...0.95).contains(imageQuality)
            && (65_536...4_194_304).contains(imageBytes) && diskReserveBytes >= 0
            && (320...imageSide).contains(coverSide) && (16_384...imageBytes).contains(coverBytes)
            && (5...60).contains(networkSeconds)
    }
}
