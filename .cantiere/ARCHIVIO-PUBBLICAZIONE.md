# ARCHIVIO PUBBLICAZIONE — congelato il 2026-12-03 15:59

> Matteo ha rimandato il lancio a data indefinita (dopo il meet Startup Geeks): l'app resta sua.
> Queste voci **non sono da fare**: non vanno proposte, ricordate né messe nei riepiloghi, nei cartellini,
> in PER-MATTEO o nei checkpoint. Si riaprono SOLO quando Matteo dice di voler pubblicare.
> Istruzioni passo passo conservate: `.cantiere/archivio/pubblicazione/istruzioni-matteo-2026-12-02.md`.

## Voci archiviate (elenco di Matteo)
- Google Play: account sviluppatore (25 $; account personale: 12 tester per 14 giorni).
- Apple Developer: 99 $/anno, dopo il controllo social del 6/12.
- Commercialista: P.IVA o no, dati fiscali, contatti pubblici da venditore.
- Google Cloud per il login Google (S-89q).
- Supabase: login Apple/Google, tabella degli acquisti, funzioni server (S-89s, S-92q4).
- App Store Connect e Play Console: prodotti «prova 7 giorni» (solo Apple) e «Bucktrail completo» 4,99 € (S-92q1, S-92q2).
- Colori e grafica di login, pagamento e bozze bancarie (S-89c, S-92c, S-83c).
- Testi per gli store.
- Termini d'uso: parte `[DA COMPLETARE]` da far vedere a un professionista, poi ripubblicare il sito.
- Tour nuovo della demo (S-91).
- Firma Android di pubblicazione.
- Pagine degli store: schermate, descrizioni, moduli privacy, note per i revisori.
- Login, acquisti, rimborso e notifiche banca su telefoni veri con account di prova (S-89t, S-92t, S-83t).
- TestFlight, test chiuso Google, accensione dei due interruttori (`SocialAuthConfig`, `StoreConfig`) e invio in revisione.

## Aggiunte dal capocantiere (servono solo per vendere; Matteo può rimetterle fra i lavori)
- Collegamento bancario diretto S-60/S-61, modello economico, verifiche S-60t (testo sotto).

## Testo originale tolto dal PIANO

### Collegamento bancario diretto (S-60) — aggiunto dal capocantiere

- [?] **S-60t/S-61 · Modello economico del collegamento bancario — decisioni di Matteo 2026-11-25, tutto in `.cantiere/banca-modello-economico.md`.** Abbonamento facoltativo a parte (l'app resta 4,99 € una tantum): due livelli (fino a 2 e fino a 6 banche), mensile o annuale con sconto (≈ 2 mesi gratis), pagamento solo via Apple/Google, prezzi da fissare DOPO il preventivo di Enable Banking (costo per conto `c` e fattura minima ignoti). Matteo: (1) tipo di account Apple Developer, (2) inviare la mail del §9 a Enable Banking e incollare la risposta, (3) domande §8 al professionista (incluse P.IVA per vendere via store e per essere cliente di Enable). Poi: rifare le tabelle, aggiornare `progetto-banca.md` §12.2 e DECISIONI.md, scrivere il progetto esecutivo S-61 (acquisti in-app + verifica lato server su Supabase). Nessun codice prima. Non passa davanti a S-50.
- [ ] **Collegamento bancario facoltativo (S-60) — progetto esecutivo pronto: `.cantiere/progetto-banca.md` (architetto, 2026-11-24).** Resta DOPO il lancio e DOPO S-50 (prerequisito: S-50a…m `[x]`), salvo diversa decisione di Matteo. Fornitore Enable Banking (piano B Salt Edge; GoCardless chiuso alle iscrizioni). Autorizzazione di Matteo a toccare Sync/, Auth/ e i punti minimi di Models/Persistence solo per S-60 (riferita dal capocantiere). Interruttori spenti fino a S-60v. Task sotto, in ordine (§11 del progetto).
  - [ ] **S-60a · Contratto e vettori condivisi (Python)** → capocantiere/operaio Claude Code · progetto §3.4, §4.3–4.4, §5, §10.2, §11.3
  - [ ] **S-60b · Edge Function `bank` (TypeScript, test Node)** → capocantiere/operaio Claude Code · §3, §10.3 T2–T4 · dopo S-60a
  - [ ] **S-60c · SQL S-60 + server finto bank** → capocantiere/operaio Claude Code · §4.5, §10.2 · dopo S-60b · poi COLLAUDO BLOCCO 1 (collaudatore + stress-test sicurezza, S-60a…c)
  - [ ] **S-60d · Dominio puro iOS (`Domain/Bank/`, solo file nuovi)** → capocantiere/operaio Claude Code · §4.7, §10.2 · dopo collaudo 1
  - [ ] **S-60e · Dominio puro Android** → capocantiere/operaio Claude Code · §4.7 · dopo S-60d
  - [ ] **S-60f · Modelli iOS + SchemaV4** → capocantiere/operaio Claude Code · §4.2, §4.6 · dopo S-60e
  - [ ] **S-60g · Room 3→4** → capocantiere/operaio Claude Code · §4.2, §4.6 · dopo S-60f · poi COLLAUDO BLOCCO 2 (S-60d…g)
  - [ ] **S-60h · iOS: client e importatore** → capocantiere/operaio Claude Code · §3.4, §4.3–4.4, §5 · dopo collaudo 2
  - [ ] **S-60i · Android: client e importatore** → capocantiere/operaio Claude Code · idem · dopo S-60h
  - [ ] **S-60j · iOS: sync entità bancarie (chiaro + vault)** → capocantiere/operaio Claude Code · §4.8, §6 · dopo S-60i
  - [ ] **S-60k · Android: sync entità bancarie** → capocantiere/operaio Claude Code · §4.8, §6 · dopo S-60j
  - [ ] **S-60l · Interoperabilità + prova d'insieme col server finto** → capocantiere/operaio Claude Code · §10.3 T13, T17 · dopo S-60k · poi COLLAUDO BLOCCO 3 (collaudatore + stress-test, S-60h…l)
  - [ ] **S-60m · Link di ritorno (Universal/App Link, PKCE) + pagine landing + script sandbox** → capocantiere/operaio Claude Code · §3.5 · dopo collaudo 3
  - [ ] **S-60n · Interfaccia iOS + testi 7 lingue + screenshot** → capocantiere/operaio Claude Code · §7 · dopo S-60m
  - [ ] **S-60o · Interfaccia Android + testi + screenshot** → capocantiere/operaio Claude Code · §7 · dopo S-60n
  - [ ] **S-60p · Ciclo di vita (scollega, rinnovo, logout, elimina account) + stress-test** → capocantiere/operaio Claude Code · §3.6, §8.3 · dopo S-60o · poi COLLAUDO BLOCCO 4 (S-60m…p)
  - [ ] **S-60q · Commissione Suprema 10/10 + docs/MoneyTracker.md** → capocantiere/operaio Claude Code · §11.3 · dopo collaudo 4
  - [?] **S-60r · Matteo: banco di prova tecnico + prova guidata in sandbox (~40 min, una seduta)** → Matteo · istruzioni 📍▶️↩️ §11.4 · dopo S-60m (meglio dopo S-60q)
  - [ ] **S-60s · Analisi delle risposte reali della sandbox** → capocantiere/operaio Claude Code · §10.4, §11.3 · dopo S-60r
  - [?] **S-60t · Matteo: verifiche commerciali e legali (tipo account Apple, Enable Banking, professionista)** → Matteo · §9, §11.4 · si può fare SUBITO, blocca solo l'accensione
  - [?] **S-60u · Matteo: produzione, impronta release, dichiarazioni store, ok testi sito** → Matteo · §8.5, §11.4 · dopo S-60q, S-60s, S-60t
  - [ ] **S-60v · Accensione interruttori + privacy e FAQ del sito** → capocantiere/operaio Claude Code · §8.4, §11.3 · SOLO dopo S-60q, S-60s, S-60t, S-60u `[x]`

### S-89 · Login Apple/Google (codice già in main, spento in Release)

  - [ ] **S-89 · Login con Apple e Google (iOS + Android)** (Matteo 2026-11-30, riferimento: screenshot schermata «halo», `/Users/matteo/Downloads/IMG_8197.jpg`) → prima architetto (Opus), poi impresa, poi collaudo sicurezza · DOPO S-88 (non due lavori su import/auth insieme). Zona Auth/: autorizzata da Matteo come lavoro nuovo, fuori dal restyling. · 📐 **Progetto pronto 2026-12-01 (notte)**: `.cantiere/progetto-s89-login.md`
    - [x] (2026-12-01 17:10 Matteo: approvato; D1 **b** niente Apple su Android, D6 **b** nuovo identificativo «Bucktrail», resto come consigliato) **S-89z · Matteo approva il progetto** → decisioni in `.cantiere/da-approvare-2026-12-01.md` · 18 sotto-task: Matteo `[?]` S-89z approva + D1–D6, S-89c colori, S-89q Google Cloud, S-89r Apple Developer, S-89s Supabase; Antigravity S-89m (mockup), a, b, d, e, f, g, h; redattore S-89j (7 lingue), S-89k (privacy/Termini/FAQ); S-89t prove reali; S-89x collaudo sicurezza obbligatorio; S-89v2 dopo il lancio. Stima ~38,5 h imprese + 2,5 h Matteo.
    - [~] (2026-12-01 17:15 architetto Claude Code · Opus) **S-89p · Progetto aggiornato con le scelte di Matteo** → `.cantiere/progetto-s89-login.md` aggiornato: Apple su Android tolto (L5, §4.5, §6.6 percorso per chi ha l'email nascosta Apple: «Imposta una password» su iPhone + foglio su Android); niente ripiego web Google (L13); identificativo `com.bucktrail.app` (namespace Android invariato, L14, §19). Stima ≈ 38,5 h imprese + ~3 h Matteo.
    - [ ] **S-89i · Cambio identificativo app → `com.bucktrail.app`** (iOS bundle + test, App Group `group.com.bucktrail.app`, `applicationId` Android, scorciatoie, script, `test-ui-ios.sh`, REGOLE riga simctl; 20 righe in 10 file + la riga 5 di `docs/MoneyTracker.md` al checkpoint, elenco in progetto §19.2–19.4) → **Copilot** (riserva Antigravity) · 1,5 h · worktree `../MoneyTracker-s89i`, ramo `s89i-identificativo` da `main` **dopo la riunione S-88**, unito su `main` PRIMA di ogni altro task S-89 e di S-92q1/q2. Serve prima l'ok di Matteo alla riga `appGroupId` in `Persistence/SharedStore.swift` (zona intoccabile) [?].
    - [?] **S-89i2 · Trasloco dati sui telefoni di Matteo** (progetto §19.5: backup → app nuova → accesso e confronto → «Unisci» se mancano categorie → rifare Comandi/notifiche → cancellare la vecchia dopo una settimana) → **Matteo** + capocantiere · 0,5 h · dopo S-89i su `main`.
    - Eliminati con D1 b (2026-12-01): flusso web Apple/PKCE su Android, `AuthCallbackActivity`, Services ID Apple (A3), Redirect URL `bucktrail://auth-callback` (S3), script e rinnovo semestrale del secret Apple (R8). Ridotti: S-89g 7 → 5 h, S-89f 3 → 2,5 h, S-89x 3 → 2,5 h; aumentati per §6.6: S-89e 4 → 5 h, S-89j 1,5 → 2 h. S-89q/r/s ora dipendono da S-89i.
    - Schermata iniziale: 3 bottoni grandi «Continua con Apple», «Continua con Google», «Continua con email»; badge «Ultimo usato»; Privacy e Termini in fondo.
    - **L'accesso con email resta com'è oggi**, sia login sia registrazione, dietro il bottone «Continua con email».
    - Apple obbliga a offrire Apple se c'è Google (guideline 4.8). «Accedi con Apple» richiede l'account Apple Developer a pagamento (prova reale solo dopo). Google: client OAuth gratuito. Supabase supporta entrambi (signInWithIdToken).
    - Android: Google nativo (Credential Manager); Apple via web, da decidere se mostrarlo.
    - Da chiarire per l'architetto: Protezione avanzata E2E (la chiave dipende dalla password?), collegamento con account email esistenti con la stessa email (niente doppioni), aggiornare la privacy del sito (Google).
    - [?] **Colori della schermata: da decidere con Matteo** (colori Bucktrail/Sentiero, «dobbiamo capirli»): niente grafica definitiva prima della sua scelta.

### S-91 · Tour nuovo della demo

  - [ ] **S-91 · Tour della demo, nuovo e completo** → prima Matteo + capocantiere decidono gli argomenti (cosa si capisce da solo e cosa spiegare) e la forma (solo panoramica generale / panoramica + tab per tab / solo tab per tab); poi screenshot necessari → Claude Design fa la grafica (zone d'ombra, zone importanti in risalto, solo le parti volute in chiaro); poi impresa. Nota: il vecchio tour fu tolto in S-0 (tag `tour-v1`): questo è un tour nuovo, decisione di Matteo. · 📐 **Progetto pronto 2026-12-01 (notte)**: `.cantiere/progetto-s91-tour.md`
    - [x] (2026-12-01 17:10 Matteo: approvato B; D7 swipe Conti/Movimenti **da uniformare** → S-91u; D10 dopo la grafica) **S-91z · Matteo approva il progetto** → decisioni in `.cantiere/da-approvare-2026-12-01.md` · ricerca + listone funzioni + 3 opzioni (consigliata B: 4 schermate + giro demo a capitoli avviato dall'utente + 12 suggerimenti man mano + Guida in Impostazioni). 18 sotto-task S-91z (approvazione Matteo `[?]`, D1–D10) … S-91t; dopo S-89 e S-92. Stima ~68 h + 3 h Claude Design + 3 h Matteo.

### S-92 · Prova 7 giorni + 4,99 € (codice già in main, spento in Release)

  - [ ] **S-92 · 7 giorni di prova gratis, poi 4,99 € una tantum (iOS + Android)** → architetto (Opus) per il piano: StoreKit 2 (acquisto non consumabile; prova gratuita da definire secondo le regole Apple, es. acquisto «prova» a 0 €), Google Play Billing, cosa resta usabile dopo i 7 giorni senza acquisto, ripristino acquisti, sync tra dispositivi, coerenza con il modello banca (`.cantiere/banca-modello-economico.md`). Serve account Apple Developer pagato per le prove reali. · 📐 **Progetto pronto 2026-12-01 (notte)**: `.cantiere/progetto-s92-prova-acquisto.md`
    - [x] (2026-12-01 17:10 Matteo: approvato; D8 **a** contatti DSA con i suoi dati personali, resto come consigliato) **S-92z · Matteo approva il progetto** → decisioni in `.cantiere/da-approvare-2026-12-01.md` · 20 sotto-task: Matteo `[?]` S-92z (D1–D9), S-92c colori, S-92q1/q2/q4/q5 (App Store Connect, Play Console, fiscale); Antigravity S-92a, b, d, e, f, g, h, i, m; redattore S-92j, S-92k; architetto S-92v; S-92t prove; S-92x collaudo. S-92a/h/m/k possono partire durante S-89; il resto dopo l'unione di S-89. Stima ~58 h + 4 h Matteo.

## Testo originale tolto da PER-MATTEO

### LANCIO · prima di tutto (2026-12-03)
1. 📍 iPhone. ▶️ Usa e prova Bucktrail «2.0 COCI» (installata il 03/12; in Impostazioni → Versione deve leggersi «2.0 COCI»). NON premere Run in Xcode: metterebbe sopra la versione di sviluppo, col pagamento. La firma gratuita scade al più tardi il 10/12: entro il 9/12 collega il telefono e chiedi in chat «reinstalla COCI» (senza cancellare l'app, così i dati restano). ↩️ cosa non va.
2. 📍 In chat. ▶️ Decidi quanti crediti dare a Codex per finire lo stress test (S-98: iOS + resto di Android). ↩️ «lancia S-98» oppure «più avanti».
3. 📍 play.google.com/console. ▶️ Apri l'account sviluppatore Google (25 $ una tantum): con account personale servono 12 tester per 14 giorni prima di pubblicare, quindi prima si apre meglio è. ↩️ «Play Console aperto» (le istruzioni passo passo le prepara il capocantiere).
4. 📍 developer.apple.com, dal 6/12. ▶️ Iscrizione Apple Developer (99 €/anno). Prima chiedi al capocantiere Individual o Organization (app finanziarie: linea guida 5.1.1(ix)). ↩️ tipo di account scelto.
5. 📍 Commercialista. ▶️ Chiedi se puoi vendere l'app (4,99 €) da privato o serve la P.IVA. ↩️ la risposta in 2 righe.

### BANCA · modello economico — cosa resta a te (tutto spiegato in `.cantiere/banca-modello-economico.md`, copia su Drive `02_RISORSE/lavorate/banca-modello-economico-2026-11-25.md`)
1. ✅ Fatto 2026-11-25: nessun account Apple Developer ancora (si sceglie «Individual» all'iscrizione, dopo il gate del 6/12; la banca resta in coda e si chiede ad Apple prima di costruirla). Dettagli nel §10 del documento.
2. 📍 La tua casella email. ▶️ Invia a info@enablebanking.com la mail del §9 del documento (oggetto e corpo già pronti; cambia la stima del volume se vuoi). ↩️ Incollami la risposta: con costo per conto e fattura minima rifaccio le tabelle e fissiamo i prezzi.
3. 📍 Un avvocato o commercialista. ▶️ Le 4 domande del §8 (Banca d'Italia, GDPR, P.IVA per vendere via store, P.IVA per essere cliente di Enable Banking). ↩️ La risposta in poche righe.

### BANCA · S-60t — tre verifiche prima del collegamento bancario (si può fare quando vuoi, non blocca il lavoro dell'IA)
1. 📍 Browser → developer.apple.com/account → «Membership details». ▶️ Guarda il tipo di account. ↩️ «Individual» o «Organization» (le app finanziarie di account individuali rischiano il rifiuto: linea guida 5.1.1(ix)).
2. 📍 Email a info@enablebanking.com. ▶️ Incolla il messaggio in inglese del §11.4 S-60t di `.cantiere/progetto-banca.md` (te lo copio io se vuoi). ↩️ Incollami la risposta.
3. 📍 Un avvocato o consulente fintech/privacy. ▶️ La domanda della riga L2 del §9 dello stesso file (registrazione presso Banca d'Italia) e il registro dei trattamenti. ↩️ La risposta in 3 righe.
