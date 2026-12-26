import Foundation
import FilamentLabCore

enum ThreeMFReader {
    private static let modelType = "application/vnd.ms-package.3dmanufacturing-3dmodel+xml"
    private static let modelRelation = "http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"
    private static let modelNamespace = "http://schemas.microsoft.com/3dmanufacturing/core/2015/02"

    static func scan(_ input: ImportInput, limits: ImportLimits, extensionHint: Bool) throws -> ImportReport {
        do {
            var package = Package(archive: try ZipContainer(input, limits: limits), limits: limits, budget: input.budget)
            guard package.archive.names.contains("[Content_Types].xml"),
                  package.archive.names.contains("_rels/.rels") else {
                return ImportReport(extensionHint ? .threeMF : .unknown, reader: "opc-3mf/1",
                                    warnings: [extensionHint ? .damagedArchive : .unknownFormat])
            }
            return try analyze(&package)
        } catch ImportReadError.limit {
            return ImportReport(extensionHint ? .threeMF : .unknown, reader: "opc-3mf/1", warnings: [.limitExceeded])
        } catch ImportReadError.malformed {
            return ImportReport(extensionHint ? .threeMF : .unknown, reader: "opc-3mf/1", warnings: [.damagedArchive])
        } catch ImportReadError.unsafeArchive {
            return ImportReport(extensionHint ? .threeMF : .unknown, reader: "opc-3mf/1",
                                warnings: [.damagedArchive])
        }
    }

    private static func analyze(_ package: inout Package) throws -> ImportReport {
        var warnings: [ImportWarning] = []
        var observations: [MetadataObservation] = []
        var mime = false
        _ = try package.xml("[Content_Types].xml") { name, _, attributes, _ in
            if (name == "Default" || name == "Override") && attributes["ContentType"] == modelType { mime = true }
        }
        var modelPaths: [String] = []
        var external = false
        _ = try package.xml("_rels/.rels") { name, _, attributes, _ in
            guard name == "Relationship" else { return }
            if attributes["TargetMode"]?.lowercased() == "external" {
                external = true
                return
            }
            guard attributes["Type"] == modelRelation, let target = attributes["Target"] else { return }
            let relative = target.hasPrefix("/") ? String(target.dropFirst()) : target
            guard let safe = ZipContainer.canonical(relative) else { throw ImportReadError.unsafeArchive }
            modelPaths.append(safe)
        }
        guard mime, modelPaths.count == 1, let modelPath = modelPaths.first else {
            throw ImportReadError.malformed
        }
        if external { warnings.append(.externalReference) }

        var model = CoreModel()
        let found = try package.xml(modelPath, maxBytes: package.limits.zipEntryBytes,
                                    start: { try model.start($0, $1, $2, $3) },
                                    end: { model.end($0, $1) },
                                    text: { model.text($0, at: $1) })
        guard found, model.valid else { throw ImportReadError.malformed }
        if model.requiresExtensions || model.unit == nil { warnings.append(.unsupportedVariant) }
        observations += model.observations(path: modelPath)
        let embedded = package.archive.names.filter { $0.lowercased().hasSuffix(".gcode") }
        if !embedded.isEmpty {
            observations.append(MetadataObservation(.embeddedInstructions, String(embedded.count),
                                                    kind: .counted, source: "OPC"))
        }
        let profilePath = "Metadata/project_settings.config"
        let creality = model.application?.lowercased().contains("creality") == true ||
            package.archive.names.contains("Metadata/creality.config")
        if creality {
            if let bytes = try package.data(profilePath) {
                do { observations += try CrealityMetadata.profile(bytes, source: profilePath) }
                catch ImportReadError.malformed { warnings.append(.malformed) }
                catch is CocoaError { warnings.append(.malformed) }
            } else {
                warnings.append(.missingSlicerSettings)
            }
            let platePath = "Metadata/model_settings.config"
            var plates = 0
            let hasPlates = try package.xml(platePath) { name, _, _, _ in
                if name == "plate" { plates += 1 }
            }
            if hasPlates && plates > 0 {
                observations.append(MetadataObservation(.plates, String(plates), kind: .counted, source: platePath))
            }
            var sliced = CrealityMetadata.Sliced()
            _ = try package.xml("Metadata/slice_info.config", start: { name, _, attrs, depth in
                sliced.start(name, attrs: attrs, depth: depth)
            }, end: { name, depth in sliced.end(name, depth: depth) })
            observations += sliced.observations
        }
        if package.archive.names.contains(where: {
            let name = $0.lowercased()
            return name.hasSuffix(".zip") || name.hasSuffix(".3mf")
        }) { warnings.append(.unsupportedVariant) }
        if !observations.contains(where: { $0.kind == .estimate }) { warnings.append(.missingPrintData) }
        try package.archive.verifyRemaining(excluding: package.checked)
        return ImportReport(.threeMF, reader: creality ? "creality-3mf/1" : "opc-3mf/1",
                            observations: observations, warnings: warnings)
    }

    private struct Package {
        let archive: ZipContainer
        let limits: ImportLimits
        let budget: ReadBudget
        var checked = Set<String>()

        mutating func data(_ path: String, maxBytes: Int? = nil) throws -> Data? {
            guard let bytes = try archive.capture(path, limit: maxBytes ?? limits.metadataBytes) else { return nil }
            checked.insert(path)
            return bytes
        }

        mutating func xml(_ path: String, maxBytes: Int? = nil,
                          start: @escaping XMLReader.Start,
                          end: @escaping XMLReader.End = { _, _ in },
                          text: @escaping XMLReader.Text = { _, _ in }) throws -> Bool {
            guard let bytes = try data(path, maxBytes: maxBytes) else { return false }
            try XMLReader.parse(bytes, budget: budget, start: start, end: end, text: text)
            return true
        }
    }

    private struct CoreModel {
        var valid = false
        var unit: String? = "millimeter"
        var requiresExtensions = false
        var application: String?
        var counts: [MetadataField: Int] = [:]
        private var readingApplication = false
        private var rawApplication = ""

        mutating func start(_ name: String, _ namespace: String?, _ attrs: [String: String], _ depth: Int) throws {
            if depth == 1 {
                valid = name == "model" && namespace == modelNamespace
                guard valid else { throw ImportReadError.malformed }
                if let value = attrs["unit"] {
                    unit = ["micron", "millimeter", "centimeter", "inch", "foot", "meter"].contains(value) ? value : nil
                }
                requiresExtensions = !(attrs["requiredextensions"] ?? "").isEmpty
            }
            guard namespace == modelNamespace else { return }
            switch name {
            case "object": counts[.objects, default: 0] += 1
            case "component": counts[.components, default: 0] += 1
            case "item": counts[.buildItems, default: 0] += 1
            case "triangle": counts[.triangles, default: 0] += 1
            case "vertex": counts[.vertices, default: 0] += 1
            case "metadata":
                readingApplication = depth == 2 && attrs["name"] == "Application"
                rawApplication = ""
            default: break
            }
        }

        mutating func text(_ text: String, at depth: Int) {
            if readingApplication && depth == 2 && rawApplication.count < 256 {
                rawApplication += String(text.prefix(256 - rawApplication.count))
            }
        }

        mutating func end(_ name: String, _ depth: Int) {
            if name == "metadata", depth == 2, readingApplication {
                let value = rawApplication.trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty && !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) {
                    application = value
                }
                readingApplication = false
            }
        }

        func observations(path: String) -> [MetadataObservation] {
            var result: [MetadataObservation] = []
            if let unit { result.append(MetadataObservation(.unit, unit, source: path + " @unit")) }
            if let application { result.append(MetadataObservation(.slicer, application, source: path + " Application")) }
            for field in [MetadataField.objects, .components, .buildItems, .vertices, .triangles] {
                if let count = counts[field] {
                    result.append(MetadataObservation(field, String(count), kind: .counted,
                                                      scope: "root model", source: path + " " + field.rawValue))
                }
            }
            return result
        }
    }
}

private final class XMLReader: NSObject, XMLParserDelegate {
    typealias Start = (String, String?, [String: String], Int) throws -> Void
    typealias End = (String, Int) -> Void
    typealias Text = (String, Int) -> Void
    let start: Start
    let end: End
    let text: Text
    let budget: ReadBudget
    var failure: Error?
    var depth = 0
    var nodes = 0

    init(budget: ReadBudget, start: @escaping Start, end: @escaping End, text: @escaping Text) {
        self.budget = budget
        self.start = start
        self.end = end
        self.text = text
    }

    static func parse(_ bytes: Data, budget: ReadBudget, start: @escaping Start,
                      end: @escaping End, text: @escaping Text) throws {
        // Restrict to UTF-8 before rejecting XML declarations that can expand or load entities.
        guard !bytes.contains(0), String(data: bytes, encoding: .utf8) != nil,
              bytes.range(of: Data("<!DOCTYPE".utf8)) == nil,
              bytes.range(of: Data("<!ENTITY".utf8)) == nil else { throw ImportReadError.unsafeArchive }
        let delegate = XMLReader(budget: budget, start: start, end: end, text: text)
        let parser = XMLParser(data: bytes)
        parser.shouldResolveExternalEntities = false
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate
        let success = parser.parse()
        if let failure = delegate.failure { throw failure }
        guard success else { throw ImportReadError.malformed }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes: [String: String] = [:]) {
        depth += 1
        nodes += 1
        do {
            if nodes % 256 == 0 { try budget.check() }
            guard depth <= 48, nodes <= 4_000_000, name.utf8.count <= 256, attributes.count <= 64,
                  attributes.values.allSatisfy({ $0.utf8.count <= 4096 }) else { throw ImportReadError.limit }
            try start(name, namespaceURI, attributes, depth)
        } catch {
            failure = error
            parser.abortParsing()
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
        end(name, depth)
        depth -= 1
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text(string, depth) }
}
