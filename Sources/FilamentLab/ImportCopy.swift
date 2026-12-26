import FilamentLabCore

extension InterfaceText {
    private func local(_ italian: String, _ english: String) -> String {
        language.usesItalian ? italian : english
    }

    func format(_ value: OriginalFormat) -> String {
        switch value {
        case .stl: "STL"
        case .obj: "OBJ"
        case .glb: "GLB"
        case .gcode: "G-code"
        case .threeMF: "3MF"
        case .jpeg: "JPEG"
        case .unknown: local("Formato sconosciuto", "Unknown format")
        }
    }

    func role(_ value: AttachmentRole) -> String {
        switch value {
        case .geometry: local("Geometria", "Geometry")
        case .project: local("Pacchetto modello/progetto", "Model/project package")
        case .instructions: local("Istruzioni", "Instructions")
        case .photograph: local("Foto", "Photograph")
        case .opaque: local("Allegato inerte", "Inert attachment")
        }
    }

    func warning(_ value: ImportWarning) -> String {
        switch value {
        case .unknownFormat: local("Formato non riconosciuto.", "Format not recognized.")
        case .truncated: local("File incompleto o struttura troncata.", "Incomplete file or truncated structure.")
        case .malformed: local("Alcuni dati sono malformati.", "Some data is malformed.")
        case .unsupportedVariant: local("Variante riconosciuta in parte.", "Variant only partially recognized.")
        case .externalReference: local("Riferimenti esterni ignorati.", "External references ignored.")
        case .empty: local("Il file è vuoto.", "The file is empty.")
        case .limitExceeded: local("Raggiunto un limite del lettore.", "A reader limit was reached.")
        case .damagedArchive: local("Archivio danneggiato o con struttura non ammessa.",
                                    "Archive damaged or using an unsupported structure.")
        case .missingPrintData: local("Tempo e consumo stimati assenti.", "Estimated time and usage are absent.")
        case .missingSlicerSettings: local("Impostazioni slicer assenti.", "Slicer settings are absent.")
        }
    }

    func kind(_ value: ObservationKind) -> String {
        switch value {
        case .declared: local("Dichiarato", "Declared")
        case .counted: local("Conteggio", "Counted")
        case .profile: local("Profilo", "Profile")
        case .setpoint: local("Valore richiesto", "Requested value")
        case .estimate: local("Stima", "Estimate")
        case .fileModification: local("Ultima modifica del file", "File last modified")
        }
    }

    func scopeName(_ value: String) -> String {
        switch value {
        case "root model": local("Modello radice", "Root model")
        case "outer wall": local("Parete esterna", "Outer wall")
        case "start": local("Avvio", "Start")
        case "print": local("Stampa", "Print")
        case "off": local("Spegnimento", "Off")
        default: value
        }
    }

    func importedSetting(_ source: ImportedPrintSetting.Source) -> String {
        var parts = [format(source.format), kind(source.kind)]
        if !source.scope.isEmpty { parts.append(scopeName(source.scope)) }
        if source.isCorrection { parts.append(self(.manualCorrection)) }
        return parts.joined(separator: " · ")
    }

    func printParameter(_ field: PrintParameter) -> String {
        switch field {
        case let .measurement(measurement): self(measurement.label)
        case .supports: self(.supports)
        case .date: self(.date)
        case .attemptText(.printer): self(.printer)
        case .attemptText(.material): self(.material)
        case .attemptText(.color): self(.color)
        }
    }

    func metadata(_ field: MetadataField) -> String {
        switch field {
        case .triangles: local("Triangoli", "Triangles")
        case .vertices: local("Vertici", "Vertices")
        case .normals: local("Normali", "Normals")
        case .textureCoordinates: local("Coordinate texture", "Texture coordinates")
        case .faces: local("Facce", "Faces")
        case .materialLibraries: local("Librerie materiali", "Material libraries")
        case .version: local("Versione", "Version")
        case .meshCount: local("Numero mesh", "Mesh count")
        case .scenes: local("Scene", "Scenes")
        case .unit: local("Unità", "Unit")
        case .objects: local("Oggetti", "Objects")
        case .components: local("Componenti", "Components")
        case .buildItems: local("Elementi di build", "Build items")
        case .plates: local("Piatti", "Plates")
        case .slicer: "Slicer"
        case .printer: self(.printer)
        case .duration: local("Durata stimata", "Estimated duration")
        case .filamentLength: local("Lunghezza filamento", "Filament length")
        case .filamentWeight: local("Massa filamento", "Filament mass")
        case .nominalLayer: local("Altezza layer nominale", "Nominal layer height")
        case .layers: "Layer"
        case .nozzle: local("Temperatura ugello", "Nozzle temperature")
        case .bed: local("Temperatura piano", "Bed temperature")
        case .feedRate: local("Velocità", "Feed rate")
        case .diameter: local("Diametro ugello", "Nozzle diameter")
        case .filamentType: local("Tipo di filamento", "Filament type")
        case .filamentColor: local("Colore del profilo filamento", "Filament profile color")
        case .infill: local("Riempimento", "Infill")
        case .support: self(.supports)
        case .supportType: local("Tipo supporti", "Support type")
        case .pattern: local("Schema riempimento", "Infill pattern")
        case .bounds: local("Limite dichiarato", "Declared bound")
        case .width: local("Larghezza", "Width")
        case .height: local("Altezza", "Height")
        case .orientation: local("Orientamento", "Orientation")
        case .embeddedInstructions: local("G-code nel pacchetto", "G-code in package")
        }
    }
}
