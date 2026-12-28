import Foundation
import FilamentLabCore

enum WikiKey {
    case title, chat, pages, sources, notes, log, ingest, verify, export, search, ask, question, send
    case empty, noActiveEvidence, noMatch, noSelection, noAI, selectionHelp, queryHelp, budget, differing, stale
    case recipes, failures, openQuestions, noteTitle, noteBody, addNote, editNote, deleteNote, deleteWiki
    case noNotes, noEvents, noSources, current, changed, archived, removed, attempts, outgoing, saveSources
}

extension InterfaceText {
    func wiki(_ key: WikiKey) -> String {
        switch key {
        case .title: local("Taccuino tecnico", "Technical notebook")
        case .chat: local("Chat", "Chat")
        case .pages: local("Wiki", "Wiki")
        case .sources: local("Fonti", "Sources")
        case .notes: local("Note", "Notes")
        case .log: local("Registro", "Log")
        case .ingest: local("Integra tentativi…", "Add attempt sources…")
        case .verify: local("Verifica fonti", "Check sources")
        case .export: local("Esporta wiki…", "Export wiki…")
        case .search: local("Cerca", "Search")
        case .ask: local("Chat locale…", "Local chat…")
        case .question: local("Domanda sui tentativi", "Question about the attempts")
        case .send: local("Invia al modello locale", "Send to local model")
        case .empty: local("Integra almeno un tentativo per cominciare.", "Add at least one attempt source to begin.")
        case .noActiveEvidence: local("Questo modello non ha tentativi attivi con dati utilizzabili.", "This model has no active attempts with usable data.")
        case .noMatch: local("I tentativi attivi di questo modello non contengono dati pertinenti alla domanda.", "The active attempts for this model contain no data relevant to this question.")
        case .noSelection: local("Il modello ha restituito una selezione vuota. Qui sotto trovi i riscontri dell’archivio.", "The model returned an empty selection. The archive matches are shown below.")
        case .noAI: local("Per usare la chat, configura e attiva un modello in Impostazioni → AI locale.", "To use the chat, configure and enable a model in Settings → Local AI.")
        case .selectionHelp: local("Seleziona le revisioni da conservare. Le fonti già integrate restano consultabili.", "Select the revisions to keep. Previously added sources remain available.")
        case .queryHelp: local("Cerca nei tentativi attivi di questo modello. Prova «Quanto ci ha messo?» o «Riassumi i tentativi».", "Search this model’s active attempts. Try “How long did it take?” or “Summarize the attempts.”")
        case .budget: local("Alcuni risultati superano il limite. Restringi la domanda per esaminarli.", "Some results exceed the limit. Narrow the question to review them.")
        case .differing: local("Valori diversi nelle fonti. Controlla unità, ambito e tipo di evidenza.", "Sources have different values. Check the units, scope, and evidence type.")
        case .stale: local("L’archivio è cambiato. Ripeti la ricerca con le fonti attuali.", "The archive changed. Search again using the current sources.")
        case .recipes: local("Tentativi riusciti", "Successful attempts")
        case .failures: local("Problemi e tentativi incompleti", "Problems and incomplete attempts")
        case .openQuestions: local("Confronti e dati discordanti", "Comparisons and differing data")
        case .noteTitle: local("Titolo della nota", "Note title")
        case .noteBody: local("Nota in Markdown", "Markdown note")
        case .addNote: local("Nuova nota…", "New note…")
        case .editNote: local("Modifica nota…", "Edit note…")
        case .deleteNote: local("Elimina nota", "Delete note")
        case .deleteWiki: local("Verranno eliminati anche il taccuino, le fonti salvate e il registro di questo modello.", "The notebook, saved sources, and log for this model will also be deleted.")
        case .noNotes: local("Nessuna nota in questo taccuino.", "This notebook has no notes.")
        case .noEvents: local("Il registro è vuoto.", "The log is empty.")
        case .noSources: local("Nessuna fonte in questa sezione.", "There are no sources in this section.")
        case .current: local("Attuale", "Current")
        case .changed: local("Sostituita o da aggiornare", "Superseded or needs updating")
        case .archived: local("Tentativo archiviato", "Archived attempt")
        case .removed: local("Tentativo rimosso", "Removed attempt")
        case .attempts: local("Tentativi", "Attempts")
        case .outgoing: local("Contenuto della richiesta", "Request content")
        case .saveSources: local("Salva nota e fonti", "Save note and sources")
        }
    }

    func wikiStatus(_ status: WikiSourceStatus) -> String {
        switch status {
        case .current: wiki(.current)
        case .changed: wiki(.changed)
        case .archived: wiki(.archived)
        case .removed: wiki(.removed)
        }
    }

    func wikiTopic(_ topic: WikiTopic) -> String {
        switch topic {
        case .printer: self(.printer)
        case .material: self(.material)
        case .color: self(.color)
        case .outcome: self(.outcome)
        case .supports: self(.supports)
        case .observation: self(.observations)
        case .comparison: comparison(.note)
        default:
            if let measurement = PrintMeasurement(rawValue: topic.rawValue) {
                self(measurement.label).components(separatedBy: " (").first ?? topic.rawValue
            } else { topic.rawValue }
        }
    }

    func wikiBasis(_ basis: WikiFact.Basis) -> String {
        switch basis {
        case .recorded: local("Registrato", "Recorded")
        case .unspecified: comparison(.unknownBasis)
        case .measured: comparison(.measured)
        case .estimate: comparison(.enteredEstimate)
        case .profile: local("Profilo", "Profile")
        case .setpoint: local("Setpoint", "Setpoint")
        case .slicerEstimate: local("Stima dello slicer", "Slicer estimate")
        case .unavailable: comparison(.sourceUnavailable)
        case .note: wiki(.notes)
        }
    }

    func wikiValue(_ fact: WikiFact) -> String {
        if fact.topic == .outcome, let outcome = PrintOutcome(rawValue: fact.value) { return self.outcome(outcome) }
        if fact.topic == .supports { return self(fact.value == "true" ? .yes : .no) }
        let value: String
        if PrintMeasurement(rawValue: fact.topic.rawValue) != nil, let number = Double(fact.value) {
            value = number.formatted(.number.precision(.significantDigits(1...15)).locale(language.locale))
        } else {
            value = fact.value
        }
        return [value, fact.unit].filter { !$0.isEmpty }.joined(separator: " ")
    }

    func wikiEvent(_ event: WikiEvent.Kind) -> String {
        switch event {
        case .ingest: local("Integrazione fonti", "Added sources")
        case .query: local("Ricerca di evidenze", "Evidence search")
        case .maintenance: wiki(.verify)
        case .note: local("Nota salvata", "Saved note")
        case .deleteNote: wiki(.deleteNote)
        }
    }
}
