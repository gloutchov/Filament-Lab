import Foundation
import ImageIO
import UniformTypeIdentifiers
import FilamentLabCore

enum BlogImage {
    static func jpeg(_ bytes: Data, limits: BlogLimits) throws -> Data {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) == 1,
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceThumbnailMaxPixelSize: limits.imageSide,
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let canvas = CGContext(data: nil, width: thumbnail.width, height: thumbnail.height,
                                     bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                     bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw BlogError.photo }

        let bounds = CGRect(x: 0, y: 0, width: thumbnail.width, height: thumbnail.height)
        canvas.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        canvas.fill(bounds)
        canvas.draw(thumbnail, in: bounds)
        let output = NSMutableData()
        guard let pixels = canvas.makeImage(),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw BlogError.photo }
        CGImageDestinationAddImage(destination, pixels, [
            kCGImageDestinationLossyCompressionQuality: limits.imageQuality
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length <= limits.imageBytes else { throw BlogError.photo }
        let result = try removeApplicationSegments(output as Data)
        guard verifiesMetadata(result) else { throw BlogError.photo }
        return result
    }

    private static func verifiesMetadata(_ bytes: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              CGImageSourceGetCount(source) == 1, CGImageSourceCreateImageAtIndex(source, 0, nil) != nil,
              (properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1 else { return false }
        let privateKeys = [kCGImagePropertyExifDictionary, kCGImagePropertyExifAuxDictionary,
                           kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary, kCGImagePropertyTIFFDictionary,
                           kCGImagePropertyMakerAppleDictionary]
        return privateKeys.allSatisfy { properties[$0] == nil }
    }

    private static func removeApplicationSegments(_ bytes: Data) throws -> Data {
        guard bytes.starts(with: [0xff, 0xd8]) else { throw BlogError.photo }
        var result = Data([0xff, 0xd8])
        var index = 2
        while index + 4 <= bytes.count {
            guard bytes[index] == 0xff else { throw BlogError.photo }
            let marker = bytes[index + 1]
            let length = Int(bytes[index + 2]) * 256 + Int(bytes[index + 3])
            let start = index + 4
            let end = index + length + 2
            guard length >= 2, end <= bytes.count else { throw BlogError.photo }
            switch marker {
            case 0xda:
                // The raster encoder produces a single baseline scan. Its stream can contain
                // stuffed FF bytes and restart markers, followed by EOI and no trailing data.
                try checkScan(bytes, at: end)
                result.append(bytes[index...])
                return result
            case 0xe0:
                guard end - start == 14, bytes[start..<start + 5].elementsEqual([74, 70, 73, 70, 0]),
                      bytes[end - 2] == 0, bytes[end - 1] == 0 else { throw BlogError.photo }
                result.append(bytes[index..<end])
            case 0xe1...0xef, 0xfe: break
            case 0xc0, 0xc4, 0xdb, 0xdd: result.append(bytes[index..<end])
            default: throw BlogError.photo
            }
            index = end
        }
        throw BlogError.photo
    }

    private static func checkScan(_ bytes: Data, at start: Int) throws {
        var index = start
        while index + 1 < bytes.count {
            if bytes[index] != 0xff {
                index += 1
                continue
            }
            switch bytes[index + 1] {
            case 0x00, 0xd0...0xd7: index += 2
            case 0xff: index += 1
            case 0xd9 where index + 2 == bytes.count: return
            default: throw BlogError.photo
            }
        }
        throw BlogError.photo
    }
}
