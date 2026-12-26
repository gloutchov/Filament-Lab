# Filament Lab · Modello di sicurezza / Security model

## Italiano

La Review di M2 gestisce dati, foto, allegati e articoli in locale. L'AI è facoltativa.

[Archivio](#1-archivio) · [Foto e backup](#2-foto-e-backup) · [Rete e verifiche](#3-rete-e-verifiche)

### 1. Archivio

La Review ha un bundle ID e un container App Sandbox distinti. La radice dell'archivio è verificata come directory privata di proprietà dell'utente. Il lock impedisce due scrittori e SQLite/SwiftData usa uno store locale senza CloudKit. L'app controlla i file principali e i sidecar dello store, rifiuta i link e usa transazioni per salvataggi e ripristini. L'inserimento annullato resta nella bozza.

### 2. Foto e backup

Il pannello macOS concede accesso solo ai file selezionati. Le letture rifiutano file non regolari e collegamenti simbolici finali e misurano i byte. Image I/O verifica formato, numero di immagini e dimensioni prima di creare una miniatura. I limiti iniziali sono 16 MiB e 60 megapixel per foto, 12 foto per tentativo e 320 MiB per file di backup. Il budget di archivio riserva spazio per metadati e serializzazione. La configurazione viene validata all'avvio e, se corrotta o mancante, l'interfaccia segnala l'uso dei valori predefiniti.

Il ripristino accetta una struttura versionata senza percorsi di estrazione, verifica hash e relazioni, mostra i conteggi e chiede conferma. Prima della transazione salva un backup di recupero locale. Gli SHA-256 controllano l'integrità dei byte e non autenticano la provenienza del backup. Originali e backup possono contenere dati personali e metadati fotografici e restano leggibili al proprietario. Usare una destinazione privata.

**Allegati.** Lo staging copia i byte selezionati a blocchi in una directory privata e calcola SHA-256. I lettori usano la copia. I file possono pesare fino a 256 MiB e il lotto fino a 1 GiB per 24 file, con un limite temporale per file. La possibilità di salvare è vincolata dal budget complessivo del backup. Per 3MF il lettore ZIP32 controlla le intestazioni, i percorsi, le dimensioni, il rapporto di espansione e il CRC. Le voci vengono decompresse in memoria a blocchi per la verifica, senza estrarle sul filesystem. Sono escluse voci cifrate, ZIP64, link e relazioni di modello esterne. I riferimenti a risorse esterne, i contenitori annidati e DTD o entità XML non vengono risolti. G-code e file sconosciuti sono trattati come dati inerti.

Solo al salvataggio un originale viene promosso nella directory dell'archivio e collegato al tentativo. Byte identici condividono una copia fisica tra gli allegati. Il salvataggio fallito ritira le nuove copie. Riaprendo l'archivio, vengono rimossi gli staging residui e gli originali gestiti privi di riferimenti. Il backup v3 include originali, collegamenti e articoli. L'app accetta anche backup v1 e v2. La migrazione aggiunge gli articoli allo store. I link dell'editor e del PDF sono HTTP/HTTPS, senza credenziali incorporate. L'anteprima non carica risorse esterne.

### 3. Rete e verifiche

La Review usa App Sandbox, file selezionati dall'utente e accesso di rete in uscita per i provider AI. Archivio, editor, PDF e backup funzionano offline. La configurazione dell'AI comincia con Ollama e testo. Solo **Carica modelli…** e **Invia e genera** avviano richieste AI. Le credenziali sono nel portachiavi con servizio distinto per bundle e provider, senza sincronizzazione. Preferenze modello e porta sono locali. Chiavi, bozze AI non accettate e richieste non entrano nel backup.

I client locali usano solo `127.0.0.1`, senza proxy o redirect. Ollama richiede cloud disattivato e un modello locale. Gli altri adattatori filtrano per modelli residenti secondo il contratto del servizio. Il servizio locale, la sua configurazione e gli eventuali log restano sotto il controllo dell'utente. I provider remoti usano host HTTPS predefiniti e rifiutano i redirect. Il catalogo invia la chiave e i parametri del catalogo, senza contenuti dell'archivio.

Per generare, la revisione mostra destinazione, modello, istruzioni, dati selezionati e copie effettive delle foto. Filament Lab usa identificativi temporanei e didascalie. Allegati, nomi dei file e credenziali non sono campi del prompt. Il filtro dei percorsi riconosce le radici locali comuni. Il testo libero può ancora contenere informazioni personali, quindi va controllato prima dell'invio. Estratti e titoli delle fonti richiedono selezione e consenso separati. La generazione non apre link, non abilita strumenti e non consulta il web. L'annullamento prima di **Invia e genera** produce zero invii della bozza. Dopo l'invio, il destinatario può aver già ricevuto il payload.

Con la visione l'app applica l'orientamento, ricodifica in JPEG e rimuove segmenti applicativi e commenti. Accetta solo una scansione baseline con marcatori strutturali e verifica l'assenza di dizionari EXIF/GPS/IPTC/TIFF. Anche localhost riceve solo queste copie. I limiti iniziali sono 6 foto da 1.200 pixel sul lato maggiore e 512 KiB ciascuna, 16.000 byte di testo JSON, 256 KiB di risposta e 120 secondi per la generazione. I pixel possono contenere informazioni visibili. Una risposta formalmente valida può riportare affermazioni inesatte. Rivedi il suggerimento in editor prima di salvarlo.

Gli errori sono sanitizzati e i client non registrano payload o chiavi. I test sintetici coprono migrazione, PDF, validazione delle bozze e immagini derivate nei trasporti simulati. Campioni e note locali sono esclusi da Git e dai pacchetti. Per stato del collaudo, piattaforme e limiti consultare il [piano](PLAN.md).


## English

The M2 Review build stores archive records, photos, attachments, and articles locally. AI is optional.

[Archive](#4-archive) · [Photos and backups](#5-photos-and-backups) · [Network and verification](#6-network-and-verification)

### 4. Archive

The Review build has a separate bundle ID and App Sandbox container. The archive root must be a private directory owned by the user. A lock prevents multiple writers and SQLite/SwiftData uses a local store with CloudKit disabled. The app checks store files and sidecars, rejects links, and uses transactions for saves and restores. Cancelling manual entry discards the draft.

### 5. Photos and backups

The macOS picker grants access to selected files. Reads reject non-regular files and final symlinks and count bytes. Image I/O checks format, image count, and dimensions before creating a thumbnail. Initial limits are 16 MiB and 60 megapixels per photo, 12 photos per attempt, and 320 MiB per backup file. The archive budget reserves space for metadata and serialization. Configuration is validated at launch. The app indicates when missing or corrupt configuration causes it to use defaults.

Restore accepts a versioned structure with no extraction paths, verifies hashes and relationships, shows counts, and asks for confirmation. It writes a local recovery backup before the transaction. SHA-256 checks byte integrity and does not authenticate backup provenance. Originals and backups may contain personal data and photo metadata and remain readable by the owner. Use a private destination.

**Attachments.** Staging copies selected bytes in chunks into a private directory and computes SHA-256. Readers inspect that copy. The limit is 256 MiB per file and 1 GiB per batch of 24 files, with a per-file time limit. Saving is also constrained by the aggregate backup budget. For 3MF the ZIP32 reader checks headers, paths, sizes, expansion ratios, and CRCs. Entries are decompressed in chunks for verification without extracting them to the filesystem. Encrypted entries, ZIP64, links, and external model relationships are rejected. External resource references, nested archives, and XML DTDs or entities are not resolved. G-code and unknown files are inert data.

Saving promotes an original into the archive and links it to an attempt. Identical bytes share one physical copy across attachments. Failed saves withdraw newly promoted copies. On reopening, residual staging files and unreferenced managed originals are removed. Backup v3 includes originals, links, and articles. The app also accepts v1 and v2 backups. Store migration adds articles. Editor and PDF links use HTTP/HTTPS without embedded credentials. Preview does not load external resources.

### 6. Network and verification

The Review build uses App Sandbox, user-selected file access, and outbound networking for AI providers. The archive, editor, PDF, and backup work offline. AI setup starts with Ollama and text. Only **Load models…** and **Send and generate** start AI requests. Keys are in Keychain under a service scoped to the bundle and provider, with syncing disabled. Model and port preferences stay local. Keys, unapplied AI suggestions, and request data are excluded from backups.

Local clients use only `127.0.0.1` with proxies and redirects disabled. Ollama requires cloud features to be disabled and a local model. Other adapters filter for resident models using their service contracts. Users control the local service, its configuration, and any logs. Remote providers use fixed HTTPS hosts and reject redirects. Catalog requests send the key and catalog parameters without archive content.

Before generation, review shows the destination, model, instructions, selected data, and the actual image copies. Filament Lab uses temporary IDs and captions. Attachments, filenames, and credentials are excluded as prompt fields. Common local path roots are filtered. Free text can still contain personal information, so review it before sending. Source excerpts and titles require separate selection and consent. Generation does not open links, enable tools, or browse the web. Cancelling before **Send and generate** sends zero draft requests. After sending, the recipient may already have received the payload.

In vision mode, the app applies orientation, re-encodes JPEGs, and strips application segments and comments. It accepts a single baseline scan with structural markers and verifies that EXIF/GPS/IPTC/TIFF dictionaries are absent. Localhost receives the same derived copies. Initial limits are 6 images at 1,200 pixels on the longest side and 512 KiB each, 16,000 bytes of JSON text, a 256 KiB response, and 120 seconds for generation. The image pixels may disclose visible information. A formally valid response can still make inaccurate claims. Review the suggestion in the editor before saving.

Errors are sanitized and clients do not log payloads or keys. Synthetic tests cover migration, PDF, draft validation, and derived image bytes in simulated transports. Samples and local notes are excluded from Git and packages. See the [roadmap](PLAN.md) for verification status, platforms, and limits.
