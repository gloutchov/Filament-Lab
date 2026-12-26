# Filament Lab

## Italiano

Filament Lab è un'app macOS gratuita e open source per archiviare stampe 3D. La build Review M1.1 registra modelli e tentativi con inserimento manuale, fotografie e parametri facoltativi. Include ricerca, filtri, archiviazione e backup offline.

[Stato](#1-stato) · [Primo avvio](#2-primo-avvio) · [Sviluppo](#3-sviluppo)

### 1. Stato

Versione di collaudo `0.1.0`, licenza [Apache-2.0](LICENSE). Prima Review per Apple Silicon, deployment target macOS 14. L'estrazione dai file di stampa, la comparazione dedicata e il flusso editoriale appartengono alle milestone successive.

### 2. Primo avvio

Aprire **Filament Lab Review** e scegliere **Nuova stampa**. Inserire un modello o selezionarne uno esistente, aggiungere un tentativo e le eventuali fotografie, poi salvare. I campi mancanti restano sconosciuti. Preferenze di lingua e tema si regolano da **Impostazioni**. Per installazione, filtri, archivio e ripristino consultare il [manuale italiano](ISTRUZIONI.md).

### 3. Sviluppo

Servono Xcode con Swift 6 e macOS. Il progetto usa SwiftPM, SwiftUI e SwiftData. Eseguire i test e generare il pacchetto Review con:

```sh
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" swift test --build-system native --disable-sandbox \
  --cache-path .build/swiftpm-cache --config-path .build/swiftpm-config --security-path .build/swiftpm-security
bash scripts/build-review.sh
```

La Review è firmata ad hoc, senza notarizzazione, e genera ZIP e checksum SHA-256 per il collaudo locale. La configurazione è in [app.config.json](Sources/FilamentLab/Resources/app.config.json). Consultare il [piano](PLAN.md), la [mappa](MAP.md), il [modello di sicurezza](SECURITY_MODEL.md) e le [regole operative](AGENTS.md).

## English

Filament Lab is a free and open-source macOS app for archiving 3D prints. The M1.1 Review build records models and attempts with manual entry, photographs, and optional settings. It includes offline search, filters, archiving, and backups.

[Status](#1-status) · [Getting started](#2-getting-started) · [Development](#3-development)

### 1. Status

Review version `0.1.0`, under the [Apache-2.0 license](LICENSE). This first Review build targets Apple Silicon, with macOS 14 as its deployment target. Print file metadata extraction, dedicated comparisons, and the editorial workflow are planned for later milestones.

### 2. Getting started

Open **Filament Lab Review** and choose **New print**. Create or select a model, add an attempt and optional photographs, then save. Missing fields remain unknown. Change language and appearance in **Settings**. For installation, filters, archiving, and restore, see the [English user guide](INSTRUCTIONS.md).

### 3. Development

Requires Xcode with Swift 6 and macOS. The project uses SwiftPM, SwiftUI, and SwiftData. Run the tests and create the Review package with:

```sh
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" swift test --build-system native --disable-sandbox \
  --cache-path .build/swiftpm-cache --config-path .build/swiftpm-config --security-path .build/swiftpm-security
bash scripts/build-review.sh
```

The Review build is ad hoc signed, without notarization, and produces a ZIP and SHA-256 checksum for local testing. See [app.config.json](Sources/FilamentLab/Resources/app.config.json) for configuration. See the [roadmap](PLAN.md), [repository map](MAP.md), [security model](SECURITY_MODEL.md), and [operating instructions](AGENTS.md).
