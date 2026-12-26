import FilamentLabAI
import FilamentLabCore

enum EditorialKey {
    case article, articleBody, unsaved, bold, italic, underline, fontSize, alignment, alignLeft, alignCenter, alignRight, justify
    case insertLink, linkHelp, apply, caption, placement, fullWidth, placeLeft, placeRight, insertAtCaret, moveToCaret
    case articleSources, sourceExcerpt, sourceLink, addSource, removeSource, clearSource
    case technicalSheet, preview, exportPDF, pdfFailed, discardArticle, discard, invalidArticle, badLink, photoInArticle
    case changedArticle, draftWithAI, provider, aiModel, localPort, keyStored, noKey, saveKey, forgetKey, apiKey
    case loadCatalog, selectModel, includeSources, permitSources, useVision, selectDraftPhotos, textOnly
    case reviewRequest, aiDestination, sendDraftRequest, chooseDraft, acceptDraft, noModelReturned
    case aiFailed, aiTimeout, aiCredential, aiModelUnavailable, aiVisionUnavailable, aiInvalidResponse, aiInputTooLarge
    case aiWorking, keychainFailure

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
        case .technicalSheet: ("Scheda tecnica in coda", "Technical sheet at end")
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
        case .useVision: ("Invia copie ridotte delle foto selezionate", "Send reduced copies of selected photos")
        case .selectDraftPhotos: ("Foto da suggerire nel testo", "Photos to suggest in the text")
        case .textOnly: ("Testo e didascalie", "Text and captions")
        case .reviewRequest: ("Rivedi richiesta", "Review request")
        case .aiDestination: ("Destinazione", "Destination")
        case .sendDraftRequest: ("Invia e genera", "Send and generate")
        case .chooseDraft: ("Proposta da revisionare", "Draft suggestion for review")
        case .acceptDraft: ("Sostituisci la bozza nell’editor", "Replace draft in the editor")
        case .noModelReturned: ("Nessun modello compatibile nel catalogo.", "No compatible models in the catalog.")
        case .aiFailed: ("Richiesta non riuscita. Controlla il provider e riprova.", "The request failed. Check the provider and try again.")
        case .aiTimeout: ("Il provider non ha risposto entro il limite.", "The provider did not respond in time.")
        case .aiCredential: ("Controlla la chiave configurata per il provider.", "Check the key for this provider.")
        case .aiModelUnavailable: ("Controlla ID modello, disponibilità e porta del servizio.", "Check the model ID, its availability, and the service port.")
        case .aiVisionUnavailable: ("Controlla che il modello supporti le foto, oppure usa solo il testo.", "Check image support for the model or use text only.")
        case .aiInvalidResponse: ("La risposta non è una bozza valida.", "The response is not a valid draft.")
        case .aiInputTooLarge: ("Riduci il testo o il numero di foto e riprova.", "Shorten the text or reduce the photo selection and try again.")
        case .aiWorking: ("Richiesta in corso…", "Request in progress…")
        case .keychainFailure: ("Impossibile aggiornare il portachiavi.", "Keychain could not be updated.")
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
