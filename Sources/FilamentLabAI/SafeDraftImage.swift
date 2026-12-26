import Foundation
import ImageIO
import UniformTypeIdentifiers
import FilamentLabCore

package struct SafeDraftImage: Sendable {
    package let id: String
    package let jpeg: Data
    var base64: String { jpeg.base64EncodedString() }

    package static func derive(id: String, original: Data, limits: StoryImageLimits) throws -> Self {
        guard id.hasPrefix("P"), Int(id.dropFirst()) != nil, limits.isValid,
              let source = CGImageSourceCreateWithData(original as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceThumbnailMaxPixelSize: limits.maxSide,
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary)
        else { throw DraftAIError.unsafeImage }
        let buffer = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw DraftAIError.unsafeImage }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: limits.jpegQuality,
                                                   kCGImagePropertyOrientation: 1] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw DraftAIError.unsafeImage }
        let jpeg = try pixelOnlyJPEG(buffer as Data)
        guard jpeg.count <= limits.maxPhotoBytes,
              let check = CGImageSourceCreateWithData(jpeg as CFData, nil),
              CGImageSourceGetCount(check) == 1, CGImageSourceGetStatus(check) == .statusComplete,
              let metadata = CGImageSourceCopyPropertiesAtIndex(check, 0, nil) as? [CFString: Any],
              metadata[kCGImagePropertyExifDictionary] == nil, metadata[kCGImagePropertyGPSDictionary] == nil,
              metadata[kCGImagePropertyIPTCDictionary] == nil, metadata[kCGImagePropertyTIFFDictionary] == nil
        else { throw DraftAIError.unsafeImage }
        return Self(id: id, jpeg: jpeg)
    }

    // Only the baseline image stream and structural markers survive recompression.
    // APP markers and comments can contain EXIF/GPS, XMP, IPTC and embedded thumbnails.
    private static func pixelOnlyJPEG(_ data: Data) throws -> Data {
        guard data.starts(with: [0xff, 0xd8]) else { throw DraftAIError.unsafeImage }
        var result = Data([0xff, 0xd8])
        var offset = 2
        while offset + 4 <= data.count {
            guard data[offset] == 0xff else { throw DraftAIError.unsafeImage }
            let marker = data[offset + 1]
            let length = Int(data[offset + 2]) * 256 + Int(data[offset + 3])
            let next = offset + length + 2
            guard length >= 2, next <= data.count else { throw DraftAIError.unsafeImage }
            switch marker {
            case 0xda:
                var cursor = next
                while cursor + 1 < data.count {
                    if data[cursor] != 0xff { cursor += 1; continue }
                    switch data[cursor + 1] {
                    case 0x00, 0xd0...0xd7: cursor += 2
                    case 0xff: cursor += 1
                    case 0xd9:
                        guard cursor + 2 == data.count else { throw DraftAIError.unsafeImage }
                        result.append(data[offset...])
                        return result
                    default: throw DraftAIError.unsafeImage
                    }
                }
                throw DraftAIError.unsafeImage
            case 0xe0...0xef, 0xfe: break
            case 0xc0, 0xc4, 0xdb, 0xdd: result.append(data[offset..<next])
            default: throw DraftAIError.unsafeImage
            }
            offset = next
        }
        throw DraftAIError.unsafeImage
    }
}
