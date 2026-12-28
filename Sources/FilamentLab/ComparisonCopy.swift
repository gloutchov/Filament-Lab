import Foundation
import FilamentLabCore

enum ComparisonKey {
    case open, chooseAttempts, noAttempts, noMatchingAttempts, reference, context, unspecified
    case measured, enteredEstimate, entered, unknownBasis, sourceUnavailable, differenceScope, differenceBasis
    case differenceCurrency, unknownCurrency, equal, note, noteHelp, saved, removeNote, deleteNote, detachNote, notesCount
    case estimates, noPhoto, photoUnavailable, previousPhoto, nextPhoto, comparisonHelp

    var copy: (String, String) {
        switch self {
        case .open: ("Confronta tentativi", "Compare attempts")
        case .chooseAttempts: ("Scegli tentativi", "Choose attempts")
        case .noAttempts: ("Questo modello non contiene ancora tentativi.", "This model has no print attempts yet.")
        case .noMatchingAttempts: ("Nessun tentativo corrisponde ai filtri.", "No attempts match these filters.")
        case .reference: ("Riferimento", "Reference")
        case .context: ("Contesto di confronto", "Comparison context")
        case .unspecified: ("Non specificato", "Unspecified")
        case .measured: ("Misurato", "Measured")
        case .enteredEstimate: ("Stima inserita", "Entered estimate")
        case .entered: ("Inserito a mano", "Entered manually")
        case .unknownBasis: ("Metodo non specificato", "Method unspecified")
        case .sourceUnavailable: ("Fonte non più verificabile", "Source no longer verifiable")
        case .differenceScope: ("Ambiti diversi", "Different scopes")
        case .differenceBasis: ("Evidenze diverse o incomplete", "Different or incomplete evidence")
        case .differenceCurrency: ("Valute diverse o mancanti", "Different or missing currencies")
        case .unknownCurrency: ("Valuta non specificata", "Currency unspecified")
        case .equal: ("Pari entro tolleranza", "Equal within tolerance")
        case .note: ("Nota di confronto", "Comparison note")
        case .noteHelp: ("Una nota per modello. Salvando, l’app ricorda i tentativi visibili e il riferimento.", "One note per model. Saving remembers the visible attempts and reference.")
        case .saved: ("Nota salvata", "Note saved")
        case .removeNote: ("Elimina nota di confronto", "Delete comparison note")
        case .deleteNote: ("Verrà eliminata anche la nota di confronto.", "The comparison note will also be deleted.")
        case .detachNote: ("Il collegamento a questo tentativo verrà rimosso dalla nota di confronto. Il testo verrà conservato.", "The link to this attempt will be removed from the comparison note. The text will be kept.")
        case .notesCount: ("note di confronto", "comparison notes")
        case .estimates: ("Stime dagli allegati", "Estimates from attachments")
        case .noPhoto: ("Nessuna foto", "No photos")
        case .photoUnavailable: ("Foto non disponibile", "Photo unavailable")
        case .previousPhoto: ("Foto precedente", "Previous photo")
        case .nextPhoto: ("Foto successiva", "Next photo")
        case .comparisonHelp: ("Le differenze sono calcolate rispetto al riferimento. Un trattino indica un dato mancante. Hardware, materiale e contesti incompleti possono limitare il confronto.", "Differences are relative to the reference. A dash means the value is missing. Hardware, material, and incomplete context can limit comparison.")
        }
    }
}

extension InterfaceText {
    func comparison(_ key: ComparisonKey) -> String {
        let pair = key.copy
        return language.usesItalian ? pair.0 : pair.1
    }

    func comparisonDimension(_ dimension: ComparisonDimension) -> String {
        switch dimension {
        case .revision: local("Revisione", "Revision")
        case .part: local("Parte", "Part")
        case .plate: local("Piatto", "Plate")
        case .profile: local("Profilo di stampa", "Print profile")
        }
    }

    func quantityBasis(_ basis: RecordedQuantityBasis?) -> String {
        switch basis {
        case .measured: comparison(.measured)
        case .estimated: comparison(.enteredEstimate)
        case nil: comparison(.unknownBasis)
        }
    }

    func quantityLabel(_ measurement: Measurement) -> String {
        switch measurement {
        case .duration: local("Metodo per la durata", "Duration method")
        default: local("Metodo per il consumo", "Filament usage method")
        }
    }

    func comparisonEvidence(_ evidence: ComparisonEvidence) -> String {
        if evidence.basis == .unavailable { return comparison(.sourceUnavailable) }
        if let source = evidence.source { return importedSetting(source) }
        switch evidence.basis {
        case .measured: return comparison(.measured)
        case .enteredEstimate: return comparison(.enteredEstimate)
        case .unspecified: return comparison(.unknownBasis)
        default: return comparison(.entered)
        }
    }

    func comparisonSource(_ source: ImportedPrintSetting.Source, attempt: PrintAttempt) -> String? {
        guard let attachment = attempt.attachments?.first(where: { $0.id == source.attachmentID }),
              let observation = attachment.report.observations.first(where: { $0.id == source.observationID })
        else { return nil }
        let original = [observation.value, observation.unit].compactMap { $0 }.joined(separator: " ")
        return [attachment.name, original, observation.source].joined(separator: " · ")
    }

    func comparisonNumber(_ number: Double, for field: Measurement, currency: String) -> String {
        let digits = field == .duration ? 4 : 3
        let value = number.formatted(.number.precision(.fractionLength(0...digits)).locale(language.locale))
        let suffix: String
        switch field {
        case .layer: suffix = "mm"
        case .speed: suffix = "mm/s"
        case .nozzle, .bed: suffix = "°C"
        case .infill: suffix = "%"
        case .duration: suffix = "min"
        case .grams: suffix = "g"
        case .cost: suffix = currency
        }
        return suffix.isEmpty ? value : value + " " + suffix
    }

    func comparisonDifference(_ difference: ComparisonDifference, field: Measurement, currency: String) -> String {
        switch difference {
        case .equal: comparison(.equal)
        case .scope: comparison(.differenceScope)
        case .basis: comparison(.differenceBasis)
        case .currency: comparison(.differenceCurrency)
        case let .delta(value): (value > 0 ? "+" : "") + comparisonNumber(value, for: field, currency: currency)
        }
    }
}
