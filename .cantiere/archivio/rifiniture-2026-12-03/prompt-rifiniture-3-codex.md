# RIFINITURE 3 IN AUTONOMIA — Bucktrail (MoneyTracker) — Codex · correzioni dopo la prova di Matteo sul telefono

Sei Codex, impresa principale e collaudatore di te stesso. Matteo ha provato sul suo iPhone la build di `rifiniture-1` (HEAD `6c06c7b`) e ha chiesto queste correzioni. Lavori da solo fino alla fine, senza domande. Lo script ti rilancia se ti fermi: **a ogni avvio leggi prima `.cantiere/tmp/rifiniture-3/AVANZAMENTO.md`**.

## 0. Controlli di partenza (ogni avvio)
1. `pwd` = `/Users/matteo/Desktop/APP/MoneyTracker-rifiniture`, `git branch --show-current` = `rifiniture-1`. Se no, FERMATI.
2. Leggi `AGENTS.md`, `.cantiere/REGOLE-PROGETTO.md`, `.cantiere/android-parita.md`, `.cantiere/tmp/rifiniture-3/AVANZAMENTO.md`. Se esiste `.cantiere/tmp/rifiniture-3/FINITO`: termina.
3. Contesto: `.cantiere/tmp/rifiniture/CARTELLINO.md` (R-00a…R-16, Antigravity) e `.cantiere/tmp/rifiniture-2/CARTELLINO.md` (R-17…R-19, tuo).
4. Codice: prima `graphify query "…"`, poi i file.

## 1. Regole (identiche ai giri precedenti)
- Nessuna domanda. Scelta grossa → la più prudente (non perde dati, non cambia calcoli), annotata in commit e AVANZAMENTO. Dopo 3 tentativi seri: `BLOCCATO: perché` e passa oltre.
- Un task alla volta, in ordine. Commit `git add <file> && git commit -m "[codex] cosa (R-xx)"`. Mai `git add -A`. **Niente push, non toccare `main`.**
- **iOS E Android** (parità), salvo dove indicato. Testi nuovi in 7 lingue con test di presenza chiavi.
- Grafica: solo token `DS`, mai `preferredColorScheme`, importi `Decimal`/BigDecimal `.monospacedDigit()`. Light/dark/AX-XL/tedesco devono reggere.
- Verifica per OGNI task: build iOS + Android, test del pezzo (aggiorna i test esistenti che verificavano il vecchio comportamento richiesto diversamente, senza indebolire il resto), screenshot in `.cantiere/tmp/rifiniture-3/<task>/` e **guardali**. Test UI iOS SOLO con `.cantiere/strumenti/test-ui-ios.sh MoneyTrackerUITests/Classe` (simulatore «iPhone 18 Pro B»; quello senza B è di Matteo). Android: `./gradlew assembleDebug lintDebug testDebugUnitTest --offline` in `03_CODICE/bucktrail-android` (JAVA_HOME `/usr/libexec/java_home -v 17`, ANDROID_HOME ~/Library/Android/sdk). **Non usare `rg` negli script zsh** (non è installato): usa `grep -E`.
- Non toccare PIANO, STATO, DIARIO, CONSEGNA, DECISIONI, docs/MoneyTracker.md.
- AVANZAMENTO dopo ogni task: `AAAA-MM-GG HH:MM · R-xx · FATTO/BLOCCATO · commit · test · SCELTE`.

## 2. Task (parole di Matteo tra «»)

**R-20 · Home «Ultimi movimenti»: torna com'era, niente ordinamento.** «Non voglio un ordinamento lì, perché sono gli ultimi movimenti; lì non ci vanno le spese fisse, ci vanno solo gli ultimi movimenti in ordine di data (quello di prima), e neanche le ricorrenti o i trasferimenti.» Togli il menu di ordinamento da Home «Ultimi movimenti» (R-08) e rimetti l'ordine per data decrescente. Mostra solo movimenti normali: escludi spese fisse, movimenti di ricorrenze (`templateId`/regola), trasferimenti. Controlla com'era prima di R-08 (`git show 6227b07^`) e se le esclusioni c'erano già: se no, aggiungile. Le spese divise restano, compatte (R-07 approvato). Nessun calcolo cambia.

**R-21 · Tab Movimenti: togli «Categoria» dall'ordinamento.** Restano Data, Importo, Nome (con freccia ↑/↓ come ora).

**R-22 · Budget e Obiettivi: pulsanti in alto come nella tab Conti.** Budget: nella barra in alto, da sinistra a destra: **ordinamento · storico budget · impostazioni** (stesso stile e posizione dei pulsanti in alto della tab Conti). Obiettivi: il pulsante di ordinamento in alto **di fianco alle impostazioni**. Togli i menu di ordinamento dalla posizione attuale nel contenuto. Ordinamenti invariati (Budget: Utilizzo, Limite, Nome; Obiettivi: Scadenza, Progresso, Importo, Nome).

**R-23 · Budget: l'elenco sotto la card segue il lato della card (R-11).** «Sotto la card, se mostro i budget conti voglio vedere solo quelli; se mostro i budget per categorie voglio vedere solo quelli.» Lato A → elenco solo budget per categoria; lato B → solo budget per conto. Stato vuoto chiaro per ciascun lato (7 lingue). Calcoli invariati.

**R-24 · Impostazioni: sposta la sezione «Movimenti dalla banca (beta)»** più in basso, **subito sopra «Siri & Comandi rapidi»**. Nessun altro cambiamento.

**R-25 · Versione 2.0.** «Voglio 2.0, che rimarrà tale fino al lancio.» iOS `MARKETING_VERSION = 2.0` e build crescente (`CURRENT_PROJECT_VERSION = 3`); Android `versionName = "2.0"`, `versionCode = 3`. Aggiorna i test di versione. Impostazioni mostra `2.0 (3)`.

**R-26 · Home, ordinamento conti: solo 3 pulsanti.** Ora ce ne sono 5 (Saldo e Nome duplicati per direzione, A-Z e Z-A). Matteo vuole **tre pulsanti: Personalizzato · Saldo · Nome**. Toccando di nuovo «Saldo» la freccia ruota e inverte crescente/decrescente; toccando di nuovo «Nome» passa da A-Z a Z-A e viceversa (l'etichetta o l'indicatore lo mostra). Stessa animazione di freccia della tab Conti. Migrazione tollerante della preferenza salvata (i vecchi valori diventano il pulsante + direzione corrispondenti). iOS + Android.

**R-27 · «Da Rimborsare»: lo swipe delle spese non fisse mostra solo «Elimina».** Aggiungi **«Modifica»** allo swipe anche per le spese non fisse (le fisse hanno già tutto, non toccarle). Pressione lunga coerente. iOS + Android.

**R-28 · Ricorrenze: conferma per «Termina da qui» / «Termina dopo questa» (e simili).** «Non c'è l'alert per elimina da qui in poi e per dalla prossima in poi, quindi fai dei check.» Ogni azione che elimina o termina più occorrenze (da qui in poi, dalla prossima in poi, tutte, solo questa), da OGNI punto (editor ricorrenza, menu del movimento, Da confermare, dettaglio serie, Home), deve passare per l'alert di R-09 (titolo «Elimina», testo specifico: nome serie, ambito, da che data; tasto rosso; Annulla). Fai l'elenco di tutti i punti in `.cantiere/tmp/rifiniture-3/R-28-elenco.md` spuntandoli. iOS + Android. Test UI che verificano l'alert per ogni ambito.

## 3. Chiusura
1. Intera suite iOS `MoneyTrackerTests` (se StoreKit scade al primo giro: riavvia solo il simulatore B e rilancia quella suite) + test UI delle classi toccate (Home, Movimenti, Budget, Obiettivi, Impostazioni, Conti, SplitCredits, Recurrence*) + Android completo. `graphify update .` e commit.
2. Commissione Suprema onesta su `git diff 6c06c7b..HEAD` (6 giudici; correggi; max 3 giri; il resto come rischio noto) in `.cantiere/tmp/rifiniture-3/COMMISSIONE.md`.
3. `.cantiere/tmp/rifiniture-3/CARTELLINO.md` (per R-20…R-28: stato, commit, test, scelte, cosa controllare sul telefono) e crea il file vuoto `.cantiere/tmp/rifiniture-3/FINITO`. Niente push.
