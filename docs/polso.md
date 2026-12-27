# Il polso del paese

1. Base PR 51, albero e24c9b805de7497162ebbf3a917f8234a2a661d3. Nessun AGENTS.md. Come nel piano di rilascio e in sentinelle-p1, entrare da Sentinella in modalità mock. Problem.updatedAt è un aggiornamento, WatchState uno snapshot, CivicLoopStore gestisce anche voti e promozioni. Nessuno di questi certifica aperture, chiusure o soddisfazione. Le proposte non diventano automaticamente bisogni. Conservare Prediction e il turno con le sue tre scelte.
2. Mostrare un archivio didattico separato di tre mesi completi UTC. Una serie per ID canonico, eventi datati, transizioni valide, consistenze cumulative anche col filtro di un mese. Verificare ripetizioni, riaperture, tempi e denominatori. Seguendo [NYC 311](https://www.nyc.gov/site/311reporting/311-reports/service-requests.page) distinguere volumi mensili e territorio. Seguendo [W3C](https://www.w3.org/WAI/WCAG22/Understanding/reflow.html) usare testo a capo, comandi nativi e scorrimento verticale a 320 px.
3. Provare una sola domanda pubblica innocua a calendario simulato, senza modifica dopo la scelta. Riutilizzare Prediction per miglioramento o stabilità di un servizio binario. Nessun punteggio. Tornare alle schede Sentinella per contribuire. Scelta ed esito restano nel solo archivio locale della demo. Nessun premio, invio o telemetria. Verificare build Pages, semantica e ritorno.
4. In futuro, solo previa revisione, registro condiviso con ID canonici, fonti, date di osservazione e pubblicazione, contestazioni, deduplica e controlli indipendenti. Oscurare piccoli gruppi e proteggere persone e località. Per previsioni condivise servono orologio server, vincolo unico e lock transazionale, esclusione degli interessati e verifica indipendente. Eventuale Brier medio su almeno 30 esiti certi come feedback privato. Crediti commerciali solo per contributi civici verificati con modello economico separato.

## Controllo manuale

Dalla radice scegli **Sentinella di zona**, poi **Il polso del paese** sotto i tre casi. Nel trimestre attenditi 1, 3 e 3 problemi aperti. A marzo, su sei casi cumulati, due verifiche nel mese (30 e 2 giorni, mediana 16). Su tre bisogni espressi, due risposte dichiarate dopo 23 e 2 giorni, una sola conferma. Centro e Luci insieme non hanno una serie. Nella Zona Mercato a gennaio manca il denominatore. Attesa della risposta e durata della chiusura sono due misure distinte. Le categorie e le zone della demo sono accoppiate, senza estrapolare combinazioni assenti.

Sotto i risultati, scegli una missione correlata oppure prova la domanda sui lampioni. Conferma e avanza al 1 maggio. Il confronto è deterministico e resta disponibile al ritorno. Nessuna verifica reale, nessuna pretesa di resistenza a manomissioni del client. La finestra di osservazione è [1 aprile, 1 maggio) UTC. La scelta chiude prima del 28 aprile, prima evidenza simulata. La schermata propone soltanto il primo giorno per la scelta e il primo maggio per leggere il risultato. Il calendario non usa l’orologio del dispositivo.

Per riprodurre in locale usa Flutter 3.50.4, flutter pub get --enforce-lockfile, flutter test -j 2, build come in .github/workflows/pages.yml, CHROMIUM_BIN=/usr/bin/chromium python tools/verify_pulse.py con Playwright. Gli screenshot vengono scritti nella directory superiore. Le risorse CanvasKit sono servite dal build locale. La prova blocca le altre origini.

## Revisione della demo

Il titolo fisso e le schede mensili segnalano i dati sintetici. I tre mesi sono coperti dalla fixture. Per ogni mese si considerano solo eventi precedenti al primo istante del mese successivo. Copie con stesso ID, istante UTC e tipo contano una volta. A parità di istante gli ID diversi sono ordinati per ID. Tipi diversi sullo stesso ID allo stesso istante rendono incerta l’intera storia per quello snapshot. Una data mancante esclude l’ID da tutti i mesi. Il conteggio delle esclusioni è visibile nella scheda. Nessuna deduzione per somiglianza o completamento di date. La demo non stima la copertura di fonti esterne.

La voce pulse.lights.2026-04.v1 è unica per archivio browser, indipendente dal Comune selezionato. La coppia di booleani yes e revealed codifica scelta e pubblicazione dell’esito. Domanda, calendario e risultato sono costanti della versione. Per cambiare le regole occorre una nuova versione esplicita. Il salvataggio usa la coda e il blocco di documento di LocalDataStore con generazione e controllo di versione. Conflitti e ripetizioni rileggono lo stato vincente senza sovrascriverlo. Le schede aggiornate rileggono questa sola voce al ritorno e sugli eventi storage. Un archivio non leggibile blocca la funzionalità. Il reset invalida le schede aperte. Ricaricare per ricominciare.

Il reset, la cancellazione del profilo o un altro browser consentono una nuova prova. La demo è offline e priva di garanzie antifrode. Le versioni precedenti non possono essere corrette retroattivamente. In particolare 63e7564 usa una simulazione volatile e non permette di recuperare scelte passate. Chiudere le vecchie schede prima dell’aggiornamento. Non ci sono vantaggi economici o reputazionali.

### Prove locali aggiuntive

Con CHROMIUM_BIN impostato su Chrome for Testing, Playwright Python e Pillow, eseguire dalla radice dopo la build Pages

```sh
python -B tools/verify_pulse_focus.py
PULSE_OLD_JS=/percorso/63e7564/main.dart.js python -B tools/verify_pulse_lock.py
python -B tools/verify_sentinella_browser.py
```

Il secondo script richiede la build Pages locale precedente (SHA-256 controllato nello script). Usa profili temporanei, server loopback HTTP/1.1 con ETag, CanvasKit servito localmente tramite configurazione di test del bootstrap e CSP restrittiva. Verifica le richieste concorrenti aspettando due operazioni pendenti sul blocco prima di rilasciarlo. Gli script bloccano traffico esterno tramite proxy chiuso e risoluzione DNS limitata al loopback. Le prove non usano il sito pubblico.

### Ripristino della sola previsione

Una scelta è disponibile al primo avvio soltanto se mancano sia la voce sia la sua versione. Un valore nullo, una voce scomparsa con versione ancora presente o un tipo errato bloccano scelta e rivelazione. Il pulsante **Azzera solo questa previsione** è riservato alla voce illeggibile. Rilegge il record sotto lo stesso blocco e scrive unicamente il marcatore locale {"reset":true} al posto del valore danneggiato. Questo conserva il controllo di versione. Altri tentativi di ripristino non eliminano una previsione già valida. Se è il documento a essere illeggibile non viene proposta una riparazione parziale. Il normale comando Privacy per eliminare tutti i dati resta separato.

L’archivio rimane alterabile dal proprietario del browser. Il marcatore di ripristino non è una protezione antifrode. La build ec66ba1 non comprende questo nuovo marcatore e può mostrare un errore fino alla prossima scelta valida effettuata nella versione aggiornata. Chiudere le schede obsolete. Per la prova mista usare anche il main.dart.js locale di ec66ba1 come PULSE_OLD_JS. Lo script inietta null soltanto in un contesto temporaneo sintetico.
