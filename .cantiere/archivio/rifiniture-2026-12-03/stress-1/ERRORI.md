# Errori di collaudo · Bucktrail

## ST-01 · Crash nel salvataggio dello swipe destro Android — alta

- Caso normale su rifiniture-1: la fissa di oggi passava da Pianificato a Fatto e viceversa. La fissa scaduta apriva Rimanda.
- Riproduzione di una condizione di gara: acquisire la riga fissa pianificata con conto collegato, eliminare il conto (Room elimina il movimento in cascata), completare il salvataggio Conferma usando la riga vecchia. Invocando lo stesso ViewModel usato dal gesto, prima della correzione il test fallisce con `SQLiteConstraintException`, vincolo esterno 787.
- Causa: `upsertTransactions` inseriva di nuovo l’istantanea completa, con rischio di annullare una modifica contemporanea o ricreare un movimento eliminato.
- Correzione `865053a`: UPDATE atomico del solo `isDone` sui record ancora presenti. Il gruppo di trasferimento viene letto da Room e resta insensibile a maiuscole e minuscole. Conferma ripetuta prima della ricomposizione converge sul valore mostrato dal gesto.
- Verificato sull’emulatore con quattro test nuovi in italiano chiaro e tedesco scuro a testo 1,8×. Due prove iOS verificano conferma e ritorno a Pianificato in italiano chiaro e tedesco scuro AX-XL.
- Resta da attribuire la segnalazione originale alla stessa causa: il gesto su una riga stabile non ha mandato in crash questa build e manca il log del telefono.

## ST-02 · Test migrazione Android bloccato alla v4 — media

- La suite strumentata falliva in `Migration3To4InstrumentedTest`. Lo store v3 di prova arrivava a v4, poi il builder del test richiedeva v5 senza avere registrato la migrazione 4→5. I builder dell’app già la registravano.
- Correzione `c64b1d5`: registrata la migrazione nel builder del test, mantenendo la validazione esplicita di v4 e le asserzioni di importi, conteggi, split e pulizia. Passa in italiano chiaro e tedesco scuro a testo 1,8×.

## ST-03 · Composizione in blocco di liste lunghe su Android — alta

- In una giornata con 2.000 movimenti, aprire Movimenti. Il contenitore lazy assegnava un solo elemento all'intero blocco: 2.000 righe composte all'apertura, 6.256 ms nella prova strumentata.
- Fix `36c5b22`: righe lazy individuali per giorni, blocco pianificati e ordinamenti alternativi, con intestazioni, divisori, totali e angoli di gruppo. Il gesto e gli editor riusano la riga esistente.
- Italiano chiaro: 11 righe al primo frame osservato, 774 ms con il test. Tedesco scuro 1,8×: 5 righe, 1.112 ms. Ordinamento Nome verde, accesso alla riga 1.950 e gesture oltre il fondo visibile. I tempi includono l'attesa del framework di test e non sono frame time né soglie di produzione.
- Rilanciati i quattro casi ST-01 dopo il cambio della lista. Catture in ST-03/.

## ST-05 · Arrotondamento discordante tra riepilogo e schede budget Android — media

- Con 26,56 € spesi su 100,00 €, il riepilogo dava 27% e la scheda 26%. Con 29,81 € su 200,00 € il riepilogo dava 15% e la scheda 14%. La regressione cattura esplicitamente il disaccordo.
- Fix `c2ecb98`: formatta budget, storico e obiettivi con percentuale intera localizzata e arrotondamento al pari, come il formato percentuale iOS. Importi, limiti e soglie 80/100 restano calcolati sui valori non arrotondati.
- La fixture Android valida entrambi i lati, i saldi 1.380,85 € e 1.372,69 €, i totali Statistiche 37,00 / 117,55 / 80,55 € e Obiettivi 100,00 / 400,00 €, anche a fine febbraio bisestile. IT e DE verificati.

## ST-06 · Modifica Android accessibile prima del blocco in sola lettura — media

- Con accesso forzato Scaduto, toccare il FAB. Il menu o l'editor si apriva prima che il blocco del ViewModel potesse intervenire.
- Fix `14fe8be`: il gate ora si applica dai punti di ingresso dei flussi di scrittura coperti. Le verifiche precedenti al salvataggio già nel ViewModel restano in funzione. La lettura dello storico e i fogli informativi continuano ad aprirsi.
- Regressione strumentata riuscita con FAB su Home, Movimenti, Budget, Obiettivi e Conti e modifica conto, in italiano chiaro e tedesco scuro 1,8×. I dati della transazione campione sono rimasti identici.

## ST-07 · Riprogrammazione Android sovrascriveva modifiche concorrenti — alta

- Aprire la riprogrammazione di una spesa scaduta, salvare una nota da un altro flusso e confermare la nuova data con la vecchia riga. Prima del fix la data cambiava e la nota spariva, riprodotto nella chiamata al ViewModel.
- Fix `8990740`: aggiorna solo la data sulle righe ancora pianificate. Una riga eliminata o già confermata non viene ricreata né resa pianificata.
- Regressione verde in italiano chiaro e tedesco scuro 1,8×. Lato iOS la riprogrammazione modifica il record SwiftData vivo senza riscrivere gli altri campi; percorso ordinario collaudato negli scenari R-10.

## ST-09 · Attesa insufficiente nel test iOS Salta mese — in verifica

- Il primo giro R-00–R-28 ha fallito l'asserzione immediata di chiusura dell'editor dopo conferma. Il FAB risultava già presente dietro il foglio e la sua presenza non era una barriera per la transizione.
- Il test ora attende esplicitamente la chiusura dell'editor, poi verifica che l'occorrenza del mese sia sparita. Rilancio mirato da fare prima di attribuire il problema al solo test.
