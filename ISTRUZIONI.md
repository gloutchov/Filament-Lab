# Filament Lab · Manuale utente

Guida alla Review di M2 per l’archivio, l'importazione e gli articoli delle stampe.

[Installazione](#1-installazione) · [Archivio](#2-archivio) · [Importazione](#3-importazione) · [Articolo e PDF](#4-articolo-e-pdf) · [Bozza AI](#5-bozza-ai) · [Backup e assistenza](#6-backup-e-assistenza)

## 1. Installazione

La build Review `0.2.0` è per Apple Silicon con target macOS 14. Verifica lo ZIP o il DMG rispetto a `SHA256SUMS.txt`. Estrai l’app dallo ZIP o copiala dal DMG in una cartella a tua scelta, quindi apri **Filament Lab Review.app**. Il pacchetto ha firma ad hoc e può essere segnalato da Gatekeeper. Usa soltanto pacchetti di cui hai verificato provenienza e hash. Per rimuovere l'app, sposta il bundle nel Cestino dopo aver esportato l'eventuale backup. L'archivio locale è nel container Review e resta distinto dall'app.

## 2. Archivio

Con **Nuova stampa** crea un modello o scegline uno esistente. Inserisci il titolo del modello, un tentativo e le eventuali foto. Usa **Data nota** per indicare se conosci la data. Stampante, materiale, produttore, colore, esito e parametri sono facoltativi. Per registrare una stampa storica puoi usare soltanto il titolo e le foto, con la data disattivata. Il pulsante **Annulla** scarta la bozza.

Dalla scheda del modello puoi aggiungere un tentativo, modificare un modello o un tentativo e archiviare le voci dal rispettivo menu azioni. Seleziona **Archiviati** per ritrovarle e ripristinarle. Cerca per parole nei dati del modello e del tentativo o filtra per stampante, materiale ed esito. Puoi cambiare lingua e tema in **Impostazioni**.

## 3. Importazione

In **Nuova stampa** o **Modifica tentativo**, usa **Importa file…** nella sezione **Allegati**. Apri la scheda di ciascun file per vedere formato, ruolo, valori, unità, provenienza e avvisi. Conferma i dati di ciascun allegato prima di salvare. I valori estratti restano nella scheda dell'allegato. I campi del modulo **Parametri inseriti a mano** si compilano separatamente.

Se ci sono valori diversi per lo stesso campo e ambito, verifica le fonti e usa **Correzione manuale** sulla voce pertinente. Il valore originale e l'avviso restano visibili. Le stime di Cura rimangono stime anche dopo la conferma. Un progetto 3MF non affettato può fornire profili senza durata o consumo.

Usa **Conserva come allegato inerte** per mantenere un file di cui il lettore non può confermare i dati. Rimuovi gli allegati non desiderati dalla bozza o annulla l'intero import. Gli originali sono copiati nell'archivio e byte identici sono conservati una sola volta tra gli allegati. Per le miniature dell'album del tentativo usa **Aggiungi foto…**.

## 4. Articolo e PDF

Al salvataggio di un nuovo tentativo si apre **Articolo**. Puoi riaprirlo dalla riga del tentativo. Modifica titolo e testo e usa la barra per grassetto, corsivo, sottolineatura, dimensione e allineamento. Per creare un link seleziona il testo e inserisci un indirizzo HTTP o HTTPS. Per rimuoverlo lascia l'indirizzo vuoto. L'editor accetta testo semplice dagli appunti.

Metti il cursore nel testo, apri **Foto**, seleziona una foto del tentativo, aggiungi la didascalia e scegli la posizione. Per spostarla, posiziona il cursore e usa **Sposta al cursore**. Per rimuoverla dall'articolo, selezionala nel testo e premi Canc. Prima di rimuovere dall'archivio una foto usata in un articolo, rimuovila dall'articolo e salva. Il PDF impagina le foto su righe proprie, con posizione laterale e didascalia.

**Anteprima** mostra lo stesso documento generato da **Esporta PDF…**. La scheda in coda usa i dati correnti del tentativo e le osservazioni confermate degli allegati. Mantiene distinti stime, profili, valori richiesti e correzioni. Per aggiornarla, modifica il tentativo e riapri l'articolo. **Salva** conserva la bozza. L’app chiede conferma quando chiudi con modifiche ancora da salvare.

## 5. Bozza AI

1. Apri **Bozza AI…**. Il provider predefinito è Ollama in modalità testuale. Scegli una porta locale e un modello già presente, per esempio `gemma3:4b` se disponibile. Per Ollama il servizio deve avere le funzioni cloud disattivate.
2. Puoi selezionare foto mantenendo l’input testuale. Il provider riceve identificativi temporanei e didascalie. Con **Invia copie ridotte delle foto selezionate**, un modello con visione riceve anche JPEG ricodificati.
3. Per il contesto storico, registra titoli ed estratti verificati in **Fonti**. Seleziona **Includi titoli ed estratti delle fonti** e conferma l'invio degli estratti nella revisione. Verifica le affermazioni e le fonti della bozza.
4. **Rivedi richiesta** mostra destinazione, modello, testo e copie delle foto che partiranno al clic su **Invia e genera**. Usa **Annulla** per tornare alla configurazione. Il catalogo è una richiesta separata con **Carica modelli…** e usa solo le credenziali eventualmente configurate.
5. Con **Sostituisci la bozza nell’editor** copi il risultato nell'editor. Puoi scartarlo o modificarlo e sei tu a salvare l'articolo.

| Provider | Testo | Foto |
|---|---|---|
| Ollama | Modelli locali già presenti | Modelli con supporto visione |
| LM Studio, Unsloth Studio, Colibrì, Strata | Modelli locali già caricati | Testo e didascalie |
| OpenAI, Gemini, Claude | Richiesta remota opzionale | Modelli compatibili |
| Grok | Richiesta remota opzionale | Testo e didascalie |

Per un provider remoto salva la tua chiave nel portachiavi dall'interfaccia. Unsloth Studio richiede una chiave per la sola inferenza. Il servizio locale si configura fuori da Filament Lab. **Carica modelli…** mostra quelli compatibili esposti dal servizio. Se la generazione o la visione fallisce, controlla il modello scelto e prova con meno testo o foto.

## 6. Backup e assistenza

Usa il menu **Backup** per esportare un file `.filamentbackup` in una cartella privata. Per ripristinarlo, scegli **Ripristina da backup…**, controlla i conteggi e conferma la sostituzione. L'app salva una copia dell'archivio precedente prima di sostituirlo. Le copie di recupero `before-restore-*.filamentbackup` si trovano nella cartella dati dell'app, dentro **Library/Application Support/Filament Lab Review** nel container Review.

I backup v3 includono dati, foto originali, allegati, correzioni e articoli. Puoi recuperare i backup v1 e v2 nella Review M2. Prima di aggiornare la Review, conserva un backup della versione precedente in caso di ritorno a M1. Se un file è corrotto o non supportato, la verifica blocca il ripristino. Chiudi eventuali altre istanze se l'archivio risulta già aperto. Vedi il [modello di sicurezza](SECURITY_MODEL.md) e il [piano](PLAN.md).
