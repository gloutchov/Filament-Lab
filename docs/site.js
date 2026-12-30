"use strict";

const translations = {
  it: {
    skip: "Vai al contenuto",
    sections: "Sezioni della pagina",
    title: "Un diario per le tue stampe 3D.",
    lead: "Raccogli modelli, parametri e foto. Racconta come hai stampato, esporta un PDF o pubblica un’edizione del tuo diario.",
    download: "Download ultima release",
    archivePreview: "La finestra principale di Filament Lab con l’archivio dei modelli e i dettagli della stampa selezionata",
    archiveCaption: "L’archivio delle stampe con dati dimostrativi.",
    news: "Novità",
    geometryNewsTitle: "Anteprima 3D interattiva dei modelli",
    geometryNewsBody: "Apri un allegato STL, OBJ o GLB compatibile sul tuo Mac. Ruota il modello, usa lo zoom, controlla gli ingombri e lo stato della mesh e consulta il volume stimato quando la mesh lo consente.",
    geometryPreview: "Un ingranaggio dimostrativo nell’anteprima 3D dell’app, accanto agli ingombri e ai dati della mesh",
    geometryCaption: "Un modello dimostrativo nell’anteprima 3D di Filament Lab.",
    newsTitle: "Memoria 3D e chat AI",
    newsBody: "Collega articoli, tag e dati di stampa in una mappa 3D. Apri i tentativi dai nodi o chiedi alla chat AI locale di rispondere usando la wiki. Nel blog puoi includere gli articoli dei tentativi precedenti.",
    wikiPreview: "Mappa tridimensionale con nodi per stampe, tag, articoli e dati tecnici",
    wikiCaption: "La mappa 3D con stampe dimostrative.",
    archive: "Archivia ogni tentativo",
    archiveBody: "Tieni traccia delle stampe, anche di quelle fallite. Allega foto e leggi i parametri disponibili nei file G-code e 3MF compatibili.",
    geometryBody: "Apri l’anteprima 3D locale degli allegati STL, OBJ e GLB compatibili per controllare la mesh e gli ingombri.",
    comparisonBody: "Confronta i tentativi dello stesso modello, con foto, misure e stime dello slicer. Salva una nota di confronto sul tuo Mac.",
    write: "Scrivi con le foto",
    writeBody: "Conserva un articolo per tentativo, aggiungi didascalie ed esporta un PDF con i parametri che scegli.",
    share: "Pubblica un’edizione",
    shareBody: "Racconta il motivo per cui hai scelto quel soggetto, aggiungi i dati di stampa, esporta un sito statico offline o pubblicalo su una destinazione GitHub Pages che configuri tu",
    edition: "Dall’articolo al diario di stampa",
    editionBody: "Crea un Blog documentale delle tue stampe, come fosse un diario. La home mette in evidenza il post più recente e mostra gli estratti dei vari articoli.",
    editionCaption: "Un’edizione esportata e aperta da disco.",
    workspaceCaption: "Il Blog con articoli dimostrativi selezionati per l’anteprima.",
    workspace: "Il Blog con articoli selezionati e l’anteprima dell’edizione accanto",
    export: "Home statica del blog con post in evidenza, anteprime fotografiche e contatore",
    aiBody: "Genera una bozza testuale sulla tua stampa oppure correggi grammatica e stile di un passaggio o dell’intero articolo. Rivedi le correzioni prima di applicarle.",
    localAI: "Sul tuo Mac",
    cloudAI: "Cloud",
    privacyLocal: "L’archivio, i file originali e gli articoli restano sul tuo Mac.",
    privacyAI: "L’invio online è disattivato di default. Quando lo abiliti, rivedi il testo e la destinazione prima di approvare ogni condivisione con un provider AI remoto.",
    privacyBlog: "Prima di pubblicare il blog su GitHub Pages, controlla l’anteprima dell’edizione e conferma i contenuti che vuoi rendere pubblici.",
    manual: "Manuale d’uso",
    manualFile: "ISTRUZIONI.md",
    preferences: "Preferenze",
    features: "Funzionalità",
    personalHome: "Homepage personale",
    source: "Codice sorgente ↗",
    language: "Switch to English",
    light: "Passa al tema chiaro",
    dark: "Passa al tema scuro"
  },
  en: {
    skip: "Skip to content",
    sections: "Page sections",
    title: "A journal for your 3D prints.",
    lead: "Keep your models, print settings and photos together. Write about the process, export a PDF or publish an edition of your print journal.",
    download: "Download the latest release",
    archivePreview: "The main Filament Lab window with the model archive and selected print details",
    archiveCaption: "The print archive with sample data.",
    news: "What’s new",
    geometryNewsTitle: "Interactive 3D model preview",
    geometryNewsBody: "Open a compatible STL, OBJ, or GLB attachment on your Mac. Rotate and zoom the model, check its dimensions and mesh, and see an estimated volume when the mesh supports it.",
    geometryPreview: "A sample gear in the app’s 3D preview, beside its dimensions and mesh details",
    geometryCaption: "A sample model in Filament Lab’s 3D preview.",
    newsTitle: "3D memory and AI chat",
    newsBody: "Connect articles, tags, and print data in a 3D map. Open print attempts from the nodes or ask the local AI chat to answer from the wiki. Include articles about previous attempts in your blog.",
    wikiPreview: "Three-dimensional map with nodes for prints, tags, articles, and technical data",
    wikiCaption: "The 3D map with sample prints.",
    archive: "Archive each attempt",
    archiveBody: "Record what you printed, including failed attempts. Attach photos and read available settings from compatible G-code and 3MF files.",
    geometryBody: "Open local 3D previews of compatible STL, OBJ, and GLB attachments to check the mesh and model dimensions.",
    comparisonBody: "Compare attempts for the same model side by side, with photos, measurements, and slicer estimates. Save a comparison note on your Mac.",
    write: "Write with photos",
    writeBody: "Keep an article for each attempt, add captions and export a PDF with the print fields you choose.",
    share: "Publish an edition",
    shareBody: "Explain why you chose the subject, add your print settings, then export a static site offline or publish it to a GitHub Pages destination you configure.",
    edition: "From article to print journal",
    editionBody: "Build a blog that documents your prints like a journal. The homepage features the latest post and shows excerpts from the articles.",
    editionCaption: "An exported edition opened from disk.",
    workspaceCaption: "The Blog workspace with sample articles selected for preview.",
    workspace: "The Blog workspace with articles selected and the edition preview beside them",
    export: "Static blog homepage with a featured post, photo previews, and a post count",
    aiBody: "Generate a text draft about your print or polish the grammar and style of a passage or the entire article. Review the suggested changes before applying them.",
    localAI: "On your Mac",
    cloudAI: "Cloud",
    privacyLocal: "Your archive, original files and articles stay on your Mac.",
    privacyAI: "Online sending is off by default. When you enable it, review the text and destination before approving each request that shares content with a remote AI provider.",
    privacyBlog: "Before publishing your blog to GitHub Pages, review the edition preview and confirm what you want to make public.",
    manual: "User guide",
    manualFile: "INSTRUCTIONS.md",
    preferences: "Preferences",
    features: "Features",
    personalHome: "Personal homepage",
    source: "Source code ↗",
    language: "Passa all’italiano",
    light: "Switch to light theme",
    dark: "Switch to dark theme"
  }
};

const root = document.documentElement;
const archivePreview = document.querySelector("#archive-preview");
const wikiPreview = document.querySelector("#wiki-preview");
const geometryPreview = document.querySelector("#geometry-preview");
const editionPreview = document.querySelector("#edition-preview");
const languageButton = document.querySelector("#language");
const themeButton = document.querySelector("#theme");
const manualLink = document.querySelector("#manual-link");
const systemTheme = matchMedia("(prefers-color-scheme: dark)");

function read(key) {
  try { return localStorage.getItem(key); } catch { return null; }
}

function save(key, value) {
  try { localStorage.setItem(key, value); } catch { /* The current page still reflects the choice. */ }
}

const storedLanguage = read("filament.language");
const storedTheme = read("filament.theme");
let language = storedLanguage === "it" || storedLanguage === "en" ? storedLanguage
  : (/^it(?:-|$)/i.test(navigator.language) ? "it" : "en");
let theme = storedTheme === "light" || storedTheme === "dark" ? storedTheme : null;

function isDark() {
  return theme === "dark" || (theme === null && systemTheme.matches);
}

function updateAppearance() {
  const dark = isDark();
  themeButton.firstElementChild.textContent = dark ? "☀" : "☾";
  themeButton.setAttribute("aria-label", translations[language][dark ? "light" : "dark"]);
  if (theme) root.dataset.theme = theme;
}

function updateLanguage() {
  const strings = translations[language];
  root.lang = language;
  document.querySelectorAll("[data-copy]").forEach(node => { node.textContent = strings[node.dataset.copy]; });
  document.querySelectorAll("[data-alt]").forEach(node => { node.alt = strings[node.dataset.alt]; });
  document.querySelectorAll("[data-a11y]").forEach(node => {
    node.setAttribute("aria-label", strings[node.dataset.a11y]);
  });
  const image = "assets/archive-" + language + ".png";
  if (archivePreview.getAttribute("src") !== image) archivePreview.src = image;
  const wikiImage = "assets/wiki-" + language + ".png";
  if (wikiPreview.getAttribute("src") !== wikiImage) wikiPreview.src = wikiImage;
  const geometryImage = "assets/geometry-" + language + ".png";
  if (geometryPreview.getAttribute("src") !== geometryImage) geometryPreview.src = geometryImage;
  const editionImage = language === "it" ? "assets/exported-edition-it.jpg" : "assets/exported-edition.jpg";
  if (editionPreview.getAttribute("src") !== editionImage) editionPreview.src = editionImage;
  manualLink.href = new URL(strings.manualFile, manualLink.href).href;
  manualLink.hreflang = language;
  languageButton.textContent = language === "it" ? "EN" : "IT";
  languageButton.setAttribute("aria-label", strings.language);
  languageButton.lang = language === "it" ? "en" : "it";
  updateAppearance();
}

languageButton.addEventListener("click", () => {
  language = language === "it" ? "en" : "it";
  save("filament.language", language);
  updateLanguage();
});

themeButton.addEventListener("click", () => {
  theme = isDark() ? "light" : "dark";
  save("filament.theme", theme);
  updateAppearance();
});

systemTheme.addEventListener("change", updateAppearance);
updateLanguage();
