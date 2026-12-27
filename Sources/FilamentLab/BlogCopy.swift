import Foundation
import FilamentLabPublishing

enum BlogKey {
    case blog, noArticles, selectArticle, moreReadings, year, allYears, undated, selectAll, includeOmissions, omissionsHint
    case authorHomepage, authorHomepageURL, authorHomepageHint, invalidAuthorHomepage, saveBlogSettings
    case openPagesSettings
    case preview, previewHint, buildingPreview, export, exported, pages
    case destination, owner, repository, branch, folder, accessToken, saveToken, forgetToken
    case history, noHistory, checkStatus, retryBuild, checkingPages, checkDestination, reviewBeforePages
    case confirmPublish, publish, publishMessage
}

extension InterfaceText {
    func blog(_ key: BlogKey) -> String {
        let copy: (String, String) = switch key {
        case .blog: ("Blog", "Blog")
        case .noArticles: ("Nessun articolo salvato", "No saved articles")
        case .selectArticle: ("Seleziona un articolo da includere.", "Select an article to include.")
        case .moreReadings: ("Mostra altre rilevazioni", "Show other readings")
        case .year: ("Anno", "Year")
        case .allYears: ("Tutti gli anni", "All years")
        case .undated: ("Data non disponibile", "Date unavailable")
        case .selectAll: ("Seleziona tutto", "Select all")
        case .includeOmissions: ("Includi «Cosa ti sei perso…»", "Include “What you missed…”")
        case .omissionsHint: ("Mostra nel blog titolo e data di stampa dei post non selezionati.",
                             "Show the titles and print dates of unselected posts on the blog.")
        case .authorHomepage: ("Pagina dell’autore", "Author homepage")
        case .authorHomepageURL: ("URL della pagina", "Homepage URL")
        case .authorHomepageHint: ("Il link è visibile dalla casetta nell’intestazione del blog.",
                                   "The home icon in the blog header links to this page.")
        case .invalidAuthorHomepage: ("Inserisci un indirizzo HTTPS valido.", "Enter a valid HTTPS address.")
        case .saveBlogSettings: ("Salva", "Save")
        case .openPagesSettings: ("Apri Impostazioni GitHub Pages", "Open GitHub Pages Settings")
        case .preview: ("Anteprima", "Preview")
        case .previewHint: ("Scegli gli articoli e genera l’anteprima del sito.", "Choose articles and generate the site preview.")
        case .buildingPreview: ("Preparazione dell’anteprima…", "Preparing preview…")
        case .export: ("Esporta sito…", "Export site…")
        case .exported: ("Sito esportato", "Site exported")
        case .pages: ("GitHub Pages", "GitHub Pages")
        case .destination: ("Destinazione", "Destination")
        case .owner: ("Utente o organizzazione", "User or organization")
        case .repository: ("Repository", "Repository")
        case .branch: ("Branch", "Branch")
        case .folder: ("Cartella Pages", "Pages folder")
        case .accessToken: ("Token di accesso", "Access token")
        case .saveToken: ("Salva nel portachiavi", "Save to Keychain")
        case .forgetToken: ("Rimuovi token…", "Remove token…")
        case .history: ("Cronologia delle pubblicazioni", "Publication history")
        case .noHistory: ("Nessuna pubblicazione registrata", "No recorded publications")
        case .checkStatus: ("Aggiorna stato", "Check status")
        case .retryBuild: ("Richiedi nuova build…", "Request another build…")
        case .checkingPages: ("Verifica in corso", "Checking")
        case .checkDestination: ("Verifica destinazione…", "Check destination…")
        case .reviewBeforePages: ("Genera prima l’anteprima dell’edizione.", "Generate the edition preview first.")
        case .confirmPublish: ("Pubblicare questa edizione?", "Publish this edition?")
        case .publish: ("Pubblica", "Publish")
        case .publishMessage: ("Controlla destinazione e contenuti. Le versioni inviate possono restare nella cronologia del repository.",
                               "Check the destination and content. Published versions can remain in repository history.")
        }
        return language.usesItalian ? copy.0 : copy.1
    }

    func pagesSettingsIssue(_ issue: PagesDestination.SettingsIssue) -> String {
        let copy: (String, String) = switch issue {
        case .ownerMissing: ("Indica il proprietario o usa il formato proprietario/repository.",
                             "Enter the owner or use the owner/repository format.")
        case .ownerInvalid: ("Il campo Utente o organizzazione richiede il nome del proprietario su GitHub.",
                             "Enter the GitHub owner name in the User or organization field.")
        case .repositoryMissing: ("Indica il repository da pubblicare.", "Enter the repository to publish.")
        case .repositoryInvalid: ("Usa il nome del repository, proprietario/repository o l’URL del repository su github.com.",
                                  "Use the repository name, owner/repository, or the repository URL on github.com.")
        case .ownerMismatch: ("Il proprietario indicato è diverso da quello nel campo Repository.",
                              "The owner differs from the one in the Repository field.")
        case .branchMissing: ("Indica il branch configurato in GitHub Pages.", "Enter the branch configured in GitHub Pages.")
        case .branchInvalid: ("Il nome del branch non è valido.", "The branch name is invalid.")
        }
        return language.usesItalian ? copy.0 : copy.1
    }

    func pagesCredentialStatus(_ presence: LocalCredential.Presence) -> String {
        let copy: (String, String) = switch presence {
        case .present: ("Token presente nel portachiavi.", "Token is in Keychain.")
        case .missing: ("Salva un token per il repository nel portachiavi.", "Save a token for the repository in Keychain.")
        case .unavailable: ("Il portachiavi non è accessibile.", "Keychain is unavailable.")
        }
        return language.usesItalian ? copy.0 : copy.1
    }

    func pagesStatus(_ status: PagesReceipt.Status) -> String {
        let copy: (String, String) = switch status {
        case .staged: ("Invio del commit da verificare", "Commit submission unconfirmed")
        case .submitted: ("Commit inviato, build in attesa", "Commit submitted, build pending")
        case .published: ("Pubblicato", "Published")
        case .failed: ("Build non riuscita", "Build failed")
        case .conflict: ("Branch modificato, invio non confermato", "Branch changed, submission unconfirmed")
        }
        return language.usesItalian ? copy.0 : copy.1
    }

    private func pagesAccessError(_ operation: PagesOperation, status: Int) -> (String, String) {
        if status == 401 {
            return ("GitHub ha rifiutato il token (HTTP 401). Verifica che sia attivo e salvalo in Impostazioni → GitHub Pages.",
                    "GitHub rejected the token (HTTP 401). Check that it is active and save it under Settings → GitHub Pages.")
        }
        let stage: (String, String) = switch operation {
        case .readSite: ("Leggere la configurazione Pages", "Read the Pages configuration")
        case .readBranch: ("Leggere il branch", "Read the branch")
        case .readRepository: ("Leggere i file del repository", "Read the repository files")
        case .uploadEdition: ("Caricare i file dell’edizione", "Upload the edition files")
        case .createCommit: ("Creare il commit", "Create the commit")
        case .updateBranch: ("Aggiornare il branch", "Update the branch")
        case .readBuilds: ("Leggere lo stato della build Pages", "Read the Pages build status")
        case .retryBuild: ("Richiedere una nuova build Pages", "Request another Pages build")
        }
        let guidance: (String, String) = switch operation {
        case .readSite:
            ("Controlla che Pages sia attivo e che il token includa il repository con Pages in lettura.",
             "Check that Pages is enabled and that the token includes the repository with Pages read access.")
        case .readBranch, .readRepository:
            ("Controlla branch, accesso al repository e permesso Contents.",
             "Check the branch, repository access, and Contents permission.")
        case .uploadEdition, .createCommit:
            ("Il token deve includere il repository con Contents in lettura e scrittura.",
             "The token must include the repository with Contents read and write access.")
        case .updateBranch:
            ("Controlla Contents in scrittura e le regole del branch. Consulta la cronologia prima di riprovare.",
             "Check Contents write access and branch rules. Check the publication history before retrying.")
        case .readBuilds:
            ("Controlla Pages in lettura e la cronologia. Il commit potrebbe essere già stato inviato.",
             "Check Pages read access and the publication history. The commit may already have been submitted.")
        case .retryBuild:
            ("Il token deve avere Pages in scrittura.",
             "The token needs Pages write access.")
        }
        return ("GitHub, HTTP \(status), operazione «\(stage.0)». \(guidance.0)",
                "GitHub, HTTP \(status), operation “\(stage.1)”. \(guidance.1)")
    }

    func blogError(_ error: Error) -> String {
        let copy: (String, String) = switch error as? BlogError {
        case .empty: ("Scegli almeno un articolo.", "Choose at least one article.")
        case .tooLarge: ("L’edizione supera i limiti di articoli, immagini o dimensione. Riduci la selezione.",
                         "The edition exceeds its article, image, or size limit. Reduce the selection.")
        case .photo: ("Una foto non può essere preparata per il sito. Verificala o deselezionala.",
                      "A photo could not be prepared for the site. Check or deselect it.")
        case .privateText: ("Un contenuto selezionato contiene un percorso locale. Correggi l’articolo o modifica la selezione.",
                            "Selected content contains a local path. Edit the article or change the selection.")
        case .stale: ("L’edizione è cambiata. Genera una nuova anteprima.", "The edition changed. Generate a new preview.")
        case .invalidDestination: ("Controlla utente, repository, branch e cartella Pages.",
                                   "Check the owner, repository, branch, and Pages folder.")
        case .destinationChanged: ("La sorgente Pages o il branch è cambiato. Controlla la destinazione e riprova.",
                                   "The Pages source or branch changed. Check the destination and try again.")
        case .unmanagedFiles: ("La cartella contiene file fuori dalla cronologia di Filament Lab. Scegli una sorgente vuota dedicata.",
                               "The folder contains files outside Filament Lab history. Choose an empty dedicated source.")
        case .authorization: ("Controlla il token salvato in Impostazioni → GitHub Pages.",
                              "Check the token saved under Settings → GitHub Pages.")
        case let .pagesAccess(operation, status): pagesAccessError(operation, status: status)
        case .service, .network: ("GitHub non ha confermato l’operazione. Controlla lo stato prima di riprovare.",
                                  "GitHub did not confirm the operation. Check its status before trying again.")
        case nil where error is LocalCredential.Failure:
            ("Accesso al portachiavi non riuscito.", "Keychain access failed.")
        case nil: (self.error(error), self.error(error))
        }
        return language.usesItalian ? copy.0 : copy.1
    }
}
