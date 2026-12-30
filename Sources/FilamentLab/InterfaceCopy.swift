enum InterfaceKey {
    case accessOrSpaceFailure, active, addAttempt, addPhotos, addYourFirstPrint
    case all, any, appearance, archive, archiveAttempt
    case archiveLocked, archiveModel, archiveRestored, archiveUnavailable, archived
    case archivedScope, attemptActions, attemptNotes, attempts, backup
    case backupDestinationExists, backupExported, bedTemperature, cancel, capacityExceeded, changesSaved
    case checkingTheBackup, clearTheseFilters, close, color, configurationFallback
    case cost, createAModel, creator, currency, dark
    case date, description, duration, editAttempt, editAttemptAction
    case editModel, editModelAction, englishEndonym, exportBackup, failed
    case filamentMaker, filamentWeight, filters, infillPercent, interrupted
    case invalidBackup, invalidEntry, invalidPhoto, italianEndonym, knownDate
    case language, layerHeightMm, license, light, manuallyEnteredSettings
    case material, model, modelActions, models, newPrint
    case no, noAttemptsInThisView, noModelsMatchTheseFilters, nozzleTemperature, observations
    case operationFailed, outcome, partial, photo, photoCountUnit
    case photos, printAttempt, printAttempts, printer, removePhoto
    case restore, restoreArchiveTitle, restoreAttempt, restoreConfirmation, restoreFromBackup
    case restoreModel, save, searchArchive, selectAModel, source
    case speed, subject, succeeded, supports, system
    case tags, title, unknown, unknownDate, unknownPrinter
    case unknownSupports, unsupportedBackup, visibleModels, yes

    case deleteModelAction, deleteModelTitle, deleteModel, modelDeleted, modelDeletionChanged
    case deleteAttemptAction, deleteAttemptTitle, deleteAttempt, attemptDeleted, attemptDeletionChanged
    case deleteAttemptMessage

    case overwritePrintParameters, keepPrintParameters, replacePrintParameters

    case attachments
    case addAttachment
    case removeAttachment
    case manualCorrection
    case confirmMetadata
    case keepOpaque
    case readingAttachments
    case cancelImport
    case filesNotImported
    case attachmentCountUnit
    case inconsistentValues
    case invalidAttachment
    case downloadOriginal, downloadHere, downloadFolder, cancelDownload, originalDownloaded, downloadFailed

    var copy: (italian: String, english: String) {
        switch self {
        case .downloadOriginal: ("Scarica originale…", "Download original…")
        case .downloadHere: ("Salva qui", "Save here")
        case .downloadFolder: ("Scegli dove salvare una copia del file originale.", "Choose where to save a copy of the original file.")
        case .cancelDownload: ("Annulla download", "Cancel download")
        case .originalDownloaded: ("Originale salvato", "Original saved")
        case .downloadFailed: ("Salvataggio non riuscito", "Couldn’t save the original")
        case .deleteModelAction: ("Elimina modello…", "Delete model…")
        case .deleteModelTitle: ("Eliminare il modello?", "Delete this model?")
        case .deleteModel: ("Elimina modello", "Delete model")
        case .modelDeleted: ("Modello eliminato", "Model deleted")
        case .modelDeletionChanged: ("Il modello o i tentativi sono cambiati. Riapri la conferma di eliminazione.", "The model or its attempts changed. Review the deletion again.")
        case .deleteAttemptAction: ("Elimina tentativo…", "Delete attempt…")
        case .deleteAttemptTitle: ("Eliminare il tentativo?", "Delete this attempt?")
        case .deleteAttempt: ("Elimina tentativo", "Delete attempt")
        case .attemptDeleted: ("Tentativo eliminato", "Attempt deleted")
        case .attemptDeletionChanged: ("Il tentativo è cambiato. Riapri la conferma di eliminazione.", "The attempt changed. Review the deletion again.")
        case .deleteAttemptMessage: ("Il tentativo verrà eliminato definitivamente dall’archivio insieme a foto, allegati e articolo associati.", "The attempt will be permanently deleted from the archive along with its photos, attachments, and article.")
        case .overwritePrintParameters: ("Sovrascrivere i valori già inseriti?", "Overwrite the entered values?")
        case .keepPrintParameters: ("Mantieni quelli inseriti", "Keep current values")
        case .replacePrintParameters: ("Sovrascrivi", "Overwrite")
        case .attachments: ("Allegati", "Attachments")
        case .addAttachment: ("Importa file…", "Import files…")
        case .removeAttachment: ("Rimuovi allegato", "Remove attachment")
        case .manualCorrection: ("Correzione manuale", "Manual correction")
        case .confirmMetadata: ("Confermo i dati estratti", "Confirm extracted data")
        case .keepOpaque: ("Conserva come allegato inerte", "Keep as an inert attachment")
        case .readingAttachments: ("Lettura dei file…", "Reading files…")
        case .cancelImport: ("Annulla importazione", "Cancel import")
        case .filesNotImported: ("File non importati", "Files skipped")
        case .attachmentCountUnit: ("allegati", "attachments")
        case .inconsistentValues: ("Valori diversi per questo campo e ambito", "Different values for this field and scope")
        case .invalidAttachment: ("Controlla il file, la conferma e le correzioni dell’allegato.", "Check the file, confirmation, and attachment corrections.")
        case .accessOrSpaceFailure: ("Operazione non riuscita. Controlla l’accesso e lo spazio disponibile.", "The operation failed. Check access and available storage.")
        case .active: ("Attivi", "Active")
        case .addAttempt: ("Aggiungi tentativo", "Add attempt")
        case .addPhotos: ("Aggiungi foto…", "Add photos…")
        case .addYourFirstPrint: ("Aggiungi la prima stampa", "Add your first print")
        case .all: ("Tutti", "All")
        case .any: ("Qualsiasi", "Any")
        case .appearance: ("Aspetto", "Appearance")
        case .archive: ("Archivio", "Archive")
        case .archiveAttempt: ("Archivia tentativo", "Archive attempt")
        case .archiveLocked: ("L’archivio è già aperto in un’altra istanza.", "The archive is already open in another instance.")
        case .archiveModel: ("Archivia modello", "Archive model")
        case .archiveRestored: ("Archivio ripristinato. Copia precedente conservata.", "Archive restored. Previous archive preserved.")
        case .archiveUnavailable: ("Archivio non disponibile", "Archive unavailable")
        case .archived: ("Archiviato", "Archived")
        case .archivedScope: ("Archiviati", "Archived")
        case .attemptActions: ("Azioni tentativo", "Attempt actions")
        case .attemptNotes: ("Note sul tentativo", "Attempt notes")
        case .attempts: ("tentativi", "attempts")
        case .backup: ("Backup", "Backup")
        case .backupDestinationExists: ("Esiste già un backup con questo nome. Scegli un nome diverso.", "A backup with this name already exists. Choose a different name.")
        case .backupExported: ("Backup esportato", "Backup exported")
        case .bedTemperature: ("Piano (°C)", "Bed (°C)")
        case .cancel: ("Annulla", "Cancel")
        case .capacityExceeded: ("Il contenuto supera i limiti dell’archivio.", "The content exceeds the archive limits.")
        case .changesSaved: ("Modifiche salvate", "Changes saved")
        case .checkingTheBackup: ("Verifica del backup…", "Checking the backup…")
        case .clearTheseFilters: ("Azzera questi filtri", "Clear these filters")
        case .close: ("Chiudi", "Close")
        case .color: ("Colore", "Color")
        case .configurationFallback: ("Configurazione non valida. Sono attivi i valori predefiniti.", "Invalid configuration. Default settings are active.")
        case .cost: ("Costo", "Cost")
        case .createAModel: ("Crea un modello", "Create a model")
        case .creator: ("Autore", "Creator")
        case .currency: ("Valuta", "Currency")
        case .dark: ("Scuro", "Dark")
        case .date: ("Data", "Date")
        case .description: ("Descrizione", "Description")
        case .duration: ("Durata (min)", "Duration (min)")
        case .editAttempt: ("Modifica tentativo", "Edit attempt")
        case .editAttemptAction: ("Modifica tentativo…", "Edit attempt…")
        case .editModel: ("Modifica modello", "Edit model")
        case .editModelAction: ("Modifica modello…", "Edit model…")
        case .englishEndonym: ("English", "English")
        case .exportBackup: ("Esporta backup…", "Export backup…")
        case .failed: ("Fallito", "Failed")
        case .filamentMaker: ("Produttore filamento", "Filament maker")
        case .filamentWeight: ("Filamento (g)", "Filament (g)")
        case .filters: ("Filtri", "Filters")
        case .infillPercent: ("Riempimento (%)", "Infill (%)")
        case .interrupted: ("Interrotto", "Interrupted")
        case .invalidBackup: ("Il backup non ha superato la verifica di integrità.", "The backup did not pass its integrity check.")
        case .invalidEntry: ("Controlla i campi e gli intervalli numerici.", "Check the fields and numeric ranges.")
        case .invalidPhoto: ("Foto incompleta o formato non supportato.", "Incomplete photo or unsupported format.")
        case .italianEndonym: ("Italiano", "Italiano")
        case .knownDate: ("Data nota", "Known date")
        case .language: ("Lingua", "Language")
        case .layerHeightMm: ("Altezza layer (mm)", "Layer height (mm)")
        case .license: ("Licenza", "License")
        case .light: ("Chiaro", "Light")
        case .manuallyEnteredSettings: ("Parametri inseriti a mano", "Manually entered settings")
        case .material: ("Materiale", "Material")
        case .model: ("Modello", "Model")
        case .modelActions: ("Azioni modello", "Model actions")
        case .models: ("modelli", "models")
        case .newPrint: ("Nuova stampa", "New print")
        case .no: ("No", "No")
        case .noAttemptsInThisView: ("Nessun tentativo in questa vista.", "No attempts in this view.")
        case .noModelsMatchTheseFilters: ("Nessun modello corrisponde ai filtri.", "No models match these filters.")
        case .nozzleTemperature: ("Ugello (°C)", "Nozzle (°C)")
        case .observations: ("Osservazioni", "Observations")
        case .operationFailed: ("Operazione non riuscita", "Operation failed")
        case .outcome: ("Esito", "Outcome")
        case .partial: ("Parziale", "Partial")
        case .photo: ("Foto", "Photo")
        case .photoCountUnit: ("foto", "photos")
        case .photos: ("Fotografie", "Photos")
        case .printAttempt: ("Tentativo di stampa", "Print attempt")
        case .printAttempts: ("Tentativi di stampa", "Print attempts")
        case .printer: ("Stampante", "Printer")
        case .removePhoto: ("Rimuovi foto", "Remove photo")
        case .restore: ("Ripristina", "Restore")
        case .restoreArchiveTitle: ("Ripristinare l’archivio?", "Restore the archive?")
        case .restoreAttempt: ("Ripristina tentativo", "Restore attempt")
        case .restoreConfirmation: ("L’archivio verrà sostituito dopo il salvataggio di una copia di recupero.", "The archive will be replaced after a recovery copy is saved.")
        case .restoreFromBackup: ("Ripristina da backup…", "Restore from backup…")
        case .restoreModel: ("Ripristina modello", "Restore model")
        case .save: ("Salva", "Save")
        case .searchArchive: ("Cerca nell’archivio", "Search archive")
        case .selectAModel: ("Seleziona un modello", "Select a model")
        case .source: ("Provenienza", "Source")
        case .speed: ("Velocità (mm/s)", "Speed (mm/s)")
        case .subject: ("Soggetto", "Subject")
        case .succeeded: ("Riuscito", "Succeeded")
        case .supports: ("Supporti", "Supports")
        case .system: ("Di sistema", "System")
        case .tags: ("Tag", "Tags")
        case .title: ("Titolo", "Title")
        case .unknown: ("Sconosciuto", "Unknown")
        case .unknownDate: ("Data sconosciuta", "Unknown date")
        case .unknownPrinter: ("Stampante sconosciuta", "Unknown printer")
        case .unknownSupports: ("Sconosciuti", "Unknown")
        case .unsupportedBackup: ("Versione del backup non supportata.", "Unsupported backup version.")
        case .visibleModels: ("modelli visibili", "visible models")
        case .yes: ("Sì", "Yes")
        }
    }
}
