import Foundation

public enum OriginalFormat: String, Codable, Hashable, Sendable {
    case stl, obj, glb, gcode, threeMF, jpeg, unknown

    public var role: AttachmentRole {
        switch self {
        case .stl, .obj, .glb: .geometry
        case .gcode: .instructions
        case .threeMF: .project
        case .jpeg: .photograph
        case .unknown: .opaque
        }
    }
}

public enum AttachmentRole: String, Codable, Sendable {
    case geometry, instructions, project, photograph, opaque
}

public enum ImportWarning: String, Codable, Hashable, Sendable {
    case unknownFormat, truncated, malformed, unsupportedVariant, externalReference
    case empty, limitExceeded, damagedArchive, missingPrintData, missingSlicerSettings
}

public enum ObservationKind: String, Codable, Hashable, Sendable {
    case declared, counted, profile, setpoint, estimate, fileModification
}

public enum MetadataField: String, Codable, Hashable, Sendable {
    case triangles, vertices, normals, textureCoordinates, faces, materialLibraries
    case version, meshCount, scenes, unit, objects, components, buildItems, plates
    case slicer, printer, duration, filamentLength, filamentWeight, nominalLayer, layers
    case nozzle, bed, feedRate, diameter, filamentType, filamentColor, infill, support, supportType, pattern
    case bounds, width, height, orientation, embeddedInstructions
}

public struct MetadataObservation: Identifiable, Codable, Hashable, Sendable {
    public let field: MetadataField
    public let kind: ObservationKind
    public let value: String
    public let unit: String?
    public let scope: String
    public let source: String
    public var correction: String?

    public var id: String { "\(field.rawValue)|\(kind.rawValue)|\(scope)|\(source)" }

    public init(_ field: MetadataField, _ value: String, unit: String? = nil,
                kind: ObservationKind = .declared, scope: String = "", source: String) {
        self.field = field
        self.kind = kind
        self.value = value
        self.unit = unit
        self.scope = scope
        self.source = source
    }
}

public struct ImportReport: Codable, Equatable, Sendable {
    public let format: OriginalFormat
    public let reader: String
    public let warnings: [ImportWarning]
    public var observations: [MetadataObservation]

    public var requiresOpaqueConfirmation: Bool {
        format == .unknown || warnings.contains(.damagedArchive) || warnings.contains(.limitExceeded) ||
            (observations.isEmpty && !warnings.isEmpty)
    }

    public init(_ format: OriginalFormat, reader: String, observations: [MetadataObservation] = [],
                warnings: [ImportWarning] = []) {
        self.format = format
        self.reader = reader
        self.observations = observations
        self.warnings = warnings
    }
}

public struct PrintAttachment: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let digest: String
    public let byteCount: Int
    public let fileModifiedAt: Date?
    public var report: ImportReport
    public var confirmed: Bool

    public init(name: String, digest: String, byteCount: Int, report: ImportReport, fileModifiedAt: Date? = nil) {
        self.id = UUID()
        self.name = name
        self.digest = digest
        self.byteCount = byteCount
        self.fileModifiedAt = fileModifiedAt
        self.report = report
        self.confirmed = false
    }

    public var role: AttachmentRole {
        report.requiresOpaqueConfirmation ? .opaque : report.format.role
    }

    public func validate(maxBytes: Int) throws {
        guard byteCount >= 0, byteCount <= maxBytes, Self.isDigest(digest),
              fileModifiedAt?.timeIntervalSinceReferenceDate.isFinite != false,
              confirmed, !name.isEmpty, name != ".", name != "..", name.utf8.count <= 512,
              !name.contains("/"), !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !report.reader.isEmpty, report.reader.utf8.count <= 128,
              report.observations.count <= 256, report.warnings.count <= 16,
              Set(report.warnings).count == report.warnings.count,
              Set(report.observations.map(\.id)).count == report.observations.count,
              report.observations.allSatisfy({ observation in
                  let fields = [observation.value, observation.unit ?? "", observation.scope, observation.source,
                                observation.correction ?? ""]
                  return !observation.source.isEmpty && fields.allSatisfy {
                      $0.utf8.count <= 1024 && !$0.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                  }
              })
        else { throw ArchiveError.invalidAttachment }
    }

    public func hasSameSource(as other: Self) -> Bool {
        guard id == other.id, digest == other.digest, byteCount == other.byteCount, name == other.name,
              fileModifiedAt == other.fileModifiedAt,
              report.format == other.report.format, report.reader == other.report.reader,
              report.warnings == other.report.warnings else { return false }
        func original(_ values: [MetadataObservation]) -> [MetadataObservation] {
            values.map { entry in
                var value = entry
                value.correction = nil
                return value
            }
        }
        return original(report.observations) == original(other.report.observations)
    }

    public static func isDigest(_ input: String) -> Bool {
        input.utf8.count == 64 && input.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

public struct ObservationConflict: Hashable, Sendable {
    public let field: MetadataField
    public let kind: ObservationKind
    public let unit: String?
    public let scope: String

    public init(_ observation: MetadataObservation) {
        field = observation.field
        kind = observation.kind
        unit = observation.unit
        scope = observation.scope
    }

    public static func find(in reports: [ImportReport]) -> Set<Self> {
        let observations = reports.flatMap(\.observations)
        return Set(Dictionary(grouping: observations, by: Self.init).compactMap { key, values in
            Set(values.map { Double($0.value).map { String($0) } ?? $0.value }).count > 1 ? key : nil
        })
    }
}
