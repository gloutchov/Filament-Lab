"use strict";

const translations = {
  it: {
    title: "Un diario per le tue stampe 3D.",
    platform: "macOS · Apple Silicon",
    lead: "Raccogli modelli, parametri e foto. Racconta come hai stampato, esporta un PDF o pubblica un’edizione del tuo diario.",
    download: "Download su GitHub ↗",
    manual: "Manuale utente ↗",
    availability: "Review 0.3.0 · I pacchetti saranno disponibili su GitHub alla prima release.",
    workspaceCaption: "Il Blog con articoli sintetici selezionati per l’anteprima.",
    archive: "Archivia ogni tentativo",
    archiveBody: "Tieni traccia delle stampe, anche di quelle fallite. Allega foto e leggi i parametri disponibili nei file G-code e 3MF compatibili.",
    write: "Scrivi con le foto",
    writeBody: "Conserva un articolo per tentativo, aggiungi didascalie ed esporta un PDF con i parametri che scegli.",
    share: "Pubblica un’edizione",
    shareBody: "Controlla l’anteprima, esporta un sito statico offline o pubblicalo su una destinazione GitHub Pages che configuri tu.",
    edition: "Dall’articolo al diario di stampa",
    editionBody: "La home mette in evidenza il post più recente e mostra gli estratti. Apri un post per leggere l’articolo completo e vedere foto e parametri scelti.",
    editionCaption: "Un’edizione esportata e aperta da disco.",
    workspace: "Il Blog con articoli selezionati e l’anteprima dell’edizione accanto",
    export: "Home statica del blog con post in evidenza, anteprime fotografiche e contatore",
    preferences: "Preferenze",
    features: "Funzionalità",
    home: "Homepage personale",
    source: "Codice sorgente ↗",
    language: "Switch to English",
    light: "Passa al tema chiaro",
    dark: "Passa al tema scuro",
    manualFile: "ISTRUZIONI.md"
  },
  en: {
    title: "A journal for your 3D prints.",
    platform: "macOS · Apple Silicon",
    lead: "Keep your models, print settings and photos together. Write about the process, export a PDF or publish an edition of your print journal.",
    download: "Downloads on GitHub ↗",
    manual: "User guide ↗",
    availability: "Review 0.3.0 · Packages become available on GitHub with the first release.",
    workspaceCaption: "The Blog workspace with synthetic articles selected for preview.",
    archive: "Archive each attempt",
    archiveBody: "Record what you printed, including failed attempts. Attach photos and read available settings from compatible G-code and 3MF files.",
    write: "Write with photos",
    writeBody: "Keep an article for each attempt, add captions and export a PDF with the print fields you choose.",
    share: "Publish an edition",
    shareBody: "Preview your articles, export a static site offline or publish it to a GitHub Pages destination you configure.",
    edition: "From article to print journal",
    editionBody: "The homepage highlights the newest post and shows excerpts. Open a post for the full article, photos, and any selected print settings.",
    editionCaption: "An exported edition opened from disk.",
    workspace: "The Blog workspace with articles selected and the edition preview beside them",
    export: "Static blog homepage with a featured post, photo previews, and a post count",
    preferences: "Preferences",
    features: "Features",
    home: "Personal homepage",
    source: "Source code ↗",
    language: "Passa all’italiano",
    light: "Switch to light theme",
    dark: "Switch to dark theme",
    manualFile: "INSTRUCTIONS.md"
  }
};

const root = document.documentElement;
const languageButton = document.querySelector("#language");
const themeButton = document.querySelector("#theme");
const systemTheme = matchMedia("(prefers-color-scheme: dark)");
const manualBase = "https://github.com/gloutchov/Filament-Lab/blob/main/";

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

function updateAppearance() {
  const dark = theme === "dark" || (theme === null && systemTheme.matches);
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
  document.querySelector("#manual").href = manualBase + strings.manualFile;
  languageButton.textContent = language === "it" ? "EN" : "IT";
  languageButton.setAttribute("aria-label", strings.language);
  updateAppearance();
}

languageButton.addEventListener("click", () => {
  language = language === "it" ? "en" : "it";
  save("filament.language", language);
  updateLanguage();
});

themeButton.addEventListener("click", () => {
  const dark = theme === "dark" || (theme === null && systemTheme.matches);
  theme = dark ? "light" : "dark";
  save("filament.theme", theme);
  updateAppearance();
});

systemTheme.addEventListener("change", updateAppearance);
updateLanguage();
