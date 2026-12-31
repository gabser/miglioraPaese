# Contesto demografico del Polso

Per il solo comune di Tuglie (075089), popolazione residente al 1° gennaio.
Elaborazione su [ISTAT POSAS](https://demo.istat.it/app/?i=POS),
[licenza ISTAT](https://www.istat.it/dati/open-data/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Estratto del totale per età 999 dal CSV provinciale di Lecce, verificato con la
somma dei due totali per sesso. Il dato di stock non ha un denominatore.
Non misura il servizio, non alimenta i casi, il gioco o le previsioni.
Nessun dato ISPRA incluso.

Dalla radice, con Python 3.10+ e rete solo nella fase di importazione manuale:

    python3 -B -m unittest discover -s tools -p test_posas.py
    python3 tools/posas.py 2026
    git diff -- assets/context/posas.json
    flutter test test/posas_test.dart

Cambiare anno solo dopo aver controllato edizione, metodologia, licenza e
codice comune. L'indice contiene direttamente la singola riga. L'impronta
SHA-256 riguarda il CSV decompresso. Estratto e data restano identici se la
fonte è invariata. Una revisione dello stesso anno richiede --revision dopo
controllo manuale del nuovo CSV e del flag stale. La UI rivaluta la soglia di
15 mesi alla lettura con la data del dispositivo. Dati mancanti o errori
bloccano l'importazione prima della sostituzione atomica. Se l'asset non si
legge, la UI indica indisponibilità. Non vengono conservati archivi grezzi.

Prima di accettare una nuova versione controllare il diff e ripetere test
e build. Per annullare un aggiornamento già accettato, recuperare il file
assets/context/posas.json dall'ultimo commit verificato in una copia pulita,
ripetere le verifiche e registrare una nuova revisione. La sostituzione locale
non pubblica nulla. Nessun automatismo di rete o cron.
