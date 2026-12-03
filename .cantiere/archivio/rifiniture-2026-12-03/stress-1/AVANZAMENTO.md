# Collaudo Bucktrail · rifiniture-1

Aggiornato 2026-12-03 07:15 CET. Base 45cb550.

- ST-01 swipe Android crash di concorrenza riprodotto e corretto, regressione diretta e swipe IT/DE su entrambe le piattaforme. ST-02 test migrazione Room corretto. ST-03 Movimenti Android 2.000 righe, lazy da 2.000 a 11/5 a seconda della dimensione testo. ST-05 percentuali Android uniformate. ST-06 paywall Android prima dell'editor. ST-07 Riprogramma aggiorna solo la data del movimento ancora pianificato. Commit e limiti in ERRORI.md.
- Android fixture monetaria ST-04 verde su saldi, proiezione, Conti, Budget, Obiettivi e Statistiche, IT/DE. Le stesse cifre saranno verificate su iOS via nuova fixture isolata DEBUG. Primo build-for-testing iOS riuscito.
- CRUD Android e CSV/JSON/PDF verificati 11/11 strumentati IT chiaro / DE scuro 1,8× dopo ST-07. Anche R-06, R-24–R-26 e sola lettura verdi con test mirati. Catture in ST-01/, ST-03/, ST-04/, ST-06/, rifiniture/, flussi/.
- Suite UI iOS R-00–R-28 partita alle 06:47, log rifiniture/ios-r00-r28.log sul solo B. Primo fallimento test Salta mese, attesa rafforzata e rilancio pendente (ST-09). La sessione ios-stress attende la fine della priorità e poi esegue ST-04/2.000 righe/swipe fissa scaduta.
- Android ST-08 baseline importi grandi a testo 2× automatizzato in coda, log ST-08/android-before.log. Poi Protezione avanzata: fake Supabase locale già avviato su porta 58260, nessuna richiesta reale. Il debug normale ha endpoint supabase-finto.invalid.
- Restano altre classi iOS, Android strumentale complessivo, import reale e flussi piattaforma, prestazioni iOS, due suite finali e grafo. Usare INVENTARIO.md come matrice; fin qui solo esiti provati vanno segnati.
