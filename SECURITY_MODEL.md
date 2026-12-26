# Filament Lab · Modello di sicurezza / Security model

## Italiano

La baseline documenta i confini attuali del progetto e le verifiche di sicurezza previste per l'archivio.

[Baseline](#1-baseline) · [Archivio e backup](#2-archivio-e-backup) · [Rete e verifiche](#3-rete-e-verifiche)

### 1. Baseline

`example/` e `.local/` sono esclusi da Git. Gli ignore coprono anche le estensioni comuni di foto, modelli e file di stampa. Prima di ogni commit si verificano anche i file effettivamente tracciati e in staging. Le prove e i pacchetti useranno risorse sintetiche o asset del progetto espressamente approvati.

### 2. Archivio e backup

In M1.1 l'app avrà una radice privata e distinta per la Review. Le foto entreranno tramite selezione esplicita, con validazione e limiti di byte e pixel. Il ripristino dovrà validare schema, percorsi e integrità del contenuto prima di sostituire l'archivio, con conferma esplicita e un punto di ritorno. Dati e backup resteranno locali e leggibili dall'utente, secondo i permessi del filesystem.

### 3. Rete e verifiche

Il flusso di archivio è progettato per l'uso offline. Configurazioni personali e credenziali appartengono al profilo locale e al Keychain quando saranno introdotte le integrazioni. I controlli previsti includono limiti dei file, rifiuto dei collegamenti e dei percorsi non autorizzati, annullamento senza modifiche alla libreria e rifiuto di backup corrotti prima del ripristino. I file di stampa sono input inerti. Per stato, limiti e consenso alla rete consultare il [piano](PLAN.md).

## English

This baseline records the project's current boundaries and the planned archive security checks.

[Baseline](#4-baseline) · [Archive and backups](#5-archive-and-backups) · [Network and verification](#6-network-and-verification)

### 4. Baseline

`example/` and `.local/` are excluded from Git. Ignore rules also cover common photo, model, and print file extensions. Each commit is preceded by a check of the actual tracked and staged files. Tests and packages will use synthetic resources or expressly approved project assets.

### 5. Archive and backups

In M1.1 the app will use a private archive root, separate from the Review build's root. Photos will come from explicit selection, with validation and byte and pixel limits. Restore must validate the schema, paths, and content integrity before replacing an archive, with explicit confirmation and a recovery point. Data and backups will remain local and readable by the user under filesystem permissions.

### 6. Network and verification

The archive workflow is designed for offline use. Personal settings and credentials belong in the local profile and Keychain when integrations are introduced. Planned checks cover file limits, rejecting links and unauthorized paths, cancellation without changes to the archive, and rejecting corrupt backups before restore. Print files are inert input. See the [roadmap](PLAN.md) for status, limits, and network consent.
