# Filament Lab · Manuale utente

Guida alla Review di M1 per l'archivio e l'importazione delle stampe.

[Installazione](#1-installazione) · [Archivio](#2-archivio) · [Importazione](#3-importazione) · [Backup e assistenza](#4-backup-e-assistenza)

## 1. Installazione

La build Review `0.1.0` è per Apple Silicon con target macOS 14. Verifica lo ZIP rispetto a `SHA256SUMS.txt`, estrai **Filament Lab Review.app** e aprilo. Il pacchetto ha firma ad hoc e può essere segnalato da Gatekeeper. Usa soltanto pacchetti di cui hai verificato provenienza e hash. Per rimuovere l'app, sposta il bundle nel Cestino dopo aver esportato l'eventuale backup. L'archivio locale è nel container Review e resta distinto dall'app.

## 2. Archivio

Con **Nuova stampa** crea un modello o scegline uno esistente. Inserisci il titolo del modello, un tentativo e le eventuali foto. Usa **Data nota** per indicare se conosci la data. Stampante, materiale, produttore, colore, esito e parametri sono facoltativi. Per registrare una stampa storica puoi usare soltanto il titolo e le foto, con la data disattivata. Il pulsante **Annulla** scarta la bozza.

Dalla scheda del modello puoi aggiungere un tentativo, modificare un modello o un tentativo e archiviare le voci dal rispettivo menu azioni. Seleziona **Archiviati** per ritrovarle e ripristinarle. Cerca per parole nei dati del modello e del tentativo o filtra per stampante, materiale ed esito. Puoi cambiare lingua e tema in **Impostazioni**.

## 3. Importazione

In **Nuova stampa** o **Modifica tentativo**, usa **Importa file…** nella sezione **Allegati**. Apri la scheda di ciascun file per vedere formato, ruolo, valori, unità, provenienza e avvisi. Conferma i dati di ciascun allegato prima di salvare. I valori estratti restano nella scheda dell'allegato. I campi del modulo **Parametri inseriti a mano** si compilano separatamente.

Se ci sono valori diversi per lo stesso campo e ambito, verifica le fonti e usa **Correzione manuale** sulla voce pertinente. Il valore originale e l'avviso restano visibili. Le stime di Cura rimangono stime anche dopo la conferma. Un progetto 3MF non affettato può fornire profili senza durata o consumo.

Usa **Conserva come allegato inerte** per mantenere un file di cui il lettore non può confermare i dati. Rimuovi gli allegati non desiderati dalla bozza o annulla l'intero import. Gli originali sono copiati nell'archivio e byte identici sono conservati una sola volta tra gli allegati. Per le miniature dell'album del tentativo usa **Aggiungi foto…**.

## 4. Backup e assistenza

Usa il menu **Backup** per esportare un file `.filamentbackup` in una cartella privata. Per ripristinarlo, scegli **Ripristina da backup…**, controlla i conteggi e conferma la sostituzione. L'app salva una copia dell'archivio precedente prima di sostituirlo. Le copie di recupero `before-restore-*.filamentbackup` si trovano nella cartella dati dell'app, dentro **Library/Application Support/Filament Lab Review** nel container Review.

I backup includono dati, foto originali, allegati e correzioni. I backup della Review M1.1 si possono ripristinare nella Review di M1. Se devi tornare alla build M1.1, usa un archivio o un backup M1.1 precedente all'aggiunta degli allegati. Se un file è corrotto o non supportato, la verifica blocca il ripristino. Chiudi eventuali altre istanze se l'archivio risulta già aperto. Vedi il [modello di sicurezza](SECURITY_MODEL.md) e il [piano](PLAN.md).
