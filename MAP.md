# Filament Lab · Mappa / Map

## Italiano

Mappa della Review di M1.

```text
Filament-Lab/
|-- Package.swift              # Target SwiftPM, Swift 6, macOS 14
|-- Sources/
|   |-- FilamentLabCore/       # Modelli, tentativi, filtri, configurazione validata
|   |-- FilamentLabImport/     # Staging e lettori di formato con limiti
|   |-- FilamentLabStorage/    # SwiftData, lock, originali e backup
|   `-- FilamentLab/           # App SwiftUI, modali, localizzazione e risorse
|-- Tests/FilamentLabTests/    # Test sintetici per dominio, storage e backup
|-- config/                   # Info.plist ed entitlements per Review
|-- scripts/                  # Disegno icona e packaging ZIP arm64
|-- README.md                 # Avvio e sviluppo
|-- ISTRUZIONI.md               # Manuale italiano
|-- INSTRUCTIONS.md            # Manuale inglese
|-- SECURITY_MODEL.md         # Dati, foto, backup e permessi
|-- PLAN.md                    # C0 e roadmap
|-- AGENTS.md                  # Regole operative e approvazioni
|-- MAP.md                     # Mappa del repository
|-- LICENSE                    # Apache License 2.0
|-- VERSION                    # Versione canonica
|-- .gitignore                 # Esclusioni locali e build
|-- .build/                    # Cache di build, ignorata
|-- example/                   # Campioni locali, ignorati
`-- .local/                    # Nota M0 e verifiche locali, ignorate
```

`Sources/FilamentLab/Resources/app.config.json` è la configurazione canonica. Il packaging Review copia solo binario, configurazione, icona e licenza. Dati di avvio e backup sono esterni al repository.

## English

Repository map for the M1 Review build.

```text
Filament-Lab/
|-- Package.swift              # SwiftPM targets, Swift 6, macOS 14
|-- Sources/
|   |-- FilamentLabCore/       # Models, attempts, filters, validated configuration
|   |-- FilamentLabImport/     # Staging and bounded format readers
|   |-- FilamentLabStorage/    # SwiftData, locking, originals and backup
|   `-- FilamentLab/           # SwiftUI app, sheets, localization, resources
|-- Tests/FilamentLabTests/    # Synthetic domain, storage, and backup tests
|-- config/                   # Review Info.plist and entitlements
|-- scripts/                  # Icon renderer and arm64 ZIP packaging
|-- README.md                 # Getting started and development
|-- ISTRUZIONI.md               # Italian user guide
|-- INSTRUCTIONS.md            # English user guide
|-- SECURITY_MODEL.md         # Data, photos, backups, and permissions
|-- PLAN.md                    # C0 and roadmap
|-- AGENTS.md                  # Operating instructions and approvals
|-- MAP.md                     # Repository map
|-- LICENSE                    # Apache License 2.0
|-- VERSION                    # Canonical version
|-- .gitignore                 # Local and build exclusions
|-- .build/                    # Git-ignored build cache
|-- example/                   # Git-ignored local samples
`-- .local/                    # Git-ignored M0 notes and local checks
```

`Sources/FilamentLab/Resources/app.config.json` is the canonical configuration. Review packaging copies only the binary, configuration, icon, and license. Runtime data and backups live outside the repository.
