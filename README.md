# Filament Lab

## Italiano

Filament Lab è un'app macOS gratuita e open source per archiviare stampe 3D. Filament Lab consente di comporre un blog da articoli selezionati, esportare un sito statico e pubblicare su una destinazione GitHub Pages configurata dall’utente. Archivio, importazione, editor, PDF, backup ed export del sito funzionano offline. Bozze e correzioni AI sono facoltative. Configura i percorsi testuali separati nelle schede **AI locale** e **AI remota** di Impostazioni. L’invio online parte disattivato anche per GitHub Pages.

[Stato](#1-stato) · [Primo avvio](#2-primo-avvio) · [Sviluppo](#3-sviluppo)

### 1. Stato

Versione `0.11.1`, licenza [Apache-2.0](LICENSE). Pacchetti per Apple Silicon, con target macOS 14. Sono supportati STL binario e ASCII, OBJ poligonale e GLB 2.0 statico per l’anteprima 3D locale. L’app legge anche G-code Cura/Marlin, 3MF Creality Print e JPEG. Il confronto affianca i tentativi dello stesso modello, con foto, parametri e note salvate in locale. La memoria 3D collega articoli, tag e dati di stampa. La chat locale risponde usando la wiki e permette di aprire i tentativi citati. Il blog può collegare gli articoli dei tentativi precedenti. L’anteprima mostra ingombri, controlli della mesh e una stima del volume per una singola superficie chiusa compatibile. Il backup v6 scrive gli asset progressivamente su disco, senza il precedente tetto complessivo di 320 MiB; legge anche i backup legacy v1–v5. Le attribuzioni dell’editor e dei client AI sono in [NOTICE](NOTICE).

### 2. Primo avvio

Nella barra laterale la ricerca è sotto **Attivi / Archiviati / Tutti**. La finestra **Blog** si può ridimensionare in larghezza e altezza.

In **Impostazioni → Generali → Posizione dell’archivio** puoi scegliere un’altra cartella su un volume locale. L’app verifica la copia di database, foto e allegati prima di usarla e conserva l’archivio precedente.

Usa **Scarica originale…** nei dettagli di un allegato, accanto ad **Anteprima 3D** quando disponibile. Il pulsante sotto ciascuna foto salva una copia originale nella cartella scelta.

In **Blog**, attiva **Dati di stampa per tutti i post** per includere le schede tecniche di ogni articolo, con dati del tentativo e parametri, mantenendo le esclusioni individuali. Prima di pubblicare con **Blog → GitHub Pages**, controlla i titoli dei post, il numero di file e il peso in MB dell’edizione.

Il tema del blog si ispira al disegno tecnico, con un post in evidenza, una griglia di copertine e schede tecniche negli articoli. Si adatta al tema chiaro o scuro del visitatore. La landing usa una griglia da disegno tecnico e fondi distinti per sezione. Dai link nell’header, lo scorrimento parte rapido e rallenta prima di fermarsi sulla sezione scelta. Con il movimento ridotto, la sezione si raggiunge subito.

**Bozza AI…** racconta il soggetto della stampa con un tono familiare. Puoi indicare, per esempio, la serie e la versione dell’astronave che hai riprodotto.

Aprire **Filament Lab** e scegliere **Nuova stampa**. Inserire un modello o selezionarne uno esistente, aggiungere un tentativo con eventuali foto e file. I G-code e 3MF compatibili possono precompilare i parametri. Confermare i metadati degli allegati e salvare. Al salvataggio si apre l’articolo del tentativo. Per riaprirlo, usa **Articolo** nella scheda della stampa. Apri **Blog** dalla barra strumenti per selezionare gli articoli per anno di stampa e vedere l’anteprima della home e dei singoli post. Le schede **Blog** e **GitHub Pages** delle Impostazioni contengono le rispettive configurazioni. Dalla scheda del modello usa **Confronta tentativi** per scegliere un riferimento e verificare quali differenze sono confrontabili. Per installazione, uso dell’editor, provider compatibili e ripristino consultare il [manuale italiano](ISTRUZIONI.md).

### 3. Sviluppo

Servono Xcode con Swift 6 e macOS. Il progetto usa SwiftPM, SwiftUI e SwiftData. Eseguire i test e generare il pacchetto Review con:

```sh
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" swift test --build-system native --disable-sandbox \
  --cache-path .build/swiftpm-cache --config-path .build/swiftpm-config --security-path .build/swiftpm-security
bash scripts/build-review.sh
```

Per preparare il pacchetto di distribuzione usa `./scripts/build-review.sh --release`. Entrambe le modalità producono ZIP, DMG con collegamento ad Applicazioni e checksum SHA-256. I bundle hanno firma ad hoc e sono privi di notarizzazione. La modalità Review usa un profilo isolato. La configurazione è in [app.config.json](Sources/FilamentLab/Resources/app.config.json). La [landing](docs/index.html) include schermate con dati sintetici. Consultare il [piano](PLAN.md), la [mappa](MAP.md), il [modello di sicurezza](SECURITY_MODEL.md) e le [regole operative](AGENTS.md).

## English

Filament Lab is a free and open-source macOS app for archiving 3D prints. Filament Lab lets you compose a blog from selected articles, export a static site, and publish to a GitHub Pages destination you configure. The archive, import, editor, PDF, backup, and site export work offline. AI drafting and proofreading are optional. Configure the text-only routes separately under **Local AI** and **Remote AI** in Settings. Online sending defaults to off for remote AI and GitHub Pages.

[Status](#1-status) · [Getting started](#2-getting-started) · [Development](#3-development)

### 1. Status

Version `0.11.1`, under the [Apache-2.0 license](LICENSE). Packages target Apple Silicon, with macOS 14 as the deployment target. Local 3D preview supports binary and ASCII STL, polygonal OBJ, and static GLB 2.0. The archive also reads Cura/Marlin G-code, Creality Print 3MF, and JPEG. Compare attempts for the same model side by side, with photos, settings, and locally saved notes. The 3D memory map connects articles, tags, and print data. The local chat answers from the wiki and links to the supporting attempts. The blog can link to articles about earlier attempts. The preview shows model dimensions, mesh checks, and an estimated volume for a qualifying single closed surface. Backup v6 writes assets incrementally to disk without the previous aggregate 320 MiB ceiling and reads legacy v1–v5 backups. See [NOTICE](NOTICE) for editor and AI client attribution.

### 2. Getting started

In the sidebar, search sits below **Active / Archived / All**. The **Blog** window can be resized in width and height.

In **Settings → General → Archive location**, choose a different folder on a local volume. The app verifies the copied database, photos, and attachments before using them and keeps the previous archive.

Use **Download original…** in an attachment’s details, next to **3D preview** when available. The button below each photo saves an original copy to the selected folder.

In **Blog**, enable **Print data for all posts** to include each article’s technical sheet with attempt data and settings, retaining individual exclusions. Before publishing with **Blog → GitHub Pages**, review the edition’s post titles, file count, and size in MB.

The blog theme draws on technical drafting, with a featured post, a grid of covers, and technical sheets in articles. It adapts to the visitor’s light or dark appearance. The landing page uses a drafting grid and a distinct background for each section. Its header links scroll quickly and ease into the selected section. With reduced motion enabled, navigation goes straight to the section.

**AI draft…** writes about the depicted subject in a friendly tone. For example, you can name the show and identify the version of the starship you modeled.

Open **Filament Lab** and choose **New print**. Create or select a model, add an attempt with optional photographs and files. Compatible G-code and 3MF files can prefill print settings. Confirm the attachment metadata and save. Saving opens the article for the attempt. Use **Article** on the attempt row to reopen it. Open **Blog** from the toolbar to select articles by print year and preview the homepage and individual posts. The **Blog** and **GitHub Pages** tabs in Settings contain their respective settings. From the model page, use **Compare attempts** to select a reference and see which differences can be compared. For installation, editing, compatible providers, and restore, see the [English user guide](INSTRUCTIONS.md).

### 3. Development

Requires Xcode with Swift 6 and macOS. The project uses SwiftPM, SwiftUI, and SwiftData. Run the tests and create the Review package with:

```sh
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" swift test --build-system native --disable-sandbox \
  --cache-path .build/swiftpm-cache --config-path .build/swiftpm-config --security-path .build/swiftpm-security
bash scripts/build-review.sh
```

Use `./scripts/build-review.sh --release` to prepare distribution packages. Both modes produce a ZIP, a DMG with an Applications link, and SHA-256 checksums. The bundles are ad hoc signed without notarization. Review mode uses an isolated profile. See [app.config.json](Sources/FilamentLab/Resources/app.config.json) for configuration. The [landing page](docs/index.html) shows screenshots with synthetic data. See the [roadmap](PLAN.md), [repository map](MAP.md), [security model](SECURITY_MODEL.md), and [operating instructions](AGENTS.md).
