# STRESS TEST TOTALE 360° — 2026-12-10 (mandato di Matteo, lavoro autonomo)

Mandato: 3 h iOS, poi 3 h Android (mai insieme). Uso regolare da utente meticoloso, ogni funzione, visivo + logico; anche «nel tempo» (6+ mesi di dati vecchi, ricorrenze, cambi mese/anno, migrazioni). Problemi: risolti da me, decisioni mie. «Perfetta, a prova di bomba».
Regole: solo ramo `redesign-sentiero`; zone intoccabili (AGENTS.md) salvo bug chiaro e piccolo; simulatore «iPhone 18 Pro B» (mai quello di Matteo); mai Supabase reale; mai installare sul telefono di Matteo.

## Come riprendere (se la sessione si interrompe)
Leggi questo file: fase corrente, righe «Fatto», «Da fare». Continua dalla prima casella non spuntata. Aggiorna qui a ogni blocco e committa.

## Fasi
- [x] F0 chiusura aperti: «?» Movimenti (fatto), S-93f (fatto), StoreKit test blocco 600 s, S-91v, chiusura voci [~]
- [x] F1 iOS (3 h): 1a unitari+UI suite complete · 1b giro per schermata (Home, Movimenti, Conti, Statistiche, Pianifica, Impostazioni, form, split, import, banca, guida) light/dark/XL/de · 1c dati invecchiati 6–36 mesi (generatore) + avanzamento tempo (ricorrenze, fine mese/anno, bisestile) · 1d migrazioni e backup/ripristino/export · 1e robustezza (vuoto, enormi, testi lunghi, offline)
- [x] F2 Android (3 h): stesse aree con emulatore Bucktrail_API_36, JVM + strumentati, dati vecchi, rotazione, kill, lingue
- [x] F3 chiusura: docs, DIARIO/CONSEGNA/PIANO, commit, cartellino

## Log
| Ora | Area | Esito | Bug trovati/corretti |
|---|---|---|---|
| 01:40 | F0 | 🟢 | «?» tolto da Movimenti (iOS+Android, test UI aggiornati, passa). S-93f: BankTransferDraftTests ora `.serialized`, 3×16/16 verdi. StoreKitIntegrationTests/storeKitSessionEndToEnd: blocco 600 s anche da solo = limite ambiente (SKTestSession non legge la cartella su Desktop, vedi commissione 02/12), NON bug del codice: si lancia con `-skip-testing:MoneyTrackerTests/StoreKitIntegrationTests/storeKitSessionEndToEnd` |
| 03:35 | F1a iOS | 🟢 | Unitari 735/735. UI completa 160 test: 153 ok, 5 saltati, 2 KO (SplitFlow testDoubleTapOnSavePayment…, TransactionFlow testAddEditDeleteTransaction) = instabilità a fine run di 2 h (simulatore stanco): da soli passano entrambi |
| 03:35 | F1c iOS tempo | 🟢 | Nuovo `RecurringTimeTravelStressTests` (4 test): 48 mesi di apertura mensile, mensile al 31, annuale 29/2, settimanale su ora legale/capodanno, pausa 10 mesi = uso continuo, pausa >36 mesi limitata. Nessun bug dell'app (2 errori erano del test) |
| 03:45 | F1e iOS volumi | 🟢 | Nuovo `AgedDataVolumeStressTests`: 3 anni, 8 conti, ~4.600 movimenti, saldi esatti al centesimo, elimina conto senza orfani, 1 s |
| 03:50 | F1d iOS import | 🔴→🟢 | **BUG REALE trovato e corretto**: dopo «Sostituisci» su ~50.000 movimenti l'«Annulla» falliva con «backup mancante» (il backup automatico ha 50.001 righe e il lettore rifiutava >50.000). Fix: `ImportReader.read(..., enforceRowLimits:)`, il backup automatico non ha tetto righe (`ImportApplier`, log errore reale). Da verificare se Android ha lo stesso difetto (F2) |
| 04:05 | F1b iOS visivo | 🔴→🟢 | Nuovo `StressTourUITests` (5 schede × chiaro / scuro / tedesco+testo accessibile). **2 difetti reali corretti**: (1) Conti a testo accessibile: nome conto spezzato a metà parola («Girokon/to») → riga impilata (`AccountRow`); (2) ordine dei conti non deterministico (`@Query` senza sort: l'ordine «storico» cambiava tra avvii) → ordinato per creazione poi nome (Conti e Home). Test Conti/ordinamento/flussi 12/12 verdi |
| 04:10 | F1b iOS visivo 2 | 🟢 | Menu «+», Nuovo movimento, Impostazioni (5 pagine) in tedesco scuro a testo accessibile: nessun taglio/sovrapposizione. **FASE iOS CHIUSA** (nota: gli orari delle righe precedenti 04:05 sono indicativi, l'ora vera è ~03:55–04:10) |
| 04:20 | F2a Android unitari | 🔴→🟢 | JVM completi verdi. **Stesso BUG dell'import trovato su Android** (`ImportApplier` Annulla Sostituisci con backup >50.000 righe → copia mancante): corretto con `enforceRowLimits=false` per il backup automatico + test di regressione `automaticBackupAboveRowLimitIsReadableForUndo` |
| 04:35 | F2b Android strumentati | 🔴→🟢 | Suite connessa 68 test: 6 KO. Cause: (1) **PDF scritto in place** (letto/condiviso a metà → «Unable to load the document»): ora file temporaneo + sostituzione atomica (`Exports.kt`); (2) 2 test banca + 1 impostazioni testavano la funzione archiviata (flag S-93a spento) → `assumeTrue(flag)`; (3) test giroconto cercava il nome salvato in italiano mentre la ricerca usa il titolo localizzato (comportamento app corretto) → test reso indipendente dalla lingua; (4) creazione conto instabile, passa da sola. 4 classi rilanciate: verdi |
| 04:25 | F2c Android | 🟢 | Nuovo `RecurringTimeTravelStressTest` (4 test JVM, 4 anni) e `StressTourUiTest` (giro visivo scuro + testo 1,5×: Home, Movimenti senza «?», Statistiche, Pianifica, Conti, menu +, Impostazioni: nessun taglio). Suite finale: JVM 725 (3 saltati) 0 KO · strumentati 72/72 verdi. Limite: tedesco su emulatore non applicabile (lingua per-app non supportata; parità 7 lingue verificata dai test sulle stringhe) |
| fine | F2d/F3 | 🟢 | Monkey Android 35.000 eventi (3 seed): 0 crash; 2 «ANR» = «nessuna finestra con focus» (avvio/schermata di sistema), thread principale libero → non è un difetto dell'app. Release R8 + lint ok. Docs v3.46, DIARIO, CONSEGNA, PIANO, STATO aggiornati |
