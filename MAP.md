# Filament Lab · Mappa / Map

## Italiano

Mappa di Filament Lab 0.11.1.

```text
Filament-Lab/
|-- Package.swift              # Target SwiftPM, Swift 6, macOS 14
|-- Sources/
|   |-- FilamentLabCore/       # Modelli, tentativi, precompilamento, confronto, fonti e ricerca della wiki, proiezione PDF e configurazione
|   |-- FilamentLabImport/     # Staging, lettori di formato con limiti e analisi mesh STL, OBJ e GLB
|   |-- FilamentLabStorage/    # SwiftData, migrazione, eliminazione, originali, articoli, note di confronto, compatibilità wiki, download (OriginalDownload.swift), pubblicazione locale esclusiva (ExclusiveFileExport.swift) backup incrementale v6 e trasferimento verificato (ArchiveRelocation.swift, ArchiveExportSource.swift)
|   |-- FilamentLabDocument/   # Editor AppKit, layout testo/foto, correzione e PDF
|   |-- FilamentLabPublishing/ # Proiezione pubblica, template BlogPages, tema locale theme.css, immagini, staging, export e PagesPublisher
|   |-- FilamentLabAI/         # Richieste editoriali, prompt della bozza sul soggetto (SubjectDraftPrompt.swift), chat, tag, client AI e cataloghi
|   `-- FilamentLab/           # App SwiftUI, posizione archivio (ArchiveLocations.swift, ArchiveLocationPreferences.swift), ricerca nell’archivio (ArchiveSearchField.swift), pulsante download (OriginalDownloadButton.swift), confronto, anteprima locale delle mesh (GeometryPreviewSheet.swift e GeometryScene.swift), Memoria 3D con barra laterale (MemoryMap.swift) e camera SceneKit (MemoryMapScene.swift), chat, revisione tag, modali, contenuto PDF, impostazioni AI, localizzazione, Keychain e risorse
|-- Tests/FilamentLabTests/    # Test sintetici per dominio, confronto, wiki e citazioni, storage, backup, download originali, PDF, contratti AI, Blog e simulazioni Pages
|-- docs/                     # Landing bilingue e asset sintetici
|   |-- CNAME                 # Dominio della landing su GitHub Pages
|   |-- index.html           # Presentazione, novità, funzionalità, AI Inside e Privacy First
|   |-- site.js, styles.css   # Lingua, tema e layout responsive con fondi di sezione
|   |-- section-navigation.js # Scorrimento delle ancore, cronologia e movimento ridotto
|   `-- assets/               # Schermate IT/EN di archivio, mappa e anteprima 3D con dati sintetici, esempi del blog e favicon
|-- config/                   # Template Info.plist ed entitlements App Sandbox, inclusi bookmark con ambito di sicurezza
|-- scripts/                  # Icona e build-review.sh per Review e release arm64
|-- README.md                 # Avvio e sviluppo
|-- ISTRUZIONI.md               # Manuale italiano
|-- INSTRUCTIONS.md            # Manuale inglese
|-- SECURITY_MODEL.md         # Dati, foto, backup e permessi
|-- PLAN.md                    # Checkpoint e roadmap
|-- AGENTS.md                  # Regole operative e approvazioni
|-- MAP.md                     # Mappa del repository
|-- LICENSE                    # Apache License 2.0
|-- NOTICE                     # Dream Atlas v0.23.0, Apache-2.0
|-- VERSION                    # Versione canonica
|-- .gitignore                 # Esclusioni locali e build
|-- .build/                    # Cache di build, ignorata
|-- dist/                      # Output di collaudo e release, ignorato
|-- example/                   # Campioni locali, ignorati
`-- .local/                    # Nota M0 e verifiche locali, ignorate
```

`Sources/FilamentLab/Resources/app.config.json` è la configurazione canonica. Il packaging copia solo binario, configurazione, icona, logo e stile del blog, licenza e attribuzioni. Dati di avvio, backup e ricevute Pages sono esterni al repository.

## English

Repository map for Filament Lab 0.11.1.

```text
Filament-Lab/
|-- Package.swift              # SwiftPM targets, Swift 6, macOS 14
|-- Sources/
|   |-- FilamentLabCore/       # Models, attempts, prefilling, comparison, wiki sources and retrieval, PDF projection, and configuration
|   |-- FilamentLabImport/     # Staging, bounded readers, and STL, OBJ, and GLB mesh analysis
|   |-- FilamentLabStorage/    # SwiftData, migration, deletion, originals, articles, comparison notes, wiki compatibility, downloads (OriginalDownload.swift), exclusive local export (ExclusiveFileExport.swift), incremental v6 backup and verified relocation (ArchiveRelocation.swift, ArchiveExportSource.swift)
|   |-- FilamentLabDocument/   # AppKit editor, text/photo layout, proofreading, and PDF
|   |-- FilamentLabPublishing/ # Public projection, BlogPages templates, local theme.css, images, staging, export, and PagesPublisher
|   |-- FilamentLabAI/         # Editorial requests, subject-focused draft prompt (SubjectDraftPrompt.swift), chat, tags, AI clients, and catalogs
|   `-- FilamentLab/           # SwiftUI app, archive location (ArchiveLocations.swift, ArchiveLocationPreferences.swift), archive search (ArchiveSearchField.swift), download button (OriginalDownloadButton.swift), comparison, local mesh preview (GeometryPreviewSheet.swift and GeometryScene.swift), memory map sidebar (MemoryMap.swift) and SceneKit camera (MemoryMapScene.swift), chat, tag review, sheets, PDF content, AI settings, localization, Keychain, resources
|-- Tests/FilamentLabTests/    # Synthetic domain, comparison, wiki and citations, storage, backup, original downloads, PDF, AI contracts, Blog, and simulated Pages
|-- docs/                     # Bilingual landing page and synthetic assets
|   |-- CNAME                 # Landing domain on GitHub Pages
|   |-- index.html           # Introduction, what’s new, features, AI Inside, and Privacy First
|   |-- site.js, styles.css   # Language, theme, and responsive section styling
|   |-- section-navigation.js # Anchor scrolling, browser history, and reduced motion
|   `-- assets/               # IT/EN screenshots of the archive, map and 3D preview with sample data, blog examples, and favicons
|-- config/                   # Info.plist template and App Sandbox entitlements, including scoped bookmarks
|-- scripts/                  # Icon renderer and build-review.sh for arm64 Review and release
|-- README.md                 # Getting started and development
|-- ISTRUZIONI.md               # Italian user guide
|-- INSTRUCTIONS.md            # English user guide
|-- SECURITY_MODEL.md         # Data, photos, backups, and permissions
|-- PLAN.md                    # Checkpoints and roadmap
|-- AGENTS.md                  # Operating instructions and approvals
|-- MAP.md                     # Repository map
|-- LICENSE                    # Apache License 2.0
|-- NOTICE                     # Dream Atlas v0.23.0, Apache-2.0
|-- VERSION                    # Canonical version
|-- .gitignore                 # Local and build exclusions
|-- .build/                    # Git-ignored build cache
|-- dist/                      # Review and release output, Git-ignored
|-- example/                   # Git-ignored local samples
`-- .local/                    # Git-ignored M0 notes and local checks
```

`Sources/FilamentLab/Resources/app.config.json` is the canonical configuration. Packaging copies only the binary, configuration, icon, blog logo and stylesheet, license, and attribution. Runtime data, backups, and Pages receipts live outside the repository.
