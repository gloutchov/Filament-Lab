# Filament Lab · Modello di sicurezza / Security model

## Italiano

La Review di M1 gestisce dati, foto e allegati dell'archivio in locale.

[Archivio](#1-archivio) · [Foto e backup](#2-foto-e-backup) · [Rete e verifiche](#3-rete-e-verifiche)

### 1. Archivio

La Review ha un bundle ID e un container App Sandbox distinti. La radice dell'archivio è verificata come directory privata di proprietà dell'utente. Il lock impedisce due scrittori e SQLite/SwiftData usa uno store locale senza CloudKit. L'app controlla i file principali e i sidecar dello store, rifiuta i link e usa transazioni per salvataggi e ripristini. L'inserimento annullato resta nella bozza.

### 2. Foto e backup

Il pannello macOS concede accesso solo ai file selezionati. Le letture rifiutano file non regolari e collegamenti simbolici finali e misurano i byte. Image I/O verifica formato, numero di immagini e dimensioni prima di creare una miniatura. I limiti iniziali sono 16 MiB e 60 megapixel per foto, 12 foto per tentativo e 320 MiB per file di backup. Il budget di archivio riserva spazio per metadati e serializzazione. La configurazione viene validata all'avvio e, se corrotta o mancante, l'interfaccia segnala l'uso dei valori predefiniti.

Il ripristino accetta una struttura versionata senza percorsi di estrazione, verifica hash e relazioni, mostra i conteggi e chiede conferma. Prima della transazione salva un backup di recupero locale. Gli SHA-256 controllano l'integrità dei byte e non autenticano la provenienza del backup. Originali e backup possono contenere dati personali e metadati fotografici e restano leggibili al proprietario. Usare una destinazione privata.

**Allegati.** Lo staging copia i byte selezionati a blocchi in una directory privata e calcola SHA-256. I lettori usano la copia. I file possono pesare fino a 256 MiB e il lotto fino a 1 GiB per 24 file, con un limite temporale per file. La possibilità di salvare è vincolata dal budget complessivo del backup. Per 3MF il lettore ZIP32 controlla le intestazioni, i percorsi, le dimensioni, il rapporto di espansione e il CRC. Le voci vengono decompresse in memoria a blocchi per la verifica, senza estrarle sul filesystem. Sono escluse voci cifrate, ZIP64, link e relazioni di modello esterne. I riferimenti a risorse esterne, i contenitori annidati e DTD o entità XML non vengono risolti. G-code e file sconosciuti sono trattati come dati inerti.

Solo al salvataggio un originale viene promosso nella directory dell'archivio e collegato al tentativo. Byte identici condividono una copia fisica tra gli allegati. Il salvataggio fallito ritira le nuove copie. Riaprendo l'archivio, vengono rimossi gli staging residui e gli originali gestiti privi di riferimenti. Il backup v2 include originali e collegamenti. L'app verifica anche i backup v1 di M1.1.

### 3. Rete e verifiche

Il pacchetto Review abilita App Sandbox e la sola selezione utente di file in lettura/scrittura. In M1 l'app opera offline. Gli errori mostrati usano messaggi generici senza percorsi e l'app non registra contenuti dell'archivio. I test sintetici coprono persistenza, lock, link, convalida foto, lettori, annullamento, rollback e backup corrotti. Campioni e note locali sono esclusi da Git e dai pacchetti. Per piattaforme, limiti residui e integrazioni future consultare il [piano](PLAN.md).

## English

The M1 Review build stores archive records, photos, and attachments locally.

[Archive](#4-archive) · [Photos and backups](#5-photos-and-backups) · [Network and verification](#6-network-and-verification)

### 4. Archive

The Review build has a separate bundle ID and App Sandbox container. The archive root must be a private directory owned by the user. A lock prevents multiple writers and SQLite/SwiftData uses a local store with CloudKit disabled. The app checks store files and sidecars, rejects links, and uses transactions for saves and restores. Cancelling manual entry discards the draft.

### 5. Photos and backups

The macOS picker grants access to selected files. Reads reject non-regular files and final symlinks and count bytes. Image I/O checks format, image count, and dimensions before creating a thumbnail. Initial limits are 16 MiB and 60 megapixels per photo, 12 photos per attempt, and 320 MiB per backup file. The archive budget reserves space for metadata and serialization. Configuration is validated at launch. The app indicates when missing or corrupt configuration causes it to use defaults.

Restore accepts a versioned structure with no extraction paths, verifies hashes and relationships, shows counts, and asks for confirmation. It writes a local recovery backup before the transaction. SHA-256 checks byte integrity and does not authenticate backup provenance. Originals and backups may contain personal data and photo metadata and remain readable by the owner. Use a private destination.

**Attachments.** Staging copies selected bytes in chunks into a private directory and computes SHA-256. Readers inspect that copy. The limit is 256 MiB per file and 1 GiB per batch of 24 files, with a per-file time limit. Saving is also constrained by the aggregate backup budget. For 3MF the ZIP32 reader checks headers, paths, sizes, expansion ratios, and CRCs. Entries are decompressed in chunks for verification without extracting them to the filesystem. Encrypted entries, ZIP64, links, and external model relationships are rejected. External resource references, nested archives, and XML DTDs or entities are not resolved. G-code and unknown files are inert data.

Saving promotes an original into the archive and links it to an attempt. Identical bytes share one physical copy across attachments. Failed saves withdraw newly promoted copies. On reopening, residual staging files and unreferenced managed originals are removed. Backup v2 includes originals and links. The app also validates v1 backups from M1.1.

### 6. Network and verification

The Review package enables App Sandbox and user-selected read/write file access. In M1 the app operates offline. User-facing errors omit paths and the app does not log archive content. Synthetic tests cover persistence, locking, links, photo validation, parsers, cancellation, rollback, and corrupt backups. Samples and local notes are excluded from Git and packages. See the [roadmap](PLAN.md) for platforms, limitations, and future integrations.
