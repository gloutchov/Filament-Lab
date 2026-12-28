import FilamentLabAI
import FilamentLabCore

enum EditorialKey {
    case article, articleBody, unsaved, bold, italic, underline, fontSize, alignment, alignLeft, alignCenter, alignRight, justify
    case insertLink, linkHelp, apply, caption, placement, fullWidth, placeLeft, placeRight, insertAtCaret, moveToCaret
    case articleSources, sourceExcerpt, sourceLink, addSource, removeSource, clearSource
    case pdfContent, includePrintData, includeEmptyFields, selectPDFRows, clearPDFRows, noPrintData
    case preview, exportPDF, pdfFailed, discardArticle, discard, invalidArticle, badLink, photoInArticle
    case changedArticle, draftWithAI, provider, aiModel, localPort, keyStored, noKey, saveKey, forgetKey, apiKey
    case loadCatalog, selectModel, includeSources, permitSources
    case reviewRequest, aiDestination, sendDraftRequest, chooseDraft, acceptDraft, noModelReturned
    case enableRequestReview, requestInstructions, requestInput, permitIncludedSources
    case sendCorrectionCloud, sendDraftCloud, invalidRequestEdit
    case aiFailed, aiTimeout, aiCredential, aiModelUnavailable, aiInvalidResponse, aiInputTooLarge
    case aiWorking, proofreadingWorking, keychainFailure, generalSettings, localAI, cloudAI, enableLocalAI, enableCloudAI
    case postLength, configureAI, openSettings, changedAISettings, draftContext, draftWords, draftTooShort
    case proofread, proofreadSelection, proofreadAll, reviewCorrection, sendCorrection, applyCorrection
    case noEditableText, noCorrections, correctionPrivateText

    var copy: (String, String) {
        switch self {
        case .article: ("Articolo", "Article")
        case .articleBody: ("Testo dell’articolo", "Article body")
        case .unsaved: ("Modifiche da salvare", "Unsaved changes")
        case .bold: ("Grassetto", "Bold")
        case .italic: ("Corsivo", "Italic")
        case .underline: ("Sottolineato", "Underline")
        case .fontSize: ("Dimensione carattere", "Font size")
        case .alignment: ("Allineamento", "Alignment")
        case .alignLeft: ("A sinistra", "Align left")
        case .alignCenter: ("Centrato", "Center")
        case .alignRight: ("A destra", "Align right")
        case .justify: ("Giustificato", "Justify")
        case .insertLink: ("Link", "Link")
        case .linkHelp: ("Usa un indirizzo HTTP o HTTPS. Lascia vuoto per rimuovere il link.", "Enter an HTTP or HTTPS address. Leave blank to remove the link.")
        case .apply: ("Applica", "Apply")
        case .caption: ("Didascalia", "Caption")
        case .placement: ("Posizione", "Position")
        case .fullWidth: ("Nel flusso", "In the text flow")
        case .placeLeft: ("A sinistra del testo", "Left of text")
        case .placeRight: ("A destra del testo", "Right of text")
        case .insertAtCaret: ("Inserisci al cursore", "Insert at cursor")
        case .moveToCaret: ("Sposta al cursore", "Move to cursor")
        case .articleSources: ("Fonti", "Sources")
        case .sourceExcerpt: ("Estratto della fonte", "Source excerpt")
        case .sourceLink: ("Indirizzo pubblico facoltativo", "Optional public URL")
        case .addSource: ("Aggiungi fonte", "Add source")
        case .removeSource: ("Rimuovi", "Remove")
        case .clearSource: ("Nuova fonte", "New source")
        case .pdfContent: ("Contenuto PDF", "PDF content")
        case .includePrintData: ("Includi dati di stampa", "Include print data")
        case .includeEmptyFields: ("Mostra campi vuoti", "Show empty fields")
        case .selectPDFRows: ("Seleziona righe visibili", "Select visible rows")
        case .clearPDFRows: ("Deseleziona tutto", "Clear selection")
        case .noPrintData: ("Nessun dato di stampa da selezionare.", "No print data to select.")
        case .preview: ("Anteprima", "Preview")
        case .exportPDF: ("Esporta PDF…", "Export PDF…")
        case .pdfFailed: ("Impossibile creare o salvare il PDF.", "The PDF could not be created or saved.")
        case .discardArticle: ("Abbandonare le modifiche all’articolo?", "Discard changes to the article?")
        case .discard: ("Abbandona", "Discard")
        case .invalidArticle: ("Controlla il titolo, il testo, le fonti e le foto dell’articolo.", "Check the article title, text, sources, and photos.")
        case .badLink: ("Usa un link HTTP o HTTPS valido senza credenziali.", "Use a valid HTTP or HTTPS link without credentials.")
        case .photoInArticle: ("La foto è usata in un articolo. Rimuovila dall’articolo e salva prima di rimuoverla dal tentativo.", "This photo is used in an article. Remove it from the article and save before removing it from the attempt.")
        case .changedArticle: ("L’articolo è cambiato. Riaprilo o genera una nuova proposta.", "The article changed. Reopen it or request a new suggestion.")
        case .draftWithAI: ("Bozza AI…", "AI draft…")
        case .provider: ("Provider", "Provider")
        case .aiModel: ("ID modello", "Model ID")
        case .localPort: ("Porta locale", "Local port")
        case .keyStored: ("Chiave nel portachiavi", "Key in Keychain")
        case .noKey: ("Chiave assente", "No key stored")
        case .saveKey: ("Salva chiave", "Save key")
        case .forgetKey: ("Dimentica chiave", "Forget key")
        case .apiKey: ("Nuova chiave API", "New API key")
        case .loadCatalog: ("Carica modelli…", "Load models…")
        case .selectModel: ("Modelli disponibili", "Available models")
        case .includeSources: ("Includi titoli ed estratti delle fonti", "Include source titles and excerpts")
        case .permitSources: ("Acconsento a inviare gli estratti mostrati", "I consent to send the displayed excerpts")
        case .reviewRequest: ("Rivedi richiesta", "Review request")
        case .enableRequestReview: ("Rivedi la richiesta prima dell’invio", "Review the request before sending")
        case .requestInstructions: ("Istruzioni per il modello", "Model instructions")
        case .requestInput: ("Testo da inviare", "Text to send")
        case .permitIncludedSources: ("Acconsento a inviare titoli ed estratti delle fonti", "I consent to send the source titles and excerpts")
        case .sendCorrectionCloud: ("Il testo da correggere sarà inviato al provider cloud indicato.", "The text to proofread will be sent to the cloud provider shown.")
        case .sendDraftCloud: ("Titolo, descrizione, osservazioni, contesto e testo della bozza saranno inviati al provider cloud indicato.", "The title, description, observations, context, and draft text will be sent to the cloud provider shown.")
        case .invalidRequestEdit: ("Compila entrambi i campi. Per la correzione, mantieni il formato JSON e gli ID dei passaggi.", "Fill in both fields. For proofreading, keep the JSON format and fragment IDs.")
        case .aiDestination: ("Destinazione", "Destination")
        case .sendDraftRequest: ("Invia e genera", "Send and generate")
        case .chooseDraft: ("Proposta da revisionare", "Draft suggestion for review")
        case .acceptDraft: ("Sostituisci la bozza nell’editor", "Replace draft in the editor")
        case .noModelReturned: ("Nessun modello compatibile nel catalogo.", "No compatible models in the catalog.")
        case .aiFailed: ("Richiesta non riuscita. Controlla il provider e riprova.", "The request failed. Check the provider and try again.")
        case .aiTimeout: ("Il provider non ha risposto entro il limite.", "The provider did not respond in time.")
        case .aiCredential: ("Controlla la chiave configurata per il provider.", "Check the key for this provider.")
        case .aiModelUnavailable: ("Controlla ID modello, disponibilità e porta del servizio.", "Check the model ID, its availability, and the service port.")
        case .aiInvalidResponse: ("La risposta non è una bozza valida.", "The response is not a valid draft.")
        case .aiInputTooLarge: ("Riduci il testo o correggi un passaggio alla volta.", "Shorten the text or proofread one passage at a time.")
        case .aiWorking: ("Richiesta in corso…", "Request in progress…")
        case .proofreadingWorking: ("Correzione in corso…", "Proofreading…")
        case .keychainFailure: ("Impossibile aggiornare il portachiavi.", "Keychain could not be updated.")
        case .generalSettings: ("Generali", "General")
        case .localAI: ("AI locale", "Local AI")
        case .cloudAI: ("AI remota", "Remote AI")
        case .enableLocalAI: ("Attiva AI locale", "Enable local AI")
        case .enableCloudAI: ("Attiva AI remota", "Enable remote AI")
        case .postLength: ("Parole minime per articolo", "Minimum words per article")
        case .configureAI: ("Attiva e configura un modello in Impostazioni.", "Enable and configure a model in Settings.")
        case .openSettings: ("Apri Impostazioni", "Open Settings")
        case .changedAISettings: ("Le impostazioni AI sono cambiate. Rivedi la richiesta.", "AI settings changed. Review the request again.")
        case .draftContext: ("Contesto aggiuntivo, ad esempio opera o personaggio", "Additional context, such as a work or character")
        case .draftWords: ("Parole ottenute / minimo richiesto", "Words generated / requested minimum")
        case .draftTooShort: ("La bozza è più breve del minimo richiesto. Puoi usarla o chiedere una nuova bozza.", "The draft is shorter than requested. Use it or request another draft.")
        case .proofread: ("Correggi con AI", "Proofread with AI")
        case .proofreadSelection: ("Solo testo selezionato", "Selected text only")
        case .proofreadAll: ("Tutto il corpo dell’articolo", "Entire article body")
        case .reviewCorrection: ("Rivedi correzioni", "Review corrections")
        case .sendCorrection: ("Invia e correggi", "Send and proofread")
        case .applyCorrection: ("Applica correzioni", "Apply corrections")
        case .noEditableText: ("Seleziona del testo modificabile da correggere.", "Select editable text to proofread.")
        case .noCorrections: ("Il modello non ha proposto modifiche.", "The model proposed no changes.")
        case .correctionPrivateText: ("La richiesta contiene un percorso locale. Rimuovi il percorso o seleziona un altro passaggio.", "The request contains a local path. Remove the path or select a different passage.")
        }
    }
}

extension InterfaceText {
    func callAsFunction(_ key: EditorialKey) -> String {
        language.usesItalian ? key.copy.0 : key.copy.1
    }

    func alignment(_ value: StoryAlignment) -> String {
        switch value {
        case .left: self(.alignLeft)
        case .center: self(.alignCenter)
        case .right: self(.alignRight)
        case .justified: self(.justify)
        }
    }

    func placement(_ value: StoryImagePlacement) -> String {
        switch value {
        case .block: self(.fullWidth)
        case .left: self(.placeLeft)
        case .right: self(.placeRight)
        }
    }

    func pdfRowCount(_ count: Int) -> String {
        let amount = count.formatted(.number.locale(language.locale))
        if language.usesItalian { return amount + (count == 1 ? " riga tecnica" : " righe tecniche") }
        return amount + (count == 1 ? " print data row" : " print data rows")
    }

    var onlineDisabled: String {
        local("Invio online disattivato. Puoi abilitarlo in Impostazioni → AI remota.",
              "Online sending is off. You can enable it in Settings → Remote AI.")
    }

    func aiError(_ error: Error) -> String {
        if error is OnlineAccessError { return onlineDisabled }
        if let article = error as? ArticleError { return articleError(article) }
        if error is LocalCredential.Failure { return self(.keychainFailure) }
        if let local = error as? LocalAIError {
            switch local {
            case .credential, .inferenceKeyRequired: return self(.aiCredential)
            case .modelUnavailable: return self(.aiModelUnavailable)
            case .timedOut: return self(.aiTimeout)
            case .contextExceeded: return self(.aiInputTooLarge)
            case .invalidResponse: return self(.aiInvalidResponse)
            default: return self(.aiFailed)
            }
        }
        if let remote = error as? RemoteAIError {
            switch remote {
            case .credential: return self(.aiCredential)
            case .model: return self(.aiModelUnavailable)
            case .timedOut: return self(.aiTimeout)
            case .invalidResponse: return self(.aiInvalidResponse)
            case .contextExceeded: return self(.aiInputTooLarge)
            default: return self(.aiFailed)
            }
        }
        switch error as? DraftAIError {
        case .invalidDraft: return self(.aiInvalidResponse)
        case .requestTooLarge: return self(.aiInputTooLarge)
        case .privateText: return self(.correctionPrivateText)
        case .invalidRequestEdit: return self(.invalidRequestEdit)
        default: return self(.aiFailed)
        }
    }

    func articleError(_ error: ArticleError) -> String {
        switch error {
        case .invalidLink: self(.badLink)
        case .photoInArticle: self(.photoInArticle)
        case .staleRevision: self(.changedArticle)
        case .exportFailed: self(.pdfFailed)
        case .storyTooLarge: self(.capacityExceeded)
        default: self(.invalidArticle)
        }
    }
}
