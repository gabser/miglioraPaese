# Sentinella di zona nella demo Pages

Dalla prima schermata scegliere **Sentinella di zona**. La home mostra prima i casi sintetici se il Comune è attivo e la sorgente del gioco è mock. Su un caso si può seguire la situazione, registrare un’osservazione e simulare un riscontro. La riconferma esplicita aggiorna l’orario. Il riscontro di esempio è indipendente dall’osservazione. Nessun invio al Comune, punto in classifica o credito.

## Aggiornamento web

Prima di aggiornare, completare i salvataggi e chiudere le vecchie schede. Alla prima apertura la nuova versione adotta una volta l’archivio locale e l’identità precedenti. La copia usa la chiave proposal_local_data_v3 con lo stesso suffisso di origine e percorso. Il formato interno resta v1 o v2. La chiave sentinella_user_v3 separa l’identità web.

Le modifiche successive nelle vecchie schede restano separate e non vengono importate. Alcune preferenze, fra cui il Comune, rimangono condivise. Un reset nella nuova versione rimuove la copia precedente disponibile e lascia una generazione vuota nella nuova chiave. Una vecchia scheda ancora aperta può riscrivere la propria copia dopo il reset. Non eliminare selettivamente la sola chiave v3, perché alla successiva apertura potrebbe ripartire l’importazione. Un ritorno alla build precedente mostra i dati legacy e non sincronizza le modifiche successive.

Le schede aggiornate coordinano il salvataggio tramite Web Locks in un contesto sicuro. In caso di conflitto copiare prima le modifiche non salvate, quindi ricaricare. Per un caso illeggibile il ripristino richiede conferma e riguarda soltanto quel caso.

## Verifica

Eseguire i test Flutter e in particolare test/archive_cutover_test.dart, test/watch_regression_test.dart e test/watch_panel_test.dart. Per la verifica Chrome fra client aggiornati seguire le istruzioni in tools/verify_sentinella_browser.py. Per la transizione mantenere aperta la versione precedente sulla stessa origine, registrare una bozza sintetica, avviare la nuova versione e verificare il recupero. Salvare un seguito e modificare la bozza dalla scheda precedente. Dopo il ricaricamento verificare che il seguito e lo snapshot adottato siano intatti. Ripetere dopo il reset, verificando che i dati eliminati non ricompaiano, e con la nuova versione aperta per prima.

## Missione e ritorno

La scheda già gestiva seguito, osservazione, riscontro e lettura. Mancava una scena concreta su cui basare la scelta. Da **Sentinella di zona** apri Centro, scegli **Segui** e osserva la buca senza transenne. Registra **Ancora presente**, poi **Simula un riscontro**. Riapri la home e cerca il caso con la novità. La delimitazione cambia la scena, la riparazione resta da verificare. La lettura non cancella il confronto.

I due minuti sono una stima da provare. Prima e Dopo descrivono due scene sintetiche fisse, indipendenti dall’ordine dei clic. L’orario indica quando hai simulato il riscontro. Puoi registrare o cambiare la scelta anche dopo averlo letto. Nessuno storico personale aggiuntivo, nessuna nuova chiave, telemetria o richiesta di posizione.

## Ipotesi per una prova futura

Solo dopo revisione indipendente e consenso, 8–12 volontari per 14 giorni, tre casi reali con fonte pubblica datata, nessun dato identificativo nelle schede. Prima occorre separare il flusso reale dalla demo e assegnare una persona alla verifica di ciascuna fonte. Giorno 1 prova guidata, giorni 2–13 accesso spontaneo senza solleciti, giorno 14 intervista e conteggio aggregato da diari facoltativi. Eliminare gli appunti individuali alla chiusura.

- Ritorno spontaneo. Quanti partecipanti tornano in un altro giorno senza invito, sul totale iniziale. Obiettivo esplorativo almeno metà.
- Utilità. Quante osservazioni distinte chiariscono lo stato o esplicitano un limite verificabile, su tutte quelle raccolte. Revisione indipendente, una sola per persona e caso. Obiettivo almeno due terzi.
- Avanzamento. Su tre casi, quanti hanno un cambiamento documentato da fonte, data e confronto indipendente. Rendere visibile anche zero. Nessuna deduzione dai clic.
- Misurare il tempo alla prima scelta e verificare che nessuno confonda una simulazione con una risposta ufficiale. Sospendere in caso di equivoci, dati esposti o perdita di informazioni. Campione esplorativo, nessuna inferenza statistica.

## Osservazione facoltativa e confronto

Puoi simulare il riscontro senza seguire il caso e senza registrare osservazioni. Il pulsante si trova dopo le scelte. Immagina un secondo passaggio e confrontalo con la scena iniziale. Al ritorno, la scheda chiusa di un caso non seguito riporta l’eventuale osservazione locale. La simulazione non attiva il seguito.

Per provare il percorso facoltativo dopo la build web esegui anche `PROBES_ONLY=1 python3 tools/verify_sentinella_browser.py`. La prima prova desktop invia i tasti consecutivamente. La seconda registra il focus subito dopo ogni Tab senza riprovare. Controlla nel log Gioca, Sentinella e il caso Centro. Entrambe verificano l’apertura effettiva della scheda.

## Riscontri già mostrati

Una simulazione richiesta senza seguire il caso vale come anteprima già letta. Anche se segui il caso in seguito, non aumenta il contatore. Per i casi già seguiti rimane la lettura esplicita. Togliere e ripristinare il seguito non cancella una novità. I riscontri salvati dalle versioni precedenti conservano il loro stato perché non è possibile ricostruire se siano stati visti.

Il test da tastiera registra gli eventi di focus e la destinazione di Invio anche durante la sequenza rapida. «Focus lag at Enter» segnala un disallineamento del browser da esaminare separatamente dall’esito dell’apertura.
