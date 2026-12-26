# Filament Lab · Modello di sicurezza / Security model

## Italiano

La build Review M1.1 gestisce dati e foto dell'archivio in locale.

[Archivio](#1-archivio) · [Foto e backup](#2-foto-e-backup) · [Rete e verifiche](#3-rete-e-verifiche)

### 1. Archivio

La Review ha un bundle ID e un container App Sandbox distinti. La radice dell'archivio è verificata come directory privata di proprietà dell'utente. Il lock impedisce due scrittori e SQLite/SwiftData usa uno store locale senza CloudKit. L'app controlla i file principali e i sidecar dello store, rifiuta i link e usa transazioni per salvataggi e ripristini. L'inserimento annullato resta nella bozza.

### 2. Foto e backup

Il pannello macOS concede accesso solo ai file selezionati. Le letture rifiutano file non regolari e collegamenti simbolici finali e misurano i byte. Image I/O verifica formato, numero di immagini e dimensioni prima di creare una miniatura. I limiti iniziali sono 16 MiB e 60 megapixel per foto, 12 foto per tentativo e 128 MiB per file di backup. Il budget di archivio riserva spazio per metadati e serializzazione. La configurazione viene validata all'avvio e, se corrotta o mancante, l'interfaccia segnala l'uso dei valori predefiniti.

Il ripristino accetta una struttura versionata senza percorsi di estrazione, verifica hash e relazioni, mostra i conteggi e chiede conferma. Prima della transazione salva un backup di recupero locale. Gli SHA-256 controllano l'integrità dei byte e non autenticano la provenienza del backup. Originali e backup possono contenere dati personali e metadati fotografici e restano leggibili al proprietario. Usare una destinazione privata.

### 3. Rete e verifiche

Il pacchetto Review abilita App Sandbox e la sola selezione utente di file in lettura/scrittura. In M1.1 l'app opera offline. Gli errori mostrati usano messaggi generici senza percorsi e l'app non registra contenuti dell'archivio. I test sintetici coprono persistenza, lock, link, convalida foto, annullamento di transazioni e backup corrotto. Campioni e note locali sono esclusi da Git e dai pacchetti. Per piattaforme, limiti residui e integrazioni future consultare il [piano](PLAN.md).

## English

The M1.1 Review build stores archive records and photos locally.

[Archive](#4-archive) · [Photos and backups](#5-photos-and-backups) · [Network and verification](#6-network-and-verification)

### 4. Archive

The Review build has a separate bundle ID and App Sandbox container. The archive root must be a private directory owned by the user. A lock prevents multiple writers and SQLite/SwiftData uses a local store with CloudKit disabled. The app checks store files and sidecars, rejects links, and uses transactions for saves and restores. Cancelling manual entry discards the draft.

### 5. Photos and backups

The macOS picker grants access to selected files. Reads reject non-regular files and final symlinks and count bytes. Image I/O checks format, image count, and dimensions before creating a thumbnail. Initial limits are 16 MiB and 60 megapixels per photo, 12 photos per attempt, and 128 MiB per backup file. The archive budget reserves space for metadata and serialization. Configuration is validated at launch. The app indicates when missing or corrupt configuration causes it to use defaults.

Restore accepts a versioned structure with no extraction paths, verifies hashes and relationships, shows counts, and asks for confirmation. It writes a local recovery backup before the transaction. SHA-256 checks byte integrity and does not authenticate backup provenance. Originals and backups may contain personal data and photo metadata and remain readable by the owner. Use a private destination.

### 6. Network and verification

The Review package enables App Sandbox and user-selected read/write file access. In M1.1 the app operates offline. User-facing errors omit paths and the app does not log archive content. Synthetic tests cover persistence, locking, links, photo validation, transaction rollback, and corrupt backups. Samples and local notes are excluded from Git and packages. See the [roadmap](PLAN.md) for platforms, limitations, and future integrations.
