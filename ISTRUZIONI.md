# Filament Lab · Manuale utente

Guida a Filament Lab 0.11.1 per archiviare, importare e raccontare le stampe.

[Installazione](#1-installazione) · [Archivio](#2-archivio) · [Confronto](#confronto-dei-tentativi) · [Memoria 3D e chat](#memoria-3d-e-chat) · [Importazione](#3-importazione) · [Articolo e PDF](#4-articolo-e-pdf) · [AI per bozza e correzione](#5-ai-per-bozza-e-correzione) · [Blog e GitHub Pages](#6-blog-e-github-pages) · [Backup e assistenza](#7-backup-e-assistenza)

## 1. Installazione

Filament Lab è per Apple Silicon con target macOS 14. Verifica lo ZIP o il DMG rispetto a `SHA256SUMS.txt`. Estrai **Filament Lab.app** dallo ZIP oppure trascinala sul collegamento **Applications** nel DMG. Il pacchetto ha firma ad hoc e può essere segnalato da Gatekeeper. Usa soltanto pacchetti di cui hai verificato provenienza e hash.

Per aggiornare dalla 0.3.0 distribuita con il nome **Filament Lab Review.app**, chiudi la vecchia app e apri **Filament Lab.app**. Nome e icona nel Finder identificano il nuovo pacchetto. Il nuovo bundle usa l’identità e l’archivio della release precedente. Dopo aver verificato i dati, puoi spostare nel Cestino il vecchio bundle. macOS può chiedere di autorizzare la nuova build ad accedere a una voce del portachiavi già salvata. Le nuove build di collaudo **Review** hanno un profilo separato. Per rimuovere l’app, esporta prima un backup se serve e sposta il bundle nel Cestino.

## 2. Archivio

Con **Nuova stampa** crea un modello o scegline uno esistente. Inserisci il titolo del modello, un tentativo e le eventuali foto. Usa **Data nota** per indicare se conosci la data. Stampante, materiale, produttore, colore, esito e parametri sono facoltativi. Per registrare una stampa storica puoi usare soltanto il titolo e le foto, con la data disattivata. Il pulsante **Annulla** scarta la bozza.

Dalla scheda del modello puoi aggiungere un tentativo, modificare un modello o un tentativo e archiviare le voci dal rispettivo menu azioni. Seleziona **Archiviati** per ritrovarle e ripristinarle. Cerca per parole nei dati del modello e del tentativo o filtra per stampante, materiale ed esito. Puoi cambiare lingua e tema in **Impostazioni**.

Nella barra laterale scegli **Attivi**, **Archiviati** o **Tutti** sopra il campo **Cerca nell’archivio**. Usa **⌘F** per raggiungere il campo e **Esc** per svuotarlo mentre lo stai usando.

L’elenco a sinistra ordina i modelli dalla stampa più recente alla più vecchia, usando la data dell’ultimo tentativo che corrisponde alla vista e ai filtri attivi. A parità di data, l’ordine è alfabetico. I modelli senza un tentativo datato corrispondente compaiono in fondo.

Per cancellare un modello, apri **Azioni modello → Elimina modello…**. La conferma mostra il modello e il numero di tentativi coinvolti, compresi quelli archiviati. Vengono rimossi i tentativi e le loro foto, i collegamenti agli allegati e gli articoli. Gli originali dei file sorgenti e i backup precedenti restano disponibili. Per nascondere temporaneamente un modello, usa **Archivia modello**. Per rimuovere una singola stampa, usa **Azioni tentativo → Elimina tentativo…**. Dopo la conferma vengono rimossi il tentativo e le sue foto, i collegamenti agli allegati e l’articolo. Puoi usare **Archivia tentativo** per nasconderlo temporaneamente.

### Posizione dell’archivio

Apri **Impostazioni → Generali** per vedere la cartella dell’archivio attivo. Al primo avvio viene usata la posizione predefinita in **Application Support**. Chiudi le finestre di modifica o di esportazione, premi **Scegli cartella…** e seleziona una cartella su un volume locale, per esempio un disco esterno formattato APFS.

Dopo **Trasferisci**, l’app crea una sottocartella dedicata con database, foto, allegati, articoli e ricevute del blog. Al termine della verifica, le nuove modifiche vengono salvate nella nuova posizione. L’archivio precedente e le copie di recupero già create restano nella posizione di partenza. Se la sottocartella esiste già, scegli un’altra cartella. Puoi annullare la copia prima che la nuova posizione venga attivata.

Se il volume non è disponibile, ricollegalo e premi **Riprova**. Se macOS richiede di concedere nuovamente l’accesso, scegli **Autorizza di nuovo…** e seleziona la cartella che contiene l’archivio indicato in Generali.

### Confronto dei tentativi

Apri un modello nell’archivio e scegli **Confronta tentativi**. La vista include i tentativi archiviati, riconoscibili dall’etichetta relativa. All’apertura propone fino a tre tentativi in ordine di data, dal più recente, con quelli senza data in fondo. Usa **Scegli tentativi** e **Riferimento** per cambiare le colonne e la base delle differenze. Scorri la griglia in verticale e in orizzontale. Nella riga **Foto** puoi sfogliare quelle del singolo tentativo con le frecce.

In **Modifica tentativo → Contesto di confronto** puoi compilare revisione, parte, piatto e profilo. I filtri della vista usano le prime tre voci. **Non specificato** mostra quelle lasciate vuote. Per durata e consumo inseriti a mano puoi indicare **Misurato** o **Stima inserita**. I dati storici senza indicazione rimangono con metodo non specificato. Le stime aggiuntive si aprono da **Stime dagli allegati**, con il valore e l’unità originali. Se un file riporta dati per più piatti o slot, le stime restano separate. La durata è visualizzata in minuti e il consumo in grammi. Un trattino indica un dato mancante.

La differenza è calcolata come valore della colonna meno riferimento, con tolleranza di 0,001 mm per il layer, 0,1 per velocità, temperature e infill nelle rispettive unità, un secondo per la durata e 0,01 g o unità di valuta per consumo e costo. Valute, metodi di rilevazione o ambiti incompatibili sono indicati nella cella. Per durata, consumo e costo, anche esito e materiale devono essere noti e coincidere. Il confronto descrive le differenze osservate. Stampanti, materiali e condizioni di stampa possono influire sul risultato.

Apri **Nota di confronto** e salva il testo. L’app conserva una nota per modello, con le colonne visibili e il riferimento, anche dopo il riavvio. Per eliminare la nota, svuotala, salva e conferma. Eliminare un tentativo rimuove il suo collegamento e conserva il testo. Eliminare il modello rimuove anche la nota. Contesto e note sono inclusi nel backup.

### Memoria 3D e chat

La wiki usa i tentativi dell’archivio, con testo degli articoli, tag, parametri inseriti e letture dei file. Le modifiche salvate sono disponibili alla prossima apertura della mappa o domanda. Apri **Memoria 3D** dal pulsante prima del globo. La mappa mostra tutto l’archivio, anche quando una stampa è selezionata. Ogni tentativo ha il proprio nodo. Trascina per ruotare e usa la rotella per ingrandire o ridurre la vista, mantenendola centrata.

Clicca un nodo o trovalo con **Cerca nella mappa** per isolare i suoi collegamenti diretti. Nella barra destra puoi cercare e scegliere un tag del tentativo selezionato. Clicca una stampa nell’elenco per spostarti sul suo nodo. **Apri stampa** apre il tentativo nell’archivio. **Ripristina mappa** torna alla vista completa con rotazione e zoom iniziali.

Apri o chiudi **Chat AI** dal pulsante accanto a quello della barra sinistra. Con un modello attivo in **Impostazioni → AI locale**, puoi chiedere «Quanto ci ha messo il supporto?» o «Perché ho scelto quel soggetto?». Il modello compone una risposta dalle evidenze selezionate e i riferimenti aprono i tentativi. **Nuova chat** cerca in tutto l’archivio. Dopo una risposta con riferimenti, le domande successive cercano tra le stampe correlate alla conversazione. Le conversazioni sono disponibili finché l’app resta aperta.

## 3. Importazione

In **Nuova stampa** o **Modifica tentativo**, usa **Importa file…** nella sezione **Allegati**. Apri la scheda di ciascun file per vedere formato, ruolo, valori, unità, provenienza e avvisi. Conferma i dati di ciascun allegato prima di salvare. I valori estratti restano nella scheda dell'allegato.

In **Nuova stampa** i G-code e 3MF compatibili precompilano i campi vuoti di **Parametri inseriti a mano** quando esiste un valore univoco. Se un campo contiene già un valore diverso, la conferma mostra il valore attuale e quello proposto. I conflitti fra file e i totali su più piatti restano da compilare a mano. Nei 3MF Creality un avviso sulla geometria può coesistere con un profilo slicer leggibile. In quel caso i parametri del profilo continuano a precompilare il modulo. Le voci precompilate mostrano la provenienza. Le stime restano stime, anche quando i secondi vengono convertiti in minuti.

Appena termina l’importazione in **Nuova stampa** o **Modifica tentativo**, vengono compilati anche stampante, materiale e colore se il file li dichiara in modo univoco. Come data viene proposto il giorno dell’ultima modifica del file originale, con la relativa etichetta. Puoi correggerlo o indicare che la data è sconosciuta. Date diverse fra i file lasciano il campo com’è. Un valore già inserito, data compresa, viene sostituito soltanto se confermi.

Se ci sono valori diversi per lo stesso campo e ambito, verifica le fonti e usa **Correzione manuale** sulla voce pertinente. Il valore originale e l'avviso restano visibili. Le stime di Cura rimangono stime anche dopo la conferma. Un progetto 3MF non affettato può fornire profili senza durata o consumo.

Usa **Conserva come allegato inerte** per mantenere un file di cui il lettore non può confermare i dati. Rimuovi gli allegati non desiderati dalla bozza o annulla l'intero import. Gli originali sono copiati nell'archivio e byte identici sono conservati una sola volta tra gli allegati. Per le miniature dell'album del tentativo usa **Aggiungi foto…**.

### Anteprima 3D degli allegati

Espandi un tentativo salvato e poi un allegato STL, OBJ o GLB. Apri **Anteprima 3D**. Trascina il modello per ruotarlo, usa la rotella per lo zoom e **Ripristina vista** per tornare all’inquadratura iniziale. La barra destra mostra gli ingombri lungo X, Y e Z e lo stato della mesh. L’operazione è annullabile.

GLB usa i metri dichiarati dal formato. Per STL e OBJ, seleziona l’unità usata per esportare il file. Fino a quel momento gli ingombri sono espressi nelle unità del file. Quando l’unità è nota, gli ingombri sono mostrati in millimetri e il volume in millimetri cubi.

Il volume stima la regione racchiusa da una sola superficie chiusa con bordi coerenti. La verifica topologica cerca bordi aperti, bordi condivisi da più di due facce, orientamenti incoerenti e facce degeneri. Le autointersezioni non sono verificate. Il valore riguarda l’involucro del modello. Riempimento, supporti e consumo effettivo si leggono dai dati del tentativo. Per file grandi possono essere disponibili solo l’anteprima, gli ingombri e il conteggio delle facce.

L’anteprima supporta STL binario e ASCII, superfici OBJ poligonali e scene GLB 2.0 statiche con triangoli incorporati. Materiali e texture non sono caricati. Skin, morph target, mesh compresse e buffer geometrici esterni possono rendere il file incompatibile. Per 3MF e G-code resta disponibile la lettura dei dati di importazione.

### Scaricare gli originali

Espandi un tentativo salvato, anche archiviato. Apri l’allegato e scegli **Scarica originale…**, accanto ad **Anteprima 3D** quando disponibile. Per una foto usa il pulsante con la freccia di download sotto la miniatura. Nel pannello macOS scegli la cartella e premi **Salva qui**.

La copia conserva il nome e i byte del file, inclusi i metadati incorporati nelle foto. Per le foto di cui l’archivio non conosce il nome, l’app usa un nome generico con l’estensione del formato. Se esiste già un file con lo stesso nome, la copia riceve un numero, per esempio `modello (2).stl`. Il messaggio di conferma indica il nome salvato. Durante la copia di un allegato grande puoi usare **Annulla download**.

## 4. Articolo e PDF

Al salvataggio di un nuovo tentativo si apre **Articolo**. Puoi riaprirlo dalla riga del tentativo. Modifica titolo e testo e usa la barra per grassetto, corsivo, sottolineatura, dimensione e allineamento. Per creare un link seleziona il testo e inserisci un indirizzo HTTP o HTTPS. Per rimuoverlo lascia l'indirizzo vuoto. L'editor accetta testo semplice dagli appunti.

Metti il cursore nel testo, apri **Foto**, seleziona una foto del tentativo, aggiungi la didascalia e scegli la posizione. Per spostarla, posiziona il cursore e usa **Sposta al cursore**. Per rimuoverla dall'articolo, selezionala nel testo e premi Canc. Prima di rimuovere dall'archivio una foto usata in un articolo, rimuovila dall'articolo e salva. Nell’anteprima e nel PDF il testo scorre accanto alle foto posizionate a sinistra o a destra. Le foto a tutta riga e le foto con didascalie troppo lunghe per stare a lato vengono impaginate su righe proprie.

**Anteprima** e **Esporta PDF…** includono di default il titolo, il testo, le foto e le didascalie dell'articolo. Per aggiungere una scheda in coda, apri **Contenuto PDF**, attiva **Includi dati di stampa** e seleziona le righe. Puoi mostrare anche i campi vuoti e scegliere quali riportare con un trattino. È disponibile una sola riga per ciascun campo di **Parametri inseriti a mano**. I dati copiati da un file indicano la provenienza. Le scelte valgono finché l'editor rimane aperto. **Salva** conserva la bozza dell'articolo. L’app chiede conferma quando chiudi con modifiche ancora da salvare.

## 5. AI per bozza e correzione

Apri **Impostazioni** dal menu dell’app. In **Generali** scegli lingua e tema. **AI locale** e **AI remota** partono disattivate. Salvano separatamente provider, modello e **Obiettivo parole per articolo**. Per l’AI locale puoi scegliere se rivedere la richiesta editoriale. Per l’AI remota, rivedi e conferma ogni invio di contenuti. Per le correzioni, conserva il formato JSON e gli ID dei passaggi. L’invio delle fonti editoriali richiede anche il consenso specifico.

In entrambe le schede puoi attivare **Genera tag automaticamente**. Digita ad esempio `#supporto` nel corpo dell’articolo per inserire un tag manuale. I tag restano visibili nell’editor e sono esclusi dal blog e dalla sua anteprima. Con la generazione attiva, salvando un articolo senza tag l’AI locale propone tag tra cui scegliere. Con un provider remoto, rivedi il titolo e l’estratto da inviare e autorizza la richiesta. All’avvio l’app propone i post senza tag uno alla volta. Puoi saltare un articolo o i rimanenti. Quando entrambi i provider sono disponibili per i tag, l’app dà priorità a quello locale.

In **AI remota**, **Autorizza l’invio di informazioni online** è disattivato inizialmente. Attivalo per il catalogo dei modelli remoti, le richieste AI online e le operazioni GitHub Pages. L’anteprima e l’export del blog, la mappa e l’AI locale funzionano con l’invio online disattivato.

In **AI locale** scegli il servizio e la porta. Il modello deve già essere disponibile sul Mac. Per usare Ollama tieni disattivate le sue funzioni cloud. In **AI remota** scegli il provider, salva la chiave API nel portachiavi e poi inserisci l'ID del modello o usa **Carica modelli…**. Il catalogo è una richiesta separata che usa la chiave, senza includere la bozza. Unsloth Studio richiede una chiave per la sola inferenza. OpenAI richiede un modello compatibile con le risposte strutturate della Responses API.

- **Bozza AI…** usa il modello configurato per raccontare il soggetto rappresentato con un tono familiare, come in una conversazione tra amici. Un post sulla Enterprise può descrivere la serie **Star Trek** e l’astronave. Il prompt esclude il processo di stampa, i parametri e i giudizi sul risultato. Se entrambi i percorsi sono pronti, puoi scegliere locale o cloud. Nel **Contesto del soggetto** puoi precisare l’opera, il personaggio o la variante. Le **Fonti** sono facoltative e l’invio degli estratti richiede consenso separato. Verifica la destinazione e usa **Invia e genera**. La proposta mostra le parole ottenute rispetto all’obiettivo indicativo e può essere più breve quando le informazioni sono scarse. Aggiungi le foto dall’editor. Se sostituisci una bozza con foto già inserite, queste passano in fondo al corpo del testo e conservano posizione orizzontale e didascalia.
- **Correggi con AI**, accanto ai comandi di formattazione, offre **Solo testo selezionato** e **Tutto il corpo dell’articolo**. Il pannello mostra il passaggio selezionato. Avvia la correzione con **Invia e correggi**. Durante l’attesa compare **Correzione in corso…** e puoi annullare la richiesta. Esamina le differenze prima di applicarle. La correzione conserva formattazione, paragrafi, foto, note e collegamenti. Per correggere una didascalia o un link, modificalo nell'editor. Per testi molto lunghi, seleziona un passaggio alla volta.

Entrambe le azioni inviano solo testo. Puoi scartare qualsiasi suggerimento. Dopo averlo applicato usa **Salva** per conservarlo nel tentativo.

| Percorso | Provider |
|---|---|
| Locale | Ollama, LM Studio, Unsloth Studio, Colibrì, Strata |
| Cloud | OpenAI, Gemini, Claude, Grok |

## 6. Blog e GitHub Pages

Puoi trascinare i bordi o gli angoli della finestra **Blog** per regolarne larghezza e altezza. Selezioni e anteprima restano disponibili durante il ridimensionamento.

Apri **Blog** dalla barra dell’archivio. Spunta gli articoli da pubblicare. Per ogni modello il Blog propone un solo articolo e privilegia il tentativo riuscito più recente con un articolo salvato. Se ci sono tentativi riusciti, salva un articolo su uno di questi per includere il modello. Se il modello ha solo esiti diversi da Riuscita, il Blog propone l’articolo salvato del tentativo più recente. **Anno** filtra per data del tentativo proposto. **Seleziona tutto** agisce sugli articoli visibili e conserva le selezioni degli altri anni. Un tentativo senza data è in **Data non disponibile**. Ogni articolo selezionato include tutte le foto e le didascalie già presenti nell’editor.

Per includere la scheda tecnica di tutti gli articoli, attiva **Dati di stampa per tutti i post**, prima o dopo **Seleziona tutto**. Si applica anche alle nuove selezioni e non dipende dal post evidenziato. Per ciascun articolo puoi ancora attivare o disattivare **Includi dati di stampa**. Le due categorie, **Tentativo di stampa** (data, stampante, materiale, produttore, colore, esito) e **Parametri inseriti a mano**, mostrano solo i valori disponibili per quel tentativo. I dati mancanti non vengono presi da altri post. I campi disponibili partono spuntati. Deseleziona quelli che vuoi omettere. **Mostra campi vuoti** e **Mostra altre rilevazioni** fanno lo stesso con i campi aggiuntivi. Le rilevazioni mostrano formato, tipo e ambito quando disponibili. Il Blog e il PDF hanno selezioni indipendenti.

Con una selezione parziale puoi attivare **Includi «Cosa ti sei perso…»**. Il sito aggiunge una pagina con titolo e data di stampa degli articoli proposti ed esclusi. La pagina usa **Data non disponibile** per i tentativi senza data registrata. Se modifichi l’elenco dei post selezionati, la spunta si azzera e puoi riattivarla sulla nuova selezione.

In **Impostazioni → Blog** puoi salvare il **Nome del blog** e l’URL HTTPS della tua pagina ufficiale. La home mostra il logo a sinistra del titolo e la casetta a destra quando l’URL è configurato. Con il nome vuoto usa **Diario di Stampa** o **Print journal**, in base alla lingua. Le pagine degli articoli hanno un collegamento per tornare alla home. La home mette in evidenza l’articolo con la data di stampa più recente, mostra una copertina e un estratto per post e indica il numero di post nel footer.

Il tema riprende le griglie del disegno tecnico e adatta le colonne alla larghezza dello schermo. Foto, didascalie e scheda tecnica hanno spazio dedicato negli articoli. Il sito usa caratteri di sistema e segue la preferenza chiara o scura del visitatore.

Premi **Anteprima** e controlla i contenuti. La generazione mostra l’avanzamento e si può annullare. Se modifichi i contenuti, genera una nuova anteprima. Con **Esporta sito…** scegli nome e destinazione. Il nome proposto è `Filament-Lab-Blog`. Se la cartella esiste già, scegli un altro nome o destinazione per conservare l’export precedente. Apri `index.html` da disco e conserva accanto gli altri file esportati. Le copertine sono JPEG ottimizzati con lato maggiore fino a 720 pixel e 80 KiB. Le foto negli articoli arrivano a 1200 pixel e 256 KiB. Anteprima ed export usano spazio su disco e funzionano offline.

Se un modello selezionato ha più articoli, **Includi vecchi tentativi** aggiunge alle pagine dell’edizione gli articoli già salvati per i tentativi precedenti. Il post più recente del modello appare in home e contiene i link agli altri. Controlla l’anteprima per verificare contenuti e collegamenti prima di confermare.

Per pubblicare, prepara un repository dedicato con un branch inizializzato. In GitHub Pages scegli **Deploy from a branch** e seleziona il branch e `/docs`. Per il primo invio usa una cartella `docs` assente, vuota o con soli segnaposto `.gitkeep` e/o `.nojekyll` di zero byte. L’eventuale `CNAME` viene mantenuto se corrisponde al dominio configurato. Per la radice `/` valgono gli stessi requisiti sull’intero albero Git. L’app preserva i file fuori da `/docs`. Se la sorgente contiene modifiche esterne, controllale prima di continuare. Puoi riutilizzare la stessa sorgente quando l’unica differenza dall’ultima pubblicazione è un aggiornamento del file CNAME per il dominio personalizzato.

In **Impostazioni → GitHub Pages** inserisci utente o organizzazione, repository, branch e cartella. Per **Repository** puoi usare il nome, il formato `proprietario/repository` o l’URL del repository su GitHub. Se il campo contiene il proprietario puoi omettere **Utente o organizzazione**. Se li compili entrambi devono coincidere. Salva nel portachiavi un token GitHub limitato al repository, con **Contents** in scrittura e **Pages** in lettura. Per richiedere una nuova build dall’app occorre anche **Pages** in scrittura.

Dopo aver generato l’anteprima, apri **Blog → GitHub Pages**. Controlla il titolo del blog, il numero di post, il numero di file generati, il peso in MB e l’elenco scorrevole dei titoli dell’edizione. Gli articoli dei tentativi precedenti contano quando sono inclusi come pagine. I titoli citati soltanto in «Cosa ti sei perso…» sono esclusi dal conteggio dei post. Premi **Pubblica** per confermare la sostituzione del sito. L’app verifica l’edizione e la destinazione configurata, poi avvia l’invio se superano i controlli. Puoi annullare durante l’avanzamento. Se superi i limiti di sito, file o albero di GitHub Pages, puoi comunque usare l’export locale. Il sito può diventare pubblico anche se il repository è privato. Verifica ciò che appare nelle foto e i diritti sui contenuti.

Se usi un dominio personalizzato, il file `CNAME` nella sorgente di pubblicazione deve corrispondere al dominio in **GitHub → Settings → Pages**. Il file già presente viene verificato e conservato quando pubblichi una nuova edizione.

Se GitHub rifiuta una richiesta, la finestra indica l’operazione e il codice HTTP. Con 401 controlla che il token sia attivo. Con 403 o 404 verifica l’accesso al repository e il permesso indicato per l’operazione. Se il problema compare durante il controllo della build, usa **Aggiorna stato** prima di pubblicare di nuovo.

La finestra mostra lo stato dell’ultimo invio relativo all’edizione in anteprima. Per controllare l’ultimo invio alla destinazione configurata, apri **GitHub Pages** dal Blog prima di generare un’anteprima. Usa **Aggiorna stato** quando una build è in attesa o l’invio risulta da verificare. Per una build non riuscita sul commit ancora corrente puoi usare **Richiedi nuova build…**. L’app conserva le ricevute nel profilo locale per riconoscere una sorgente già gestita e verificare la build.

## 7. Backup e assistenza

Usa il menu **Backup** per selezionare una cartella privata: l’app esporta un file `.filamentbackup` con data e ora nel nome. Per ripristinarlo, scegli **Ripristina da backup…**, controlla i conteggi e conferma la sostituzione. L'app salva una copia dell'archivio precedente prima di sostituirlo. Le copie di recupero `before-restore-*.filamentbackup` vengono create nella cartella dell’archivio attivo indicata in **Impostazioni → Generali**.

Il backup v6 comprende dati, foto originali, allegati, correzioni, articoli, note di confronto e taccuini tecnici. I contenuti vengono scritti progressivamente su disco: il precedente tetto complessivo di 320 MiB non limita più archiviazione ed export. Un backup esistente non viene sovrascritto. Restano i limiti dei singoli file e dei metadati; occorre spazio sufficiente per il backup e per la copia privata temporanea durante la verifica. Il ripristino controlla manifesto, hash, dimensioni e relazioni prima della conferma; salva una copia di sicurezza v6 e conserva la transazione. La verifica di grandi archivi può richiedere tempo. Le foto in una transazione di ripristino SwiftData possono occupare memoria; non si accumulano tutti gli originali in RAM.

Puoi leggere i backup legacy dalla v1 alla v5 (entro il limite legacy), oltre ai nuovi v6. I programmi precedenti non leggono v6: conserva il backup precedente prima di aggiornare. Se un file è corrotto o non supportato, la verifica blocca il ripristino. Chiudi eventuali altre istanze se l'archivio risulta già aperto. Vedi il [modello di sicurezza](SECURITY_MODEL.md) e il [piano](PLAN.md).
