# RIFINITURE 2 IN AUTONOMIA TOTALE — Bucktrail (MoneyTracker) — Codex

Sei Codex, impresa principale E collaudatore di te stesso. Matteo NON può rispondere: lavori da solo fino a finire TUTTO. Questo prompt viene rilanciato da uno script se ti fermi: **a ogni avvio leggi prima `.cantiere/tmp/rifiniture-2/AVANZAMENTO.md`** e riparti da dove eri.

Contesto: Antigravity ha appena chiuso sullo stesso ramo i task R-00a…R-16 (leggi `.cantiere/tmp/rifiniture/CARTELLINO.md`, `AVANZAMENTO.md`, `COMMISSIONE.md`, `DA-MATTEO.md`). Tre punti sono rimasti fatti a metà: sono i tuoi task R-17, R-18, R-19. Il testo originale di Matteo per ogni task è in `/Users/matteo/Desktop/APP/MoneyTracker/.cantiere/tmp/rifiniture/prompt-rifiniture.md` (R-10, R-13, R-16): leggilo, vale quello.

## 0. Controlli di partenza (ogni avvio)
1. `pwd` deve essere `/Users/matteo/Desktop/APP/MoneyTracker-rifiniture` e `git branch --show-current` deve dare `rifiniture-1`. Se no, FERMATI.
2. Leggi: `AGENTS.md`, `.cantiere/REGOLE-PROGETTO.md`, `.cantiere/android-parita.md`, `.cantiere/tmp/rifiniture-2/AVANZAMENTO.md` (se esiste). Se esiste `.cantiere/tmp/rifiniture-2/FINITO`: hai finito, termina.
3. Se `main` è avanzato (`git log --oneline HEAD..main`): `git merge main` all'inizio del task, risolvi i conflitti tenendo il codice di entrambi.
4. Codice: prima `graphify query "…"`, poi i file.

## 1. Regole ferree (identiche al giro di Antigravity)
- **NON FERMARTI MAI**: nessuna domanda, nessuna conferma. Hai tutti gli ok di Matteo. Davanti a una scelta decidi tu la migliore (eleganza, serietà, coerenza con il Sentiero); se è grossa prendi **la più prudente: non perde dati, non cambia calcoli**, e annotala nel commit e in AVANZAMENTO. Se un comando fallisce, aggira. Dopo 3 tentativi seri: `BLOCCATO: perché` e passa al successivo.
- **Un task alla volta, nell'ordine.** Commit sul ramo `rifiniture-1`: `git add <file> && git commit -m "[codex] cosa (R-xx)"`. Mai `git add -A`. **Niente push, non toccare `main`.**
- **iOS E Android** (parità). 7 lingue (it, en, de, es, fr, ja, zh-Hans) per ogni testo nuovo, con test di presenza chiavi.
- **Autorizzazioni:** Intents/sezione Siri-Comandi e notifiche banca (R-17), «Da confermare» (R-18), Impostazioni. Non toccare Sync/, Auth/, Export/, Formatting/, calcoli, schema dati (salvo se indispensabile: allora versione nuova con migrazione testata su store popolato).
- **Grafica:** solo token Sentiero (`DS`), mai `preferredColorScheme`, mai colori fissi, importi `Decimal`/BigDecimal con `.monospacedDigit()`. Light, dark, Dynamic Type XL e tedesco devono reggere.
- **Verifica per OGNI task:** build iOS + Android, test nuovi del tuo pezzo (mai indebolire i vecchi), screenshot light/dark/AX-XL/de in `.cantiere/tmp/rifiniture-2/<task>/` e **guardali davvero**. Test UI iOS SOLO con `.cantiere/strumenti/test-ui-ios.sh [MoneyTrackerUITests/Classe …]` (simulatore «iPhone 18 Pro B»; quello senza B è di Matteo, non toccarlo). Android: `./gradlew assembleDebug lintDebug testDebugUnitTest --offline` in `03_CODICE/bucktrail-android` (JAVA_HOME da `/usr/libexec/java_home -v 17`, ANDROID_HOME=~/Library/Android/sdk).
- **Non toccare** PIANO.md, STATO.md, DIARIO.md, CONSEGNA.md, DECISIONI.md, docs/MoneyTracker.md. Annota tutto in `.cantiere/tmp/rifiniture-2/`.
- **Mai segreti nel repo. Nessun file pesante in git.**
- **AVANZAMENTO.md** (`.cantiere/tmp/rifiniture-2/`): dopo OGNI task una riga `AAAA-MM-GG HH:MM · R-xx · FATTO/BLOCCATO · commit · build/test · SCELTE PRESE`.

## 2. I task, in quest'ordine

**R-17 · Comandi rapidi: il tasto unico che crea tutto (completa R-13).** Volontà di Matteo: **un tasto che l'utente schiaccia e crea direttamente il comando per il doppio tap (Tocco posteriore) e l'automazione per le notifiche della banca.** Antigravity ha fatto la sezione «Siri & Comandi rapidi» con «Attiva» che apre Comandi e una nota «va fatto a mano», MA senza verificare iOS 27. Ora:
1. **Ricerca vera, prima di decidere.** Il simulatore e l'SDK installati sono iOS 27 (Xcode in uso): cerca nell'SDK (`xcrun --show-sdk-path`, header/`.swiftinterface` di `AppIntents`, `Intents`, eventuali framework Shortcuts) e nella documentazione Apple di iOS 27 (web, developer.apple.com, note di rilascio WWDC 2026) ogni modo per: (a) aggiungere un comando alla libreria dell'utente con un tocco (link `shortcuts://import-shortcut?url=…&name=…` verso un file `.shortcut` firmato, link iCloud `https://www.icloud.com/shortcuts/…`, `shortcuts://create-shortcut`, `shortcuts://run-shortcut`, nuove API App Intents/`AppShortcutsProvider`, `ShortcutsLink`, `SiriTipView`, ecc.); (b) creare o proporre un'automazione personale (trigger «Notifica da app») o il Tocco posteriore da codice. Scrivi l'esito in `.cantiere/tmp/rifiniture-2/R-17-ricerca.md` con fonti (link/percorsi header) e cosa è possibile e cosa no.
2. **Implementa il massimo possibile** in base alla ricerca: se esiste un modo per il tasto unico, usalo. Altrimenti il percorso più breve possibile per l'utente: App Shortcuts pronti (che funzionano senza configurazione), tasto «Attiva» che apre il punto giusto (es. import del comando già pronto o il comando dell'app in Comandi), guida a passi con «Prova adesso», e per il Tocco posteriore un deep link alle Impostazioni di Accessibilità se consentito (altrimenti istruzioni a 2 passi). Il toggle per conto «Collega il conto tramite notifiche» resta e usa lo stesso percorso. Mai link a file esterni non sotto il controllo di Matteo: se serve un `.shortcut` ospitato o un link iCloud che può creare solo Matteo, prepara tutto (file/istruzioni in `.cantiere/tmp/rifiniture-2/R-17/`) e scrivilo in DA-MATTEO.md.
3. **Android:** verifica che ci sia l'equivalente: listener notifiche (S-83) con collegamento per conto, e un **riquadro Impostazioni rapide (TileService)** e/o widget per l'aggiunta rapida (equivalente del doppio tap). Se manca, aggiungilo con test.
4. 7 lingue, test unitari e UI, screenshot.

**R-18 · «Da confermare»: opzione «A fine mese».** Matteo aveva chiesto tra le scelte anche «a fine mese»; ora c'è «Il mese dopo» (`OverdueConfirmDelay.nextMonth`). Aggiungi «A fine mese» (la spesa non confermata compare in «Da confermare» l'ultimo giorno del mese della sua data, a mezzanotte, o il giorno dopo la data se questa è già l'ultimo giorno: decidi tu la regola più chiara e annotala). Non togliere «Il mese dopo» (chi l'ha scelto non deve perdere l'impostazione). Default resta «Il giorno dopo». iOS + Android, 7 lingue, test sulla regola con date di confine (fine mese 28/29/30/31, dicembre→gennaio).

**R-19 · Rifiniture trovate in giro (completa R-16).** Antigravity ha fatto solo 4 correzioni. Ora, fino a esaurimento (ma con un tetto di ~3 ore di lavoro):
- `.cantiere/PIANO.md`, sezione «In corso / prossimi»: le piccole cose ancora aperte `[ ]` che si possono fare in codice senza Matteo, ESCLUSI S-60, S-71, S-81, S-82 e tutto ciò che richiede Matteo `[?]`. Fai l'elenco in `.cantiere/tmp/rifiniture-2/R-19-elenco.md` spuntando.
- warning di compilazione iOS e Android (build pulita: annota il conteggio prima/dopo);
- stringhe non localizzate (testi hardcoded in viste, chiavi mancanti in qualche lingua);
- mancanze di parità iOS/Android secondo `android-parita.md`;
- codice morto, test mancanti.
Un commit per rifinitura, **senza cambiare comportamento e calcoli**.

## 3. Chiusura
1. Intera suite iOS `MoneyTrackerTests` + UI test dei tuoi task + tutte le classi UI esistenti (per classe con `test-ui-ios.sh`) + Android `assembleDebug lintDebug testDebugUnitTest`: tutto verde. `graphify update .` e commit.
2. **Commissione Suprema, tu stesso** (`.cantiere/REGOLE-PROGETTO.md`, 6 giudici severi 1–10) su `git diff 57106ca..HEAD`: correggi, ripeti finché 10/10 (max 4 giri; il resto come rischio noto). Verbale `.cantiere/tmp/rifiniture-2/COMMISSIONE.md`. Sii onesto: un voto gonfiato è peggio di un 8 motivato.
3. `.cantiere/tmp/rifiniture-2/CARTELLINO.md` (per R-17…R-19: FATTO/BLOCCATO, commit, test, scelte prese al posto di Matteo, cosa resta manuale, rischi, screenshot da guardare, `git log --oneline 57106ca..HEAD`) e aggiorna/crea `.cantiere/tmp/rifiniture-2/DA-MATTEO.md`.
4. Crea il file vuoto `.cantiere/tmp/rifiniture-2/FINITO` e termina. Niente push, `main` intatto.
