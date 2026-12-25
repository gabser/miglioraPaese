# Sentinella di zona nella demo Pages

Dalla prima schermata scegliere **Sentinella di zona**. La home mostra prima i casi sintetici se il Comune è attivo e la sorgente del gioco è mock. Su un caso si può seguire la situazione, registrare un’osservazione e simulare un riscontro. La riconferma esplicita aggiorna l’orario. Il riscontro di esempio è indipendente dall’osservazione. Nessun invio al Comune, punto in classifica o credito.

## Aggiornamento web

Prima di aggiornare, completare i salvataggi e chiudere le vecchie schede. Alla prima apertura la nuova versione adotta una volta l’archivio locale e l’identità precedenti. La copia usa la chiave proposal_local_data_v3 con lo stesso suffisso di origine e percorso. Il formato interno resta v1 o v2. La chiave sentinella_user_v3 separa l’identità web.

Le modifiche successive nelle vecchie schede restano separate e non vengono importate. Alcune preferenze, fra cui il Comune, rimangono condivise. Un reset nella nuova versione rimuove la copia precedente disponibile e lascia una generazione vuota nella nuova chiave. Una vecchia scheda ancora aperta può riscrivere la propria copia dopo il reset. Non eliminare selettivamente la sola chiave v3, perché alla successiva apertura potrebbe ripartire l’importazione. Un ritorno alla build precedente mostra i dati legacy e non sincronizza le modifiche successive.

Le schede aggiornate coordinano il salvataggio tramite Web Locks in un contesto sicuro. In caso di conflitto copiare prima le modifiche non salvate, quindi ricaricare. Per un caso illeggibile il ripristino richiede conferma e riguarda soltanto quel caso.

## Verifica

Eseguire i test Flutter e in particolare test/archive_cutover_test.dart, test/watch_regression_test.dart e test/watch_panel_test.dart. Per la verifica Chrome fra client aggiornati seguire le istruzioni in tools/verify_sentinella_browser.py. Per la transizione mantenere aperta la versione precedente sulla stessa origine, registrare una bozza sintetica, avviare la nuova versione e verificare il recupero. Salvare un seguito e modificare la bozza dalla scheda precedente. Dopo il ricaricamento verificare che il seguito e lo snapshot adottato siano intatti. Ripetere dopo il reset, verificando che i dati eliminati non ricompaiano, e con la nuova versione aperta per prima.
