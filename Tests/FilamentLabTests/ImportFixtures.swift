import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import zlib
import Testing
import FilamentLabCore
import FilamentLabImport

enum ImportFixtures {
    static func temp() throws -> URL {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("FilamentImport-\(UUID())")
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        return path
    }

    static func prepared(_ data: Data, name: String, root: URL, limits: ImportLimits = .init(),
                         remaining: Int? = nil, staging: URL? = nil, modifiedAt: Date? = nil) throws -> PreparedOriginal {
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        if let modifiedAt { try FileManager.default.setAttributes([.modificationDate: modifiedAt], ofItemAtPath: url.path) }
        return try PreparedOriginal.prepare(url, staging: staging ?? root, limits: limits,
                                            remainingBytes: remaining ?? limits.batchBytes)
    }

    static func binarySTL() -> Data {
        var data = Data("solid synthetic".utf8)
        data += Data(repeating: 0, count: 80 - data.count)
        data.le32(1)
        data += Data(repeating: 0, count: 50)
        return data
    }

    static func glb(version: UInt32 = 2) -> Data {
        var json = Data(#"{"asset":{"version":"2.0"},"meshes":[{}],"nodes":[],"scenes":[{}],"buffers":[{"uri":"ignored.bin"}]}"#.utf8)
        while json.count % 4 != 0 { json.append(32) }
        var result = Data("glTF".utf8)
        result.le32(version)
        result.le32(UInt32(20 + json.count))
        result.le32(UInt32(json.count))
        result.le32(0x4e4f534a)
        return result + json
    }

    static func jpeg() throws -> Data {
        let result = NSMutableData()
        let context = try #require(CGContext(data: nil, width: 9, height: 7, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.6, green: 0.3, blue: 0.2, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 9, height: 7))
        let image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 1.0, kCGImagePropertyGPSLongitude: 1.0]
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return result as Data
    }

    static func cura(end: Bool = true, printer: String = "Unknown", material: String? = nil) throws -> Data {
        let filament = material.map { "material_type = \($0)\nmaterial_color = #AABBCC\n" } ?? ""
        let settings = try JSONSerialization.data(withJSONObject: [
            "global_quality": "[values]\\nsupport_enable = False\\ninfill_pattern = grid\\n",
            "extruder_quality": ["[values]\ninfill_sparse_density = 18\n" + filament]
        ], options: [.sortedKeys])
        let pieces = stride(from: 0, to: settings.count, by: 31).map {
            ";SETTING_3 " + String(decoding: settings[$0..<min($0 + 31, settings.count)], as: UTF8.self)
        }.joined(separator: "\n")
        let code = """
        ;Generated with Cura_SteamEngine 5.10.0
        ;FLAVOR:Marlin
        ;TIME:120
        ;Filament used: 0.5m
        ;Layer height: 0.2
        ;TARGET_MACHINE.NAME:\(printer)
        ;LAYER_COUNT:4
        ;MINX:-2
        M104 S195
        M109 S200
        M140 S50
        G21
        G1 X2 F1500
        ;LAYER:0
        M104 S210
        G1 X3 F900
        M104 S0
        """
        return Data((code + "\n" + (end ? ";End of Gcode\n" : "") + pieces + "\n").utf8)
    }

    static func project(creality: Bool = true, sliced: Bool = false,
                        target: String = "/3D/3dmodel.model", dtd: Bool = false,
                        requiredExtensions: Bool = false) -> [ZipPart] {
        let branding = creality ? #"<metadata name="Application">Creality Print 7.3.0</metadata>"# : ""
        let declaration = dtd ? "<!DOCTYPE model []>" : ""
        let extensions = requiredExtensions ? #" xmlns:extra="urn:synthetic:geometry" requiredextensions="extra""# : ""
        var parts = [
            ZipPart("[Content_Types].xml",
                    #"<Types><Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/></Types>"#),
            ZipPart("_rels/.rels",
                    #"<Relationships><Relationship Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel" Target="\#(target)"/></Relationships>"#),
            ZipPart("3D/3dmodel.model",
                    declaration + #"<model xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" unit="millimeter"\#(extensions)>\#(branding)<resources><object id="1"><components><component objectid="2"/></components></object></resources><build><item objectid="1"/></build></model>"#)
        ]
        if creality {
            parts += [
                ZipPart("Metadata/project_settings.config",
                        ##"{"printer_model":"Synthetic KE","layer_height":"0.16","sparse_infill_density":"20%","enable_support":"0","support_type":"normal","filament_type":["PLA","PETG"],"filament_colour":["#AABBCC","#334455"],"nozzle_temperature":["215","235"],"nozzle_diameter":["0.4"],"curr_bed_type":"High Temp Plate","hot_plate_temp":["45","65"]}"##),
                ZipPart("Metadata/model_settings.config", "<config><plate/><plate/></config>"),
                ZipPart("Metadata/slice_info.config", sliced
                        ? #"<config><plate><metadata key="prediction" value="180"/><metadata key="weight" value="2.1"/><filament id="0" used_m="1" used_g="2.1"/></plate></config>"#
                        : "<config><header><header_item/></header></config>")
            ]
        }
        if sliced { parts.append(ZipPart("Metadata/plate_1.gcode", "; fake content, inert")) }
        return parts
    }
}

struct ZipPart {
    let path: String
    let bytes: Data
    var external: UInt32 = 0
    var corrupt = false

    init(_ path: String, _ text: String) {
        self.path = path
        bytes = Data(text.utf8)
    }
}

func zipFixture(_ parts: [ZipPart], deflated: Bool = false) throws -> Data {
    var file = Data()
    var directory = Data()
    for part in parts {
        let name = Data(part.path.utf8)
        let offset = UInt32(file.count)
        let crc = part.bytes.withUnsafeBytes { crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, uInt(part.bytes.count)) }
        let checksum = UInt32(crc) ^ (part.corrupt ? 1 : 0)
        let contents = try deflated ? rawDeflate(part.bytes) : part.bytes
        let method: UInt16 = deflated ? 8 : 0
        var common = Data()
        common.le16(20) // version needed
        common.le16(0)
        common.le16(method)
        common.le32(0) // DOS timestamp
        common.le32(checksum)
        common.le32(UInt32(contents.count))
        common.le32(UInt32(part.bytes.count))
        common.le16(UInt16(name.count))
        common.le16(0)
        file.le32(0x04034b50)
        file += common + name + contents
        directory.le32(0x02014b50)
        directory.le16(0x0314)
        directory += common
        directory.le16(0)
        directory.le16(0)
        directory.le16(0)
        directory.le32(part.external)
        directory.le32(offset)
        directory += name
    }
    let offset = UInt32(file.count)
    file += directory
    file.le32(0x06054b50)
    file.le32(0)
    file.le16(UInt16(parts.count))
    file.le16(UInt16(parts.count))
    file.le32(UInt32(directory.count))
    file.le32(offset)
    file.le16(0)
    return file
}

private func rawDeflate(_ data: Data) throws -> Data {
    var capacity = compressBound(uLong(data.count))
    var bytes = [UInt8](repeating: 0, count: Int(capacity))
    let status = data.withUnsafeBytes { source in
        bytes.withUnsafeMutableBufferPointer {
            compress2($0.baseAddress, &capacity, source.bindMemory(to: UInt8.self).baseAddress,
                      uLong(data.count), Z_DEFAULT_COMPRESSION)
        }
    }
    try #require(status == Z_OK)
    return Data(bytes[2..<(Int(capacity) - 4)])
}

private extension Data {
    mutating func le16(_ number: UInt16) {
        append(UInt8(truncatingIfNeeded: number))
        append(UInt8(truncatingIfNeeded: number >> 8))
    }
    mutating func le32(_ number: UInt32) {
        le16(UInt16(truncatingIfNeeded: number))
        le16(UInt16(truncatingIfNeeded: number >> 16))
    }
}
