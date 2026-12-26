# Filament Lab · Manuale utente

Guida alla build Review M1.1 per l'inserimento manuale delle stampe.

[Installazione](#1-installazione) · [Archivio](#2-archivio) · [Backup e assistenza](#3-backup-e-assistenza)

## 1. Installazione

La build Review `0.1.0` è per Apple Silicon con target macOS 14. Verifica lo ZIP rispetto a `SHA256SUMS.txt`, estrai **Filament Lab Review.app** e aprilo. Il pacchetto ha firma ad hoc e può essere segnalato da Gatekeeper. Usa soltanto pacchetti di cui hai verificato provenienza e hash. Per rimuovere l'app, sposta il bundle nel Cestino dopo aver esportato l'eventuale backup. L'archivio locale è nel container Review e resta distinto dall'app.

## 2. Archivio

Con **Nuova stampa** crea un modello o scegline uno esistente. Inserisci il titolo del modello, un tentativo e le eventuali foto. Usa **Data nota** per indicare se conosci la data. Stampante, materiale, produttore, colore, esito e parametri sono facoltativi. Per registrare una stampa storica puoi usare soltanto il titolo e le foto, con la data disattivata. Il pulsante **Annulla** scarta la bozza.

Dalla scheda del modello puoi aggiungere un tentativo, modificare un modello o un tentativo e archiviare le voci dal rispettivo menu azioni. Seleziona **Archiviati** per ritrovarle e ripristinarle. Cerca per parole nei dati del modello e del tentativo o filtra per stampante, materiale ed esito. Puoi cambiare lingua e tema in **Impostazioni**.

## 3. Backup e assistenza

Usa il menu **Backup** per esportare un file `.filamentbackup` in una cartella privata. Per ripristinarlo, scegli **Ripristina da backup…**, controlla i conteggi e conferma la sostituzione. L'app salva una copia dell'archivio precedente prima di sostituirlo. Le copie di recupero `before-restore-*.filamentbackup` si trovano nella cartella dati dell'app, dentro **Library/Application Support/Filament Lab Review** nel container Review.

I backup includono foto originali. Se un file è corrotto o non supportato, la verifica blocca il ripristino. Chiudi eventuali altre istanze se l'archivio risulta già aperto. L'importazione dei parametri dai file di stampa è prevista in M1.2. Vedi il [modello di sicurezza](SECURITY_MODEL.md) e il [piano](PLAN.md).
