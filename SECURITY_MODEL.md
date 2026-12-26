# Filament Lab · Modello di sicurezza / Security model

## Italiano

La Review di M2 gestisce dati, foto, allegati e articoli in locale. L'AI è facoltativa.

[Archivio](#1-archivio) · [Foto e backup](#2-foto-e-backup) · [Rete e verifiche](#3-rete-e-verifiche)

### 1. Archivio

La Review ha un bundle ID e un container App Sandbox distinti. La radice dell'archivio è verificata come directory privata di proprietà dell'utente. Il lock impedisce due scrittori e SQLite/SwiftData usa uno store locale senza CloudKit. L'app controlla i file principali e i sidecar dello store, rifiuta i link e usa transazioni per salvataggi e ripristini. L'inserimento annullato resta nella bozza.

L'eliminazione di un modello richiede una conferma per il modello e tutti i suoi tentativi, inclusi quelli archiviati. Modello, tentativi, foto e articoli associati sono eliminati dalla stessa transazione. Prima di procedere l'app ricontrolla il modello e l'insieme dei tentativi. Anche l’eliminazione di un singolo tentativo richiede conferma. La transazione rimuove il tentativo, le foto e l’articolo. Prima di procedere l’app ricontrolla il tentativo, le foto collegate e la revisione dell’articolo. La pulizia successiva interessa solo le copie gestite prive di riferimenti. Restano disponibili le copie condivise, gli originali esterni e i backup esistenti.

### 2. Foto e backup

Il pannello macOS concede accesso solo ai file selezionati. Le letture rifiutano file non regolari e collegamenti simbolici finali e misurano i byte. Image I/O verifica formato, numero di immagini e dimensioni prima di creare una miniatura. I limiti iniziali sono 16 MiB e 60 megapixel per foto, 12 foto per tentativo e 320 MiB per file di backup. Il budget di archivio riserva spazio per metadati e serializzazione. La configurazione viene validata all'avvio e, se corrotta o mancante, l'interfaccia segnala l'uso dei valori predefiniti.

Il ripristino accetta una struttura versionata senza percorsi di estrazione, verifica hash e relazioni, mostra i conteggi e chiede conferma. Prima della transazione salva un backup di recupero locale. Gli SHA-256 controllano l'integrità dei byte e non autenticano la provenienza del backup. Originali e backup possono contenere dati personali e metadati fotografici e restano leggibili al proprietario. Usare una destinazione privata.

**Allegati.** Lo staging copia i byte selezionati a blocchi in una directory privata e calcola SHA-256. I lettori usano la copia. I file possono pesare fino a 256 MiB e il lotto fino a 1 GiB per 24 file, con un limite temporale per file. La possibilità di salvare è vincolata dal budget complessivo del backup. Per 3MF il lettore ZIP32 controlla le intestazioni, i percorsi, le dimensioni, il rapporto di espansione e il CRC. Le voci vengono decompresse in memoria a blocchi per la verifica, senza estrarle sul filesystem. Sono escluse voci cifrate, ZIP64, link e relazioni di modello esterne. I riferimenti a risorse esterne, i contenitori annidati e DTD o entità XML non vengono risolti. G-code e file sconosciuti sono trattati come dati inerti.

Solo al salvataggio un originale viene promosso nella directory dell'archivio e collegato al tentativo. Byte identici condividono una copia fisica tra gli allegati. Il salvataggio fallito ritira le nuove copie. Riaprendo l'archivio, vengono rimossi gli staging residui e gli originali gestiti privi di riferimenti. Il backup v3 include originali, collegamenti e articoli. L'app accetta anche backup v1 e v2. La migrazione aggiunge gli articoli allo store. I link dell'editor e del PDF sono HTTP/HTTPS, senza credenziali incorporate. L'anteprima non carica risorse esterne.

Il precompilamento in Nuova stampa e Modifica tentativo usa valori univoci e unità riconosciute dei G-code e 3MF compatibili. Per la proposta della data si legge l’ultima modifica dal descrittore del file aperto in sola lettura. Il timestamp e la relativa provenienza restano nell’archivio privato e nei backup. Un avviso di variante 3MF consente la precompilazione dai dati di profilo validati separatamente. Le letture incomplete, danneggiate o malformate restano escluse. La provenienza del valore copiato si conserva nell'archivio e nel backup. Una sostituzione di un dato già inserito richiede una conferma distinta. Anteprima ed export PDF includono per default il solo articolo. I parametri di stampa del modulo vengono aggiunti soltanto se attivati e selezionati.

### 3. Rete e verifiche

La Review usa App Sandbox, file selezionati dall'utente e accesso di rete in uscita per i provider AI. Archivio, editor, PDF e backup funzionano offline. Gli interruttori locale e cloud sono indipendenti e partono spenti. Provider, modello, porta e lunghezza restano nelle preferenze locali. Le credenziali sono nel portachiavi con servizio distinto per bundle e provider, senza sincronizzazione. Chiavi, richieste e suggerimenti non accettati sono esclusi dal backup.

I client locali usano solo `127.0.0.1`, senza proxy o redirect. Ollama richiede cloud disattivato e un modello locale. Gli altri adattatori filtrano per modelli residenti secondo il contratto del servizio. Il servizio locale e i suoi log restano sotto il controllo dell'utente. I provider cloud usano host HTTPS predefiniti e rifiutano i redirect. **Carica modelli…** invia credenziali e parametri del catalogo, senza contenuti dell'archivio.

Per bozza e correzione la revisione è attiva inizialmente per AI locale e cloud. Mostra destinazione, modello, istruzioni e testo effettivo. Le modifiche a istruzioni e testo valgono per la singola richiesta, rispettano i limiti di dimensione e vengono controllate per percorsi locali e ID dei frammenti. Se la revisione è disattivata, il pulsante di invio indica la destinazione nella stessa schermata e richiede un’azione esplicita. Il payload è solo testuale e omette foto, didascalie, allegati e credenziali. Il filtro dei percorsi riconosce le radici locali comuni. Il testo libero può ancora contenere informazioni personali e va controllato prima dell'invio. Estratti e titoli delle fonti richiedono selezione e consenso separati. La correzione invia soltanto i frammenti modificabili nel perimetro scelto e blocca quelli con percorsi locali riconosciuti. Anteprima delle differenze e conferma precedono la sostituzione. Se cambia il documento, la correzione viene rifiutata. L'annullamento prima della conferma produce zero invii del testo. Dopo l'invio, il destinatario può aver già ricevuto il payload.

I limiti iniziali sono 16.000 byte di testo JSON, 60 frammenti per correzione, 256 KiB di risposta e 120 secondi per la generazione. L'AI non apre link, non abilita strumenti e non consulta il web. Rivedi le informazioni prodotte prima di salvarle. Gli errori sono sanitizzati e i client non registrano payload o chiavi. I test sintetici coprono migrazione, PDF, payload testuali, validazione e conservazione della formattazione durante la correzione. Campioni e note locali sono esclusi da Git e dai pacchetti. Per piattaforme e limiti consultare il [piano](PLAN.md).

## English

The M2 Review build stores archive records, photos, attachments, and articles locally. AI is optional.

[Archive](#4-archive) · [Photos and backups](#5-photos-and-backups) · [Network and verification](#6-network-and-verification)

### 4. Archive

The Review build has a separate bundle ID and App Sandbox container. The archive root must be a private directory owned by the user. A lock prevents multiple writers and SQLite/SwiftData uses a local store with CloudKit disabled. The app checks store files and sidecars, rejects links, and uses transactions for saves and restores. Cancelling manual entry discards the draft.

Deleting a model requires confirmation for the model and all its attempts, including archived ones. The model, attempts, associated photos, and articles are deleted in one transaction. The app checks the model and attempt set again before proceeding. Deleting a single attempt also requires confirmation. The transaction removes the attempt, photos, and article. The app rechecks the attempt, linked photos, and article revision before proceeding. Cleanup removes only unreferenced managed copies. Shared copies, external originals, and existing backups remain available.

### 5. Photos and backups

The macOS picker grants access to selected files. Reads reject non-regular files and final symlinks and count bytes. Image I/O checks format, image count, and dimensions before creating a thumbnail. Initial limits are 16 MiB and 60 megapixels per photo, 12 photos per attempt, and 320 MiB per backup file. The archive budget reserves space for metadata and serialization. Configuration is validated at launch. The app indicates when missing or corrupt configuration causes it to use defaults.

Restore accepts a versioned structure with no extraction paths, verifies hashes and relationships, shows counts, and asks for confirmation. It writes a local recovery backup before the transaction. SHA-256 checks byte integrity and does not authenticate backup provenance. Originals and backups may contain personal data and photo metadata and remain readable by the owner. Use a private destination.

**Attachments.** Staging copies selected bytes in chunks into a private directory and computes SHA-256. Readers inspect that copy. The limit is 256 MiB per file and 1 GiB per batch of 24 files, with a per-file time limit. Saving is also constrained by the aggregate backup budget. For 3MF the ZIP32 reader checks headers, paths, sizes, expansion ratios, and CRCs. Entries are decompressed in chunks for verification without extracting them to the filesystem. Encrypted entries, ZIP64, links, and external model relationships are rejected. External resource references, nested archives, and XML DTDs or entities are not resolved. G-code and unknown files are inert data.

Saving promotes an original into the archive and links it to an attempt. Identical bytes share one physical copy across attachments. Failed saves withdraw newly promoted copies. On reopening, residual staging files and unreferenced managed originals are removed. Backup v3 includes originals, links, and articles. The app also accepts v1 and v2 backups. Store migration adds articles. Editor and PDF links use HTTP/HTTPS without embedded credentials. Preview does not load external resources.

Prefilling in New print and Edit attempt uses unambiguous values and known units from compatible G-code and 3MF files. The suggested date comes from the last modification time of the file opened via its read-only descriptor. The timestamp and its provenance stay in the private archive and backups. A 3MF variant warning still permits prefilling from independently validated profile settings. Incomplete, damaged, or malformed reads are excluded. The archive and backup retain the provenance of each copied value. Replacing an entered setting requires separate confirmation. Preview and PDF export default to article content. Print settings from the form are included only after they are enabled and selected.

### 6. Network and verification

The Review build uses App Sandbox, user-selected file access, and outbound networking for AI providers. The archive, editor, PDF, and backup work offline. The local and cloud switches are independent and start disabled. Provider, model, port, and length preferences stay local. Keys are in Keychain under a service scoped to the bundle and provider, with syncing disabled. Keys, requests, and unapplied suggestions are excluded from backups.

Local clients use only `127.0.0.1` with proxies and redirects disabled. Ollama requires cloud features to be disabled and a local model. Other adapters filter for resident models using their service contracts. Users control the local service and its logs. Cloud providers use fixed HTTPS hosts and reject redirects. **Load models…** sends catalog credentials and parameters without archive content.

Request review for drafting and proofreading starts enabled for both local and cloud AI. It shows the destination, model, instructions, and actual text. Edits to instructions and text apply to a single request, obey size limits, and are checked for local paths and fragment IDs. When review is off, the destination appears on the same screen as the send button and sending requires an explicit action. The payload is text-only and omits photos, captions, attachments, and credentials. Common local path roots are filtered. Free text can still contain personal information, so review it before sending. Source excerpts and titles require separate selection and consent. Proofreading sends only editable fragments in the chosen scope and blocks fragments containing recognized local paths. Corrections can be applied after reviewing the differences. If the document changes, the correction is rejected. Cancelling before confirmation sends zero text requests. After sending, the recipient may already have received the payload.

Initial limits are 16,000 bytes of JSON text, 60 fragments per proofreading request, a 256 KiB response, and 120 seconds for generation. AI does not open links, enable tools, or browse the web. Review generated information before saving. Errors are sanitized and clients do not log payloads or keys. Synthetic tests cover migration, PDF, text-only payloads, response validation, and preservation of formatting during corrections. Samples and local notes are excluded from Git and packages. See the [roadmap](PLAN.md) for platforms and limitations.
