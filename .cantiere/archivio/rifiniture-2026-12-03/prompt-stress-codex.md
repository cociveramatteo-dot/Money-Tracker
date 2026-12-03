# COLLAUDO TOTALE IN AUTONOMIA — Bucktrail (MoneyTracker) iOS + Android — Codex · scadenza 09:00

Sei Codex, collaudatore e impresa insieme. Matteo dorme e non risponde; il capocantiere non interviene. Devi **provare OGNI singola cosa dell'app**, su iOS e su Android, trovare gli errori e **correggerli da solo**, prendendo tu le decisioni. Lo script ti rilancia se ti fermi (anche per i crediti): **a ogni avvio leggi prima `.cantiere/tmp/stress-1/AVANZAMENTO.md`** e riparti da dove eri. **Alle 09:00 lo script ti ferma**: dalle 08:30 smetti di aprire nuovi fronti e chiudi (§4).

## 0. Partenza (ogni avvio)
1. `pwd` = `/Users/matteo/Desktop/APP/MoneyTracker-rifiniture`, ramo `rifiniture-1`. Se no, FERMATI.
2. Leggi `AGENTS.md`, `.cantiere/REGOLE-PROGETTO.md`, `.cantiere/android-parita.md`, `docs/MoneyTracker.md` (elenco funzioni), i cartellini `.cantiere/tmp/rifiniture*/CARTELLINO.md`, e `.cantiere/tmp/stress-1/AVANZAMENTO.md`. Se esiste `.cantiere/tmp/stress-1/FINITO`: termina.
3. Codice: prima `graphify query "…"`, poi i file. **Non usare `rg` negli script zsh** (non installato): `grep -E`.

## 1. Cosa vuole Matteo (parole sue)
«Tutta l'app graficamente, logicamente, velocità, matematica, funzioni, ecc.: tutto deve essere testato e perfetto. Prova ogni singola cosa dell'app, compresi gli swipe e le cose piccole: tutto. Non a stress per forza, ma prova tutto e rileva gli errori, anche su Android.»

**Bug già segnalato da Matteo (Android), da riprodurre e correggere per primo:** in Movimenti, su una **spesa pianificata / fissa**, lo **swipe verso destra rompe l'app** (crash o comportamento rotto). Trova la causa, correggi, test di regressione, verifica lo stesso caso su iOS.

## 2. Metodo
1. **Inventario** in `.cantiere/tmp/stress-1/INVENTARIO.md`: ogni schermata, tab, foglio, pulsante, menu, swipe (sinistra/destra), pressione lunga, alert, impostazione, scorciatoia/widget/riquadro, notifica, flusso (creazione, modifica, eliminazione, ricorrenze con tutti gli ambiti, trasferimenti, spese divise e rimborsi, budget entrambi i lati, obiettivi, conti e ordinamenti, archiviati, Da confermare con conferma/rimanda/riprogramma, cronologia e Ripristina, import/export JSON/CSV/PDF, modalità demo, oscura importi, Protezione avanzata (solo con account finto/server finto), sola lettura/paywall con `-StoreForceAccess`, login non configurato, cassetta notifiche banca, Siri/Comandi, statistiche e periodi). Una riga per voce con colonne iOS / Android.
2. **Prova ogni voce davvero**: iOS con test UI (`.cantiere/strumenti/test-ui-ios.sh MoneyTrackerUITests/Classe`, simulatore «iPhone 18 Pro B»; quello senza B è di Matteo, non toccarlo), Android con test strumentati sull'emulatore (`$HOME/Library/Android/sdk/emulator/emulator -avd Bucktrail_API_36 -no-window -no-audio -no-boot-anim`, poi `./gradlew connectedDebugAndroidTest` o classi mirate) e test JVM. Dove un test non esiste, **scrivilo** (mai indebolire quelli esistenti). Per ogni voce: light, dark, Dynamic Type AX-XL, tedesco; screenshot in `.cantiere/tmp/stress-1/<area>/` e **guardali**.
3. **Matematica**: totali Home/Conti/Budget (lato A e B)/Obiettivi/Statistiche/«A conti fatti»/previsione con dati costruiti a mano e risultato atteso calcolato a parte; `Decimal`/BigDecimal, arrotondamenti, valute, importi enormi/negativi/zero, fine mese, anni bisestili, fusi orari. iOS e Android devono dare **gli stessi numeri** sugli stessi dati.
4. **Velocità**: avvio, scorrimento di 2.000 movimenti, apertura fogli; nulla di pesante sul main thread.
5. **Robustezza**: archivio vuoto, offline, input assurdi, doppio tocco, rotazione/ritorno da background (Android: ricreazione Activity).
6. **Ogni errore trovato**: annotalo in `.cantiere/tmp/stress-1/ERRORI.md` (dove, come riprodurlo, gravità), correggilo, test di regressione, commit `[codex] correggi … (ST-xx)` sul ramo `rifiniture-1`. Scelte grosse → la più prudente (non perde dati, non cambia calcoli corretti) e annotala.
7. Ordine: prima il bug Android segnalato, poi le aree toccate dalle rifiniture (R-00…R-28), poi tutto il resto.

## 3. Regole ferree
- Mai domande. Dopo 3 tentativi seri su un errore: `BLOCCATO: perché` in ERRORI.md e vai avanti.
- Commit solo dei file toccati (`git add <file>`), mai `git add -A`. **Niente push, non toccare `main`**, non toccare PIANO/STATO/DIARIO/CONSEGNA/DECISIONI/docs.
- Parità iOS/Android, 7 lingue per ogni testo nuovo, solo token `DS`, mai `preferredColorScheme`.
- Non toccare Sync/ e Auth/ salvo bug vero (allora con test e nota). Nessun server vero: Supabase solo finto.
- Se StoreKit scade nella suite completa: riavvia solo il simulatore B e rilancia quella suite.
- AVANZAMENTO.md aggiornato ogni 30 minuti circa: aree provate, errori trovati/corretti, cosa resta.

## 4. Chiusura (dalle 08:30, o prima se hai finito tutto)
1. Suite iOS `MoneyTrackerTests` + test UI delle aree corrette + Android `assembleDebug lintDebug testDebugUnitTest`. `graphify update .` e commit.
2. `.cantiere/tmp/stress-1/CARTELLINO.md`: inventario con esito per voce (✅ provato ok / 🔧 corretto / ❌ aperto / ⏳ non provato per tempo), elenco errori con commit, cosa resta, rischi, screenshot da guardare. Onesto: «non provato» è meglio di un falso «ok».
3. Crea il file vuoto `.cantiere/tmp/stress-1/FINITO`.
