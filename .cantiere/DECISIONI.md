# REGISTRO DELLE DECISIONI

Le decisioni che non si devono ridiscutere ogni volta. Solo aggiunte.

## D-001 · 2026-11-13 · Adozione del modello Cantiere
- **Decisione:** il progetto segue il regolamento in AGENTS.md.
- **Perché:** stessa squadra e stesso metodo in ogni progetto, ripresa del lavoro a basso costo di token.
- **Chi ha deciso:** Matteo

## D-002 · 2026-11-13 · Rimosso il guardiano dei siti web
- **Decisione:** cancellato `.github/workflows/guardiano.yml` (Lighthouse/Playwright).
- **Perché:** è pensato per i siti web, inutile su un'app iOS, e girerebbe a ogni push su `main` e ogni notte consumando minuti GitHub. Un eventuale workflow `xcodebuild test` su runner macOS si valuta più avanti, solo con l'ok di Matteo.
- **Chi ha deciso:** brief del cantiere (Matteo)

## D-003 · 2026-11-13 · `@MainActor` su CurrencyFormattingTests
- **Decisione:** aggiunto `@MainActor` alla struct `CurrencyFormattingTests` (nessuna asserzione cambiata).
- **Perché:** il target app ha `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, quindi `Decimal.parseAmount` è isolato su MainActor e il test target (non isolato) non compilava: i test unitari erano rotti già prima del cantiere. Eccezione puntuale alla regola «test esistenti intoccabili», autorizzata da Matteo.
- **Chi ha deciso:** Matteo

## D-004 · 2026-11-13 · Simulatore di riferimento
- **Decisione:** i test si lanciano su **iPhone 18 Pro, iOS 27.2** (`id=37445D1E-DEF7-4A32-9A39-EA9EACCA3E48`, su questo Mac).
- **Perché:** il runtime iOS 26.5 è stato rimosso; su iOS 27.1 c'era solo «iPhone Duo» e i 12 test UI fallivano (anche sul codice originale `tour-v1`: problema d'ambiente, non del cantiere). Su 27.2 tutto verde.
- **Chi ha deciso:** Matteo / Claude Code

## D-005 · 2026-11-13 · Token «Sentiero» e dark mode (S-1)
- **Decisione:** i token stanno nell'enum `DS` di `Views/Theme.swift`, adattivi con `Color(lightHex:darkHex:)`; **non** si usa `Color(hex:)` di `BucktrailTheme.swift` (colori fissi, cancellerebbe il dark mode). Un solo token per ruolo: i nomi storici restano e cambiano valore: `ink` (testo), `paper` (= `bg`), `fog` (= `border`), `smoke` (= `inkSecondary`), `positive` = alias di `accent`, `negative` = alias di `danger`. Nuovi: `surface`, `divider`, `accent`, `onAccent`, `accentSoft`, `planned`, `plannedText`, `plannedSoft`, `danger`, `dangerSoft`, `transfer`, `hero`, `heroText`, `heroSecondary`, `heroDivider`, `heroAccent`, `heroPlanned`.
- **Valori light:** tabella §2 dell'handoff. **Valori dark:** `bg #0E1210`, `surface #171C19`, testo `#F1F3EF`, `hero #1F2622` come proposto; in più `accent`/`heroAccent` `#5FD19B`, `planned`/`plannedText` `#F2A65A`, `danger #F26B5E`, `transfer #6FA8E0`, `inkSecondary #9AA39D`. **Scarto dall'handoff:** l'handoff teneva accent/planned «invariati» in dark, ma `#1F7A4D` su `#0E1210` ha contrasto ≈3.6:1 (sotto AA per il testo): le varianti schiarite superano 4.5:1 su bg e surface (calcolato). Per lo stesso motivo `onAccent` è quasi-nero in dark (testo su FAB verde chiaro).
- **Effetto visivo:** i nomi storici cambiano valore, quindi l'app prende subito una leggera tinta verde-grigia (paper, fog, smoke, ink); layout e componenti invariati finché non migrano gli step 3–9.
- **Font:** Space Grotesk (Medium, SemiBold, Bold) e Inter 18pt (Regular, Medium, SemiBold), statici, in `MoneyTracker/Resources/Fonts/` + `UIAppFonts` in `Info.plist` + licenze OFL accanto. `DS.Typo` usa `Font.custom(…, relativeTo:)` (Dynamic Type) con ripiego automatico su SF Pro; importi con `.monospacedDigit()`. Originali in `02_RISORSE/originali/font/`.
- **Chi ha deciso:** Claude Code (brief + handoff)

## D-006 · 2026-11-13 · Tinte categoria
- **Regola:** `CategoryTint.tint(for: nome)` (`Views/CategoryTint.swift`): mappa fissa per le 14 categorie predefinite (verde: Salute, Lavoro, Risparmio, Altro; ambra: Cibo, Shopping, Regali; blu: Trasporti, Casa, Viaggi, Giroconto; viola: Svago, Abbonamenti, Istruzione); per le personalizzate hash **FNV-1a 32 bit** del nome in UTF-8 modulo 4 (non `hashValue`, instabile tra avvii). Nessuna modifica al modello SwiftData; varianti dark per ogni tinta. Test in `CategoryTintTests`.
- **Chi ha deciso:** Claude Code (brief)

## D-007 · 2026-11-13 · Serie del saldo per la TrailView
- **Regola:** `Domain/BalanceTrail.swift`, funzione pura `BalanceTrail.make(currentBalance:entries:now:)`, nessuna modifica alle funzioni esistenti. Parte dal saldo attuale e va all'indietro togliendo i movimenti fatti (serie reale, giorno 1 → oggi); la proiezione aggiunge i non fatti in avanti (oggi → fine mese). Pianificati scaduti ancorati a oggi, oltre fine mese all'ultimo giorno, così l'ultimo punto proiettato = «Saldo atteso» (`futureBalance`) sempre, anche con date anomale. Fatti con data futura → oggi, precedenti al mese → giorno 1. Senza pianificati nessuna proiezione.
- **Perché:** coerenza obbligatoria con i saldi di `AccountBalanceCache` senza ricalcolarli a modo nostro. `Decimal` esatto; test in `BalanceTrailTests` (6 casi).
- **Nella vista:** la serie sta in `@State`, ricalcolata con `onChange` su firma (n. movimenti, saldo attuale, saldo atteso, giorno), mai nel `body`. Limite noto: cambiare solo la data di un pianificato senza toccare saldi o conteggio aggiorna la curva alla chiusura della modifica o al rientro nella schermata.
- **Chi ha deciso:** Claude Code (brief)

## D-008 · 2026-11-13 · Nuovo motore delle ricorrenze (serie virtuali) — ok scritto di Matteo
- **Autorizzazione:** Matteo ha autorizzato per iscritto di agire su logica e dati (deroga a «solo visivo» e alle zone intoccabili Domain/, Models/Persistence, Sync/ limitatamente a questo lavoro).
- **Regole decise:** (1) la serie è un solo oggetto (inizio, frequenza mensile/settimanale/annuale, fine opzionale); (2) le occorrenze future sono **virtuali** (solo visualizzazione, mai in saldi, spese, entrate, statistiche); (3) il **primo del mese** tutte le occorrenze di quel mese diventano transazioni vere **pianificate**; (4) saltare **solo questo mese**; (5) disattivare **per sempre** = la serie finisce da quella data, il passato resta; (6) modifica/eliminazione con scelta **solo questa / questa e le successive / tutte**; valido per tutte le frequenze.
- **Dati esistenti:** NESSUNA migrazione automatica delle ricorrenti attuali: le sistema Matteo a mano (lo storico è inattendibile perché il vecchio motore non funzionava). Il nuovo schema non deve alterare né cancellare le transazioni esistenti.
- **Vincoli:** nuova versione schema SwiftData con migrazione leggera che non tocca i dati; Decimal; test nuovi; allineamento Sync/Supabase; Commissione Suprema prima del merge.
- **Alternative scartate:** generazione nel giorno esatto (comportamento attuale); conversione automatica dello storico.
- **Chi ha deciso:** Matteo

## D-009 · 2026-11-14 · Dettagli S-13 (risposte di Matteo, integrano D-008)
- **Via il vecchio motore:** `RecurringTransactionEngine.swift` e `RecurringTransactionEngineTests.swift` si cancellano (conferma di Matteo: deroga alla zona «test esistenti intoccabili», limitata a questo file). Gli altri test restano intoccabili.
- **«Elimina tutte»:** toglie le occorrenze pianificate non ancora fatte; quelle già fatte (isDone) restano sempre.
- **«Disattiva da qui in poi»:** la serie termina da quella occorrenza compresa; se l'occorrenza di oggi è ancora pianificata sparisce, se già fatta resta. Nel menu anche una voce «Termina dopo questa» per l'altro caso.
- **Regola generale:** le copie già fatte non si toccano mai.
- **Fuori da S-13 (Matteo non li vuole):** lista «vecchie ricorrenti da sistemare», ricorrenze sui trasferimenti, card «Prossime scadenze» in Home. Le vecchie ricorrenti le rifà Matteo a mano.
- **Piano tecnico:** architetto (RecurringRule, SchemaV3, UUIDv5 deterministico, materializzazione il primo del mese dal contesto principale, tabella `mt_recurring_rules` su Supabase). Causa individuata: le copie del vecchio motore, salvate su un contesto in background, non risultano «sporche» per il sync e il pull le cancella (`SyncService.swift` ~651).
- **Chi ha deciso:** Matteo

### Nota di esecuzione D-009 · 2026-11-14 02:20 · Codex
- S-13c: eliminati `Domain/RecurringTransactionEngine.swift` e i suoi tre test in `RecurringTransactionEngineTests.swift`, come autorizzato. Nessun dato legacy convertito/cancellato e nessun altro test esistente modificato.
- Dettaglio operativo del limite del piano: massimo **36 mesi più recenti**, incluso quello corrente; il watermark avanza al mese corrente. `nil` è una regola nuova e parte solo dal mese corrente (o dal mese di inizio futuro), evitando storico inventato. Test dedicati verdi.
- Stop esplicito di Matteo durante la suite UI: salvare tutto e riprendere da Claude Code, poi Codex, senza rifare l'implementazione. Nessun merge/push e nessuna dichiarazione di collaudo completo.

## D-010 · 2026-11-15 · Campi ricorrenti uniformi per scope (S-25, sostituisce S-23 e parte di D-009)
- **Chi decide:** Matteo: autorizzazione esplicita a modificare Domain per S-24/S-25; autorizzati anche i test S-15 per ottenere suite UI verde senza cambiare comportamento dell'app.
- **Editor normale:** modifica tutti i campi della serie, passato/futuro e copie effettuate comprese, tramite lo stesso RecurringSeriesEditor con scope Tutte. Frequenza/fine restano fuori dall'editor normale.
- **Scope:** Solo questa memorizza tutti i campi editabili nel codec dell'eccezione, incluso il conto esplicitamente vuoto; successive aggiorna dalla data originale selezionata e ricollega le copie alla nuova serie; Tutte aggiorna tutte le copie esistenti e la regola dei virtuali futuri.
- **Già effettuato:** Matteo ha precisato che resta uno stato della singola copia. Non viene propagato dal motore; l'editor normale può ancora modificarlo sulla sola copia scelta.
- **Override precedenti:** Tutte sostituisce gli override di valori e date con i valori salvati per la serie. I salti espliciti restano saltati se la cadenza non cambia; con nuova cadenza si applica il reset già previsto dal motore. Nessuna copia viene creata per inventare lo storico mancante.
- **Cambio date/frequenza:** le copie esistenti in scope seguono la stessa posizione nella nuova cadenza (giorno limitato all'ultimo del mese nei mesi corti), con ID deterministici riallineati per evitare duplicati. La materializzazione resta pianificata per le nuove copie.
- **Eliminazione:** invariata la protezione delle copie effettuate e dei dati legacy. Da qui in poi confronta il giorno originale dell'occorrenza, non il timestamp (che escludeva erroneamente il mattino) né la data eventualmente spostata.
- **Alternative scartate:** duplicare il motore nelle viste; lasciare eccezioni di valori che contraddicono Tutte; propagare lo stato effettuato e alterare i saldi delle altre copie senza volontà di Matteo.

## 2026-11-16 · Riferimenti S-6/S-7/S-8 (Matteo)
Autorizzata lettura diretta del sorgente HTML inline dei mockup, comprese le strutture ripetute sc-for/hint-placeholder-count, senza rendering/support.js. DESIGN_HANDOFF §4 prevale in caso di conflitto. PNG originali assenti: confrontare screenshot simulatore light/dark/XL/de con misure, token e struttura del sorgente; dichiarare differenze residue, senza dichiarare conformità. Confronto visivo definitivo al collaudatore. Nessun push/merge.

## D-011 · 2026-11-16 · Categoria dall'ultima volta (S-30)
- **Chi decide:** Matteo. **Cosa:** per nomi senza categoria dalle parole chiave, si propone la categoria dell'ultimo movimento con lo stesso nome; preselezionata come oggi; etichetta «Ultima usata»; vince sempre l'ultima scelta.
- **Quando:** solo dopo la chiusura del restyling (S-14, S-10, checkpoint, merge): Matteo avvia il lavoro.
- **Perché:** impara dalle abitudini, copre i nomi che l'elenco fisso non conosce, nessuna migrazione o sync (si usa la cronologia).
- **Alternative scartate:** tabella nome→categoria da sincronizzare (più parti in movimento); categoria più frequente (meno semplice, non coincide con la richiesta); somiglianza approssimata dei nomi (suggerimenti sbagliati).

## D-012 · 2026-11-16 · Rimozione confronto mese su mese (S-31)
- **Chi decide:** Matteo. **Cosa:** rimozione completa della card S-14 da Statistiche, del calcolo dedicato, dei relativi test e delle sole 12 chiavi esclusive nelle sette lingue.
- **Perché:** non gradito a Matteo. Il resto dell'app è confermato e resta invariato.
- **Alternative scartate:** nasconderla senza cancellare il codice.
- **Vincoli:** ramo rimuovi-confronto-mese; nessun push o merge. Medie, grafici, 6M/12M, confronto annuale, PDF/Export e plurale giorni S-7p invariati.

## D-013 · 2026-11-17 · Changelog con versioni vere, S-13 rilascio a sé
- **Chi decide:** Matteo. **Cosa:** il changelog del libro passa da «v3.x» a versioni numerate (3.1, 3.2…), una per blocco di lavoro coerente; il motore ricorrenze a serie virtuali (S-13, cambio di schema/sync/modello) è un rilascio a sé.
- **Perché:** il libro diventa un vero libro di bordo dei rilasci; S-13 tocca la zona protetta e merita una voce di versione chiara.
- **Alternative scartate:** lasciare «v3.x» ovunque.

## D-014 · 2026-11-17 · Funzioni nuove: prima mockup approvato, poi codice
- **Chi decide:** Matteo (ok «ci può stare»). **Cosa:** per ogni funzione nuova (non restyling) si presenta prima un mockup/descrizione a Matteo; il codice parte solo dopo l'approvazione.
- **Perché:** S-14 (confronto mese su mese) è stato costruito con 7 lingue e test e rimosso il giorno dopo da S-31: lavoro buttato.
- **Alternative scartate:** codice subito e verifica a posteriori.

## 2026-11-17 · Social prima di Apple Developer Program
- **Cosa:** si parte coi social senza pagare l'Apple Developer Program; il pagamento dipende da un segnale di interesse nelle prime settimane.
- **Perché:** Matteo non vuole spendere prima di sapere se c'è interesse.
- **Conseguenze:** niente pre-order né campaign link Apple: i link in bio vanno a una landing con email (fallback del manuale §10.1), misurata con UTM. Il lancio del 12/01/2027 regge solo se si paga entro circa metà dicembre (build, App Review, pre-order: manuale §15, giorni 9-15); oltre, il lancio slitta. Soglia del «segnale» da definire (SC-1b).
- **Alternative scartate:** pagare subito (rischio di spesa a vuoto).

## 2026-11-17 · Regola permanente del progetto SOCIAL
- **Cosa:** per tutto il lavoro social (testi, format, montaggio, calendario, pubblicazione, metriche, rischi legali) si seguono sempre le direttive di `SOCIAL/Bucktrail_Manuale_Strategico_v2.pdf`: claim ammessi/vietati (§1), format F1–F13 (§6), produzione (§7), pubblicazione (§8), metriche (§9), legale (§12). Conflitti: vince il manuale; le deviazioni si scrivono qui con il motivo.
- **Perché:** sono le fonti che Matteo considera importanti; il manuale distingue fatti verificati da opinioni.
- **Deviazioni decise finora:** niente pagamento Apple prima del gate (vedi sotto); inizio anticipato al 18/11; link in bio = landing con email.

## 2026-11-17 · Soglie del segnale di interesse (✅ CONFERMATE da Matteo il 2026-11-17, cifre comprese: 40 iscritti, 200 visite, 5%, 5 commenti — non si spostano più) — SC-1b
Il manuale non dà benchmark (§9.5, §15.4): le soglie sono relative ai dati di Matteo e di processo. Quindi sono mie **inferenze** costruite su §9.5, §9.3, §15.4. Gate: **dom 06/12/2026** (≈17 giorni di pubblicazione, ≥10 video per piattaforma).
**Segnali che contano** (dal più forte): 1) iscrizioni alla landing con email; 2) commenti/DM «quando esce? dov'è il link?»; 3) invii (DM) e salvataggi su Reels/caroselli; 4) tempo medio e completamento sopra la mediana dei propri ultimi 10 video; 5) click bio → landing. Le view da sole non contano (§9 intro). Un video virale isolato non basta: il caso dumbphone mostra risultati asimmetrici (13% dei video oltre 50× la media).
**Verde (si paga):** almeno 3 su 4: (a) ≥1 format sopra la mediana in 2 varianti su 3 (§15.4 punto 2); (b) landing: iscritti [DA COMPLETARE: proposta 40 organici] e conversione visita→email almeno ~5% con ≥200 visite [proposta, INFERENZA]; (c) ≥5 commenti o DM che chiedono link/uscita; (d) trend crescente di invii/salvataggi settimana su settimana. Nota: un solo iscritto o poche view = non è un segnale.
**Giallo (una settimana in più):** 1–2 criteri su 4, o tutti ma con dati troppo pochi (<10 video).
**Rosso (stop o cambio angolo):** 0 criteri dopo 10+ video, con format già variati (3 angoli per argomento, §9.6).
Le cifre 40, 200, 5%, 5 commenti sono mie stime di ordine di grandezza (non fonti): Matteo le conferma o le cambia prima del 22/11, poi non si spostano.

## 2026-11-17 · Nome utente dei profili social: @bucktrailapp
- **Cosa:** `@bucktrailapp` su Instagram, TikTok e YouTube; email dedicata `bucktrailapp@gmail.com` (da creare). Nome visualizzato: «Bucktrail · budget senza abbonamento».
- **Perché:** `@bucktrail` era occupato su Instagram e TikTok (libero solo su YouTube); `@bucktrailapp` è libero su tutte e tre. Deviazione dal manuale §8.4, che consigliava `@bucktrail`: lo stesso nome ovunque resta l'obiettivo.
- **Da fare:** `testi-v1.md` e la landing citano `@bucktrail`: sostituire con `@bucktrailapp`. Capire chi occupa `@bucktrail` (rischio di confusione di marchio).

## 2026-11-17 · TikTok: account personale, senza musica
- **Cosa:** `@bucktrailapp` resta account personale; la voce «Passa all'account Business» non compare per Matteo e «verified business» richiede un'impresa registrata che non c'è. Nei primi video nessuna musica (solo voce ed effetti).
- **Perché:** manuale §4.6/§7.7 (master senza musica, Commercial Sounds solo per Business). Non verificato come TikTok gestisca oggi i profili commerciali.
- **Da rivedere:** quando c'è l'app sullo Store/un'impresa o se la voce Business riappare. Punto fiscale (partita IVA/regime) da chiarire prima di pagare Apple.

- **Promemoria 2026-11-24:** nome visualizzato TikTok da cambiare in «Bucktrail · budget» (cambio consentito dopo 7 giorni). Vedi PER-MATTEO.md.

## 2026-11-17 · Nessun premium in abbonamento
- **Cosa:** Matteo esclude il premium opzionale a €1,99/mese citato nel manuale §1.1. L'app resta a pagamento una tantum (€4,99, prezzo di lancio previsto), senza abbonamento.
- **Perché:** coerenza del messaggio «paghi una volta, le altre ogni mese» (F2, F12) e fiducia.
- **Effetto sui testi:** «senza abbonamento» e «4,99 € una volta» sono ora promesse pienamente coerenti; restano vietate le promesse su sincronizzazione/cloud («mai cloud»), che sono un'altra cosa (§1.3). Il manuale §1.1 su questo punto è superato.

## 2026-11-17 · Social senza elementi personali; video in IA in valutazione
- **Cosa:** niente volto, voce, nome, «studente», «di Parma», storie personali in testi e video. Il brand parla come «Bucktrail». Deroga alla scelta del manuale §4.4/F8 (build in public personale). F8 diventa un video di brand a solo testo; F9 solo come esempio dichiarato (manuale §12.4). Task SC-3b al redattore.
- **Video interamente con IA:** richiesta di Matteo, parere del capocantiere in chat. Il manuale (§4.7) consiglia l'IA solo per test sugli hook, sempre etichettata; schermo reale dell'app e curva restano reali. Decisione in attesa.

## 2026-11-18 · Landing online: dominio, hosting, lista d'attesa (SC-4)
- **Cosa:** dominio `bucktrailapp.com` comprato su Aruba (1,83 € il primo anno, rinnovo da verificare, scade circa 18/11/2027) con DNS su Cloudflare; landing su Cloudflare Pages (progetto `bucktrailapp`, caricamento manuale della cartella `SOCIAL/landing`); form della lista d'attesa → `_worker.js` → Brevo (lista «Bucktrail lancio», ID 3) con double opt-in (modello ID 1, tag `optin`); notifica a `bucktrailapp@gmail.com` a ogni iscrizione; mittente `ciao@bucktrailapp.com` (inoltro Cloudflare Email Routing → Gmail).
- **Perché:** tutto gratuito tranne il dominio, fornitori UE/USA con garanzie GDPR, nessun cookie, nessun codice lato app.
- **Privacy:** titolare Matteo Cocivera come persona fisica (obbligo di legge: il nome compare solo nell'informativa, non nei contenuti social, quindi nessuna deroga alla regola «social senza elementi personali»). Conservazione proposta: fino al lancio + 30 giorni. **[APPROVATA da Matteo il 2026-11-18]**
- **Alternative scartate:** hosting Aruba (inutile per un sito statico), Google Forms/servizi USA per le email (privacy più delicata), form senza conferma (meno prova di consenso).
- **Da ricordare:** la chiave API Brevo scade il 18/11/2027 e dopo 90 giorni senza uso; il mittente `bucktrailapp@gmail.com` in Brevo non è autenticabile e non va usato per inviare.

## 2026-11-19 · Formato dei contenuti social: «faceless», mani + telefono, caroselli puliti (Matteo)
- **Cosa:** si copia il formato di @easlonotes (TikTok). Mai voce né volto: al massimo le mani di Matteo che tengono l'iPhone con l'app; titolo grande in sovrimpressione (hook: POV, «How to…», «Beginners vs Pros», serie pt.1/pt.2); caroselli «foto» su sfondo bianco con mockup iPhone + frase corta, prima slide titolo, ultima «Follow for more!» col logo; audio = musica/suoni di tendenza di TikTok. Stile pulito e semplice come l'app. Dettagli: memoria `project-social-formato-faceless`.
- **Perché:** Matteo non vuole usare voce/volto; il formato è dimostrato (28K–82K view con 12K follower) e si produce con screen e foto delle mani.
- **Effetto sul manuale:** cambia il FORMATO (F8 «Giorno 1» a voce e ogni parlato decadono, cfr. deroga 2026-11-17); restano validi strategia, claim vietati §1.3, gate 06/12, soglie, diario metriche.
- **Da verificare:** la decisione 2026-11-17 «niente musica» valeva per l'account Business; con l'account personale la libreria musicale TikTok è disponibile (da controllare in app). Prima di passare a Business il 24/11 considerare che lì le musiche di tendenza sono limitate.
- **Procedura:** per ogni contenuto il capocantiere dice a Matteo cosa serve (video schermo, screenshot, foto/video delle mani); poi testi (redattore) e montaggio (script `SOCIAL/montaggio`, caroselli in `SOCIAL/caroselli`).

- **Regola 2026-11-19 (Matteo):** negli screenshot e nelle registrazioni dell'app per i social si toglie SEMPRE la scritta «modalità demo» prima di usarli (montaggio: ritaglio/copertura, controllo finale; se non pulito, si rifà lo screen).

## 2026-11-19 · Messaggio di brand dei social (Matteo)
- **Cosa:** i cinque temi (design pulito e professionale; tanta complessità ben divisa; c'è tutto in un'app sola; senza abbonamento; basta Excel e basta pagare altri servizi/IA) vanno in tutti i contenuti. Testo completo in `.cantiere/REGOLE-PROGETTO.md`, sezione «Messaggio di brand dei social».
- **Da verificare prima di dirlo:** la parte «soldi dati alle IA» (cosa si intende e se è vera: l'app sincronizza con Supabase). Finché non è chiaro non è una promessa pubblica.
- **Frase del titolo (prima slide):** in scelta. Opzione consigliata «Basta Excel. Basta abbonamenti. Un'app sola.» sotto «Conti, movimenti, budget, obiettivi e statistiche.»

## 2026-11-20 · Direttive e calendario social
- Matteo richiede controllo visivo di tutti i post precedenti a ogni nuovo post, tre rubriche alternate, approvazione singola e una cartella permanente per le schermate.
- Il riferimento operativo corrente è `SOCIAL/direttive-social.md`; sostituisce la gerarchia social del 17/11. Il PDF strategico resta la fonte per format, spunti, metriche e cautele. Il calendario conserva lo storico e tiene separate le 36 proposte.
- La simulazione parte il 23/11 solo per rendere concreto l’ordine. Date, orari, proposte di doppio slot e contenuti aspettano Matteo. Le catture restano locali fuori da Git.

## 2026-11-20 · Una spesa fissa singola entra nella previsione Home nel suo mese (S-41)
- Richiesta di Matteo: una spesa fissa già nota (es. tasse universitarie), pianificata con data e importo, partecipa alla previsione mensile solo nel mese della data, senza generare una serie.
- Il filtro è applicato insieme alla curva, al saldo atteso e alle carte conti in Home. Una spesa effettuata partecipa al saldo reale secondo la regola esistente. La tab Conti continua a mostrare «A conti fatti», previsione complessiva.

## 2026-11-20 · Lancio mobile e collegamento bancario sulla landing
- iPhone e Android fanno parte del lancio previsto. Lo stesso profilo è previsto per ritrovare i dati sulle due piattaforme.
- Il collegamento bancario arriva dopo il lancio. È facoltativo conto per conto, importa i movimenti dalle banche supportate e chiede conferma quando rileva un possibile doppione manuale. La versione web è fuori dalla comunicazione corrente.
- SC-4c è circoscritto alla landing e alla conferma della lista d’attesa, in italiano e inglese.

## 2026-11-23 · Android parità: fondamenta (B0) e dati (B1)
- **Anomalie iOS §4.99:** su Android non si replicano; vale il comportamento coerente. Già applicati: raggruppamento Movimenti per data (non per stringa «d MMM», #5), filtro tipo Movimenti coerente (#1). Le altre si applicano nei blocchi che toccano quelle schermate.
- **Font form:** Inter variabile (OFL, `inter_variable.ttf`) al posto di SF Pro per sheet e form.
- **Importi:** `BigDecimal` nel dominio, centesimi `Long` nelle colonne Room, arrotondamento HALF_UP a 2 decimali come iOS.
- **Migrazione Room 2→3:** ricrea le tabelle (FK RESTRICT→CASCADE); le voci con giorno futuro e `planned=false` diventano `isDone=false`; categoria «Altro»/`tray.fill`. Provata su emulatore con un database v2 reale.
- **Movimento con data futura:** il form propone «Pianificato» attivo (`isDone=false`) ma l'utente può cambiarlo; pianificato ⇔ `!isDone`.
- **Stringhe:** `scripts/ios-strings-to-android.py` genera `values*/strings.xml` dai cataloghi iOS; le stringhe solo-Android stanno in `scripts/android-extra-strings.json`.
- **Supabase:** nessuna sync sul progetto reale di Matteo prima del blocco B9 e del suo ok.

## 2026-11-23 · Android parità: Home, Ricorrenze, Pianifica (B4–B6)
- **Ricorrenze:** editor e materializzazione sono funzioni pure (`RecurringOps`) che restituiscono le modifiche; Room le applica in un'unica transazione (se fallisce non cambia nulla, come il rollback iOS). Eliminare una copia di serie da Movimenti apre l'editor (come iOS); l'eliminazione dall'editor offre «Annulla».
- **Obiettivo creato già completo:** `isCompleted = current ≥ target` anche alla creazione (iOS lo calcola solo alla modifica, anomalia #3 §4.99 non replicata).
- **Menu a tendina e tab bar:** menu Material con colori/raggio Sentiero; etichette tab con riduzione fino al 50% a font grandi (iOS `minimumScaleFactor`).
- **Notifiche budget/soglia dopo il salvataggio:** non ancora (blocco B8).

## 2026-11-23 · Android parità: Statistiche, Export, Notifiche, blocco, audit, demo (B7–B8)
- **Nome mostrato su Android:** «Bucktrail» ovunque (PDF, blocco app, avvisi, canale notifiche), non «MoneyTracker» come iOS (anomalia #17 §4.99). Resta da decidere con Matteo per iOS.
- **PDF con la valuta scelta** nelle Impostazioni, non quella di sistema (anomalia #4 non replicata); categorie del PDF localizzate. Impaginazione pura (`PdfReport`) con le misure di `PDFReportGenerator`; stampa su `PdfDocument`.
- **Condivisione:** i file CSV/JSON/PDF passano da `FileProvider` nella cache privata (Android non può condividere dati solo in memoria come `ShareLink`); la cartella si svuota alla chiusura delle Impostazioni.
- **Avvisi programmati con `AlarmManager.setAndAllowWhileIdle`** (inesatto, nessun permesso di sveglie esatte): per promemoria al 1° del mese e −7 giorni va bene; ripianificati all'avvio, dopo il riavvio e dopo l'aggiornamento dell'app. In demo non si programma nulla. Budget (2 s) e soglia saldo (1 s) partono in-process come iOS.
- **Permesso notifiche:** richiesto al primo avvio (preferenza assente) e attivando «Avvisi automatici». Se negato il toggle resta spento (iOS lo lascia acceso: anomalia non replicata) e compare una riga di spiegazione.
- **Cronologia modifiche:** invece di agganciare ogni salvataggio, `AuditTracker` confronta le istantanee reattive dei dati reali (equivale alla notifica di salvataggio iOS): copre anche materializzazione ricorrenze e import futuri. File `audit-log.jsonl` append-only; mai attivo in demo; cambio database = nuova base di confronto.
- **Modalità demo:** secondo database Room (`bucktrail-demo.db`), nessun riavvio: `Repository.switchTo` cambia il database attivo e tutta la UI segue. Semina `DemoData` (v6) solo se vuoto o con versione inferiore. L'obiettivo «Corso di fotografia» è completato (come la decisione B6).
- **Blocco app:** `BiometricPrompt` con biometria debole o PIN/schema/password del dispositivo; il velo è anche una finestra sopra i fogli aperti (iOS lo copre per costruzione, qui i `Dialog` sono finestre separate). `MainActivity` ora estende `FragmentActivity` (richiesto da BiometricPrompt, fragment 1.8.9 per evitare il crash del codice richiesta permessi).
- **Spazio in fondo alle schermate:** `Dim.listBottomPadding + Dim.tabBarReserved` (100 + 94) su tutte le schermate a scorrimento: prima l'ultima riga restava sotto la tab bar.

## 2026-11-23 · Android parità: Account, sync Supabase, scorciatoie e widget (B9–B10)
- **Account facoltativo su Android:** iOS non entra senza login; Android resta pienamente locale e offline come prima (richiesta di Matteo). «Accedi o crea un account» sta in Impostazioni → Account; le schermate Login/Registrazione sono quelle di iOS (dimensioni, testi, errori) in una pagina a tutto schermo con «Chiudi». Con account attivo compaiono banner sync e pull-to-refresh.
- **Nessuna libreria Supabase:** client HTTP minimo (`HttpURLConnection` + kotlinx-serialization) per GoTrue e PostgREST, interfaccia `SupabaseApi`; così il sync si prova con un finto server (JDK `ServerSocket`, `FakeSupabase` in memoria) e `scripts/fake-supabase.py` per l'emulatore. Sessione cifrata con chiave AES-GCM dell'Android Keystore (equivale al Keychain). URL e chiave anon si leggono al build da `MoneyTracker/Auth/SupabaseConfig.swift` (BuildConfig, mai nel repository né nei documenti); `-PsupabaseUrl/-PsupabaseKey` puntano a un server finto.
- **Sicurezza del sync (più severa di iOS):** (1) nessun push finché non c'è un primo scambio riuscito per quell'utente (`syncedUserId`); (2) mai ripiegare sul push se la lettura del cloud fallisce; (3) il pull non cancella nulla se il remoto è senza conti ma il locale no; (4) tutto il pull in un'unica transazione Room; (5) push dei movimenti: «sporchi» + quelli che il cloud non ha (una marcatura persa non fa mai cancellare un movimento al pull); (6) le marcature portano un istante: una modifica fatta durante un push resta in coda; (7) sessione ripresa: prima push poi pull; (8) letture paginate.
- **Dati creati senza account + cloud già pieno:** scelta esplicita «Usa i dati del cloud» (sostituisce il dispositivo) o «Annulla» (esce dall'account, nulla cambia). Alternativa scartata: fondere i due insiemi (iOS non ha merge, rischio duplicati).
- **Dirty tracking:** `ChangeWatcher` confronta le istantanee reattive (come l'audit); le scritture del sync stesso sono «silenziose». Scritture fuori dalle schermate (scorciatoie): push immediato (max 5 s) prima che il sistema congeli il processo.
- **Eliminazione account:** RPC `delete_own_account` (codice SQL non nel repository: da verificare con la prova reale).
- **B10 extra Android:** `QuickAddActivity` e `BalanceActivity` con la stessa logica degli App Intent (`QuickAdd`), scorciatoie dell'icona, widget Glance «Saldo» (importi oscurati se «oscura importi» o blocco app), riquadro Impostazioni rapide, link `bucktrail://add|balance|home` (precompilano, non salvano da soli). App Actions Google rinviate (servono Google Play). Il doppio tocco sul retro iOS non ha equivalente: nei testi si indica la «Tocco rapido» dei Pixel.

## 2026-11-24 · Checkpoint in autonomia: scelte del capocantiere (delega di Matteo)
- **S-40, font scalabili:** `.scaledFont(size:weight:)` (modificatore con `@ScaledMetric`) al posto dei 239 `.font(.system(size:))`. Alternativa scartata: mappare tutto su `DS.Typo.*`, perché Inter e Space Grotesk avrebbero cambiato l'aspetto di icone e numeri decorativi; il restyling dev'essere solo visivo.
- **S-38 e Domain:** toccati solo `RecurringSeriesDetector` (force-unwrap) e `RecurringMaterializer` (snapshot unico), senza cambiare il comportamento. Autorizzato da Matteo con «tutto quello che puoi fare».
- **S-41, mese di competenza:** la condizione è estratta in `DashboardView.countsInProjection` (pura, testata) e la data di riferimento si aggiorna anche a mezzanotte. Alternativa scartata: spostarla in `Domain/`, per non allargare la zona protetta.
- **Dialogo di conferma «Salta mese/Termina…»:** `confirmationDialog` ancorato; in questa versione di iOS compare come popover senza «Annulla» (si annulla toccando fuori). Accettato: stesso comportamento degli altri dialoghi dell'app.
- **S-43:** corretta l'asserzione del test perché superata dal progetto (la lista scorre sotto la barra per scelta), non indebolita: ora verifica la posizione dell'ultimo testo.
- **Guardiano notturno:** puntato sulla landing (`SOCIAL/landing`), l'unico sito del progetto: prima guardava `03_CODICE`, senza pagine, e restava rosso («pagina irraggiungibile ×11»). Le voci «lingue 64» della pagella derivano dai nomi piatti della landing (`en.html` accanto a `index.html`) contro la convenzione a cartelle dello strumento: non è un difetto della landing online.
- **S-33:** chiuso in osservazione (test verde in tutti i giri di oggi).

## 2026-11-24 · S-50 Protezione avanzata (E2E della sync): progetto esecutivo (architetto)
Progetto completo: `.cantiere/progetto-e2e-sync.md`. Autorizzazione di Matteo a toccare Sync/ e Auth/ solo per S-50 (riferita dal capocantiere).
- **Dove sta il cifrato:** tabella nuova `mt_vault` (id, user_id, kind, payload) + `mt_e2e` (chiavi avvolte, stato). Scartate: cifrato nelle colonne esistenti di `mt_*` (un client vecchio lo sovrascriverebbe o rimetterebbe i dati in chiaro) e colonna aggiuntiva (stesso problema).
- **Unica modifica SQL, additiva e idempotente:** 2 tabelle + RLS proprie + trigger `mt_e2e_guard` sulle 5 tabelle `mt_*` che rifiuta le scritture in chiaro (`bt_e2e_active`, HTTP 400) quando la protezione è attiva. Scartate: nessuna modifica SQL (impossibile fermare i client vecchi), policy RLS restrittiva (HTTP 403 = Android vecchio rinnova il token a ogni tentativo).
- **Primitive:** AES-256-GCM, PBKDF2-HMAC-SHA256 600 000, HKDF-SHA256, Base64url, Crockford Base32: tutte native (CryptoKit/CommonCrypto, javax.crypto API 26). Scartate: Argon2id/scrypt/XChaCha20 (dipendenze nuove), ChaCha20-Poly1305 (Android solo API 28+).
- **Chiavi:** DEK casuale avvolta con una frase di sicurezza separata dalla password Supabase (che il server vede) e con una chiave di recupero di 160 bit. Reset della password Supabase senza effetti. Scartata: chiave derivata dalla password di login.
- **Payload = la riga JSON di oggi** (DTO iOS / SyncMapper Android): la logica di sync non cambia, cambia solo il trasporto (`SyncRemote` iOS, decoratore `VaultSupabaseApi` Android). Scartato: formato nuovo per campo (riscrittura del merge).
- **Migrazione:** copia in chiaro sul server congelata dal trigger finché la copia cifrata non è verificata (contatori, id, campi, ricevuta SHA-256); riprendibile, idempotente, con rollback fino allo stato `active`. Scartata: migrazione «in un colpo» senza stato server.
- **Interruttore spento** (`E2EFeature.isEnabled`, `BuildConfig.E2E_ENABLED`) fino a S-50p; una volta acceso in produzione non si spegne (si usa `allowNewActivations`).
- **D-014:** rispettata spostando l'approvazione delle schermate (S-50o) prima dell'accensione: il codice resta dietro l'interruttore.
- **Chiavi di localizzazione `e2e_*` identiche** su iOS e Android (in iOS anche in `it.lproj`): eccezione voluta alla convenzione «chiave = testo italiano», per evitare collisioni.
- **Esecuzione:** 13 task Claude Code (S-50a…m, p) + 2 passi di Matteo (S-50n SQL, S-50o schermate e prova reale facoltativa), 3 collaudi di blocco e Commissione Suprema.

## 2026-11-24 · S-60 Collegamento bancario facoltativo: progetto esecutivo (architetto)
Progetto completo: `.cantiere/progetto-banca.md`. Dopo il lancio e dopo S-50. Autorizzazione di Matteo a toccare Sync/, Auth/ e punti minimi di Models/Persistence solo per S-60 (riferita dal capocantiere).
- **Fornitore: Enable Banking** (AISP registrato FIN-FSA, documentazione Italia ufficiale, modalità ristretta gratuita per i conti propri, API semplice). Piano B Salt Edge (Partner Program). Scartati: GoCardless Bank Account Data (iscrizioni chiuse, verificato 2026-11-24), Yapily/TrueLayer/Plaid (minimi mensili), Tink (prezzi non accessibili), open-banking.io (fonte autopromozionale).
- **Backend:** una sola Supabase Edge Function `bank` come proxy; segreti solo in Supabase; nessun dato bancario salvato sul server. Scartati: server proprio (da mantenere), JWT del fornitore consegnato all'app (credenziale globale), pull e salvataggio lato server.
- **Sigilli** `bs1.`/`ba1.` (AES-256-GCM, AAD = utente) al posto dell'ID di sessione e dell'uid del conto: l'app e il database non vedono mai gli identificativi del fornitore.
- **Movimento importato = `Transaction` normale con UUID v5 deterministico**: nessun campo nuovo sui modelli esistenti né colonne su `mt_transactions`; calcoli invariati; idempotenza tra dispositivi. Scartati: campi su `Transaction` (migrazione del modello centrale, client vecchi), archivio JSON separato.
- **Entità nuove senza relazioni:** BankConnection, BankAccountLink, BankDecision (sincronizzate, tabelle `mt_bank_*` o vault) + BankInboxItem (locale). SwiftData V4 e Room 4 solo additivi.
- **Riconciliazione:** doppioni sempre confermati dall'utente (stesso conto, segno, importo al centesimo, finestra −5/+3 giorni; ±7 per i pianificati; ±3 % solo con cambio valuta); pendenti mai importati; nessuna modifica o cancellazione automatica; saldo iniziale calcolato solo per conti nuovi; solo conti nella valuta dell'app.
- **Coerenza con S-50:** percorso unico per tutti; movimenti in transito solo in memoria della funzione; entità bancarie cifrate nel vault con la Protezione avanzata; trigger di guardia esteso alle nuove tabelle. Limite dichiarato: la funzione vede i movimenti in transito.
- **Scollegare** chiude il consenso e cancella i metadati; i movimenti importati restano salvo scelta esplicita.
- **Ritorno dalla banca:** browser di sistema + Universal/App Link + pagina di riserva `bucktrail://`, con state monouso e verificatore tipo PKCE. Niente WebView, niente webhook, niente aggiornamento in background.
- **Interruttori:** compilati spenti fino a S-60v; interruttore server `connect_enabled` solo per spegnere i nuovi collegamenti.
- **Costi:** v1 incluso nel prezzo con limiti (2 banche per utente, tetto globale, 6 h tra aggiornamenti automatici); se il preventivo supera ~0,10 €/conto/mese, «pass 12 mesi» non rinnovabile (progetto separato S-61). Scartato l'abbonamento automatico.
- **D-014:** approvazione visiva sostituita da test UI su tutti gli stati e screenshot (libertà data da Matteo); i testi del sito restano da approvare.
- **Rischio principale da verificare subito (S-60t):** linea guida App Store 5.1.1(ix) per account individuali in ambito finanziario; contratto/KYB Enable Banking per un privato; eventuale registrazione presso Banca d'Italia.

## 2026-11-25 · S-50h · Verifica e cancellazione nel migratore iOS

- I push preparatori A0 e D4 mantengono le righe in chiaro fuori dalla normale rimozione degli orfani. Una divergenza blocca la verifica. A7 cancella solo dopo la prova completa del vault, con marcatore verificato e conferma di stato `active` e `key_id` prima di ogni blocco.
- Se D5 fallisce due volte, il rollback verifica il vault contro il backup D2 e riporta lo stato ad `active` prima della pulizia. Se trova ID in chiaro assenti dalla copia verificata, conserva tutte le righe in chiaro e lascia il marcatore di rollback per il collaudo.
- Le transizioni su `mt_e2e` aggiornano o eliminano soltanto la riga corrispondente a utente, chiave e stato atteso. La cancellazione per blocchi e la lettura di stato sono richieste distinte nello schema §6.2. Il collaudo del blocco 2 deve esaminare un cambio di stato concorrente fra le richieste prima dell'accensione.

## 2026-11-25 · S-50i · Migrazione Android e concorrenza

- A0 e D4 caricano con SyncEngine e conservano le righe in chiaro presenti solo sul server. La pulizia A7 richiede ricevuta, marcatore con prova e stato `active` con generazione corrente prima di ogni blocco. D5 ripristina `active` solo dopo aver verificato la copia cifrata. Se la copia in chiaro contiene un ID sconosciuto o un campo divergente, conserva tutte le righe.
- Android usa `mt_e2e.updated_at` come generazione del dispositivo che guida l'operazione. PATCH e DELETE dei metadati sono condizionati nello stesso statement; la ripresa con la frase può acquisire una nuova generazione e una sessione precedente si ferma alla successiva verifica. D3 resta bloccato finché A7 ha righe in chiaro da pulire. D6 ricontrolla entrambe le copie e D7 conserva ogni residuo cifrato che diverge dal backup verificato.
- Il DELETE per blocchi su dati e il controllo dello stato sono richieste distinte con lo schema §6.2. Prima di accendere, il collaudo deve esaminare il cambio di stato tra queste due richieste e la concorrenza iOS↔Android. Lo schema attuale consente una garanzia atomica sui metadati; per i blocchi dati la garanzia atomica richiede una guardia nella stessa transazione server.

## 2026-11-25 · Banca (S-60/S-61) · modello economico e blocco del codice

- **Modello deciso da Matteo:** collegamento bancario come abbonamento a due livelli (fino a 2 banche / fino a 6 banche), mensile o annuale (annuale ≈ 10 mensilità, circa 2 mesi gratis). Chi non collega banche non paga niente oltre il prezzo dell'app. Pagamento solo con acquisto in-app Apple/Google (StoreKit / Play Billing) e controllo server-side dell'abbonamento su Supabase (progetto S-61).
- **Perché:** Enable Banking fattura Matteo ogni mese per conto collegato (costo `c` non pubblico) con un minimo mensile non noto; la vendita dell'app (netto 3,48 €) non copre un costo ricorrente. Fattore netto dopo IVA 22 % e commissione store 15 % = 0,85/1,22 ≈ 0,697; prezzo di pareggio = banche × c × 1,435.
- **Alternative scartate:** banca inclusa nel prezzo dell'app (costo ricorrente non coperto); pagamento fuori dagli store (vietato per beni digitali).
- **Congelamento:** nessun codice S-60/S-61 finché non arrivano le risposte di Enable Banking (mail inviata da `ciao@bucktrailapp.com`, risposta in `bucktrailapp@gmail.com`): costo `c`, minimo mensile, accettazione di una persona fisica senza P.IVA. Poi si rifanno le tabelle con i valori veri e si fissano i prezzi.
- **Apple:** Matteo non ha ancora un account Developer; scelta Individual, app pubblicata senza funzione bancaria, chiedere ad Apple prima di costruirla (linea guida 5.1.1(ix)). Non pagare i 99 $ prima del gate social del 6/12.
- **Dettaglio completo:** `.cantiere/banca-modello-economico.md` (tabelle per c = 0,10/0,20/0,30/0,50; domande al professionista: Banca d'Italia, GDPR/DPIA, P.IVA).

## 2026-11-26 · S-50q.3 · Eliminazione account e dati cifrati

- **Decisione:** l'app non cancella più «al meglio» `mt_vault`/`mt_e2e` prima di eliminare l'account (modifica di Codex in 1492143, `Auth/SupabaseManager.swift` e Android `SyncService.kt`). Resta così.
- **Perché:** verificato da Matteo su Supabase il 2026-11-26 11:06: `delete_own_account` esegue `delete from auth.users where id = auth.uid()`, e tutte le 7 tabelle (`mt_accounts`, `mt_transactions`, `mt_budgets`, `mt_goals`, `mt_recurring_rules`, `mt_e2e`, `mt_vault`) hanno la chiave esterna verso `auth.users` con `on delete cascade`. La cancellazione è garantita dal server, in un'unica transazione: più affidabile della pulizia dal client. Rischio R9 chiuso.
- **Alternativa scartata:** ripristinare la pulizia dal client filtrata per `key_id` (ridondante; in più richiede chiamate extra che possono fallire a metà).

## 2026-11-26 · S-50q.2 · Righe residue del vault dopo D7

- La sync legge per la chiave viva. Prima di applicare uno snapshot cifrato che può modificare i dati locali, il client verifica che la chiave sia ancora attiva: un cambio durante il pull può produrre uno snapshot parziale.
- La riattivazione raccoglie gli ID delle chiavi obsolete dopo la verifica della nuova copia e prima di A6. Ogni DELETE filtra per utente, tipo, ID e singola chiave obsoleta. Un guasto di trasporto durante la pulizia lascia le righe per una riattivazione successiva. Un cambio di generazione interrompe l'operazione.

## 2026-11-26 · S-50m · Protezione sparita dal server: il dispositivo chiede, non torna in chiaro da solo

- **Cosa:** se la riga `mt_e2e` risulta assente mentre il dispositivo ha ancora la DEK e non ha un proprio marcatore di disattivazione in corso (o ha solo un rollback interrotto), il gate restituisce il nuovo blocco `protectionRemoved`: DEK intatta, niente upload. L'utente vede «Protezione avanzata disattivata» e sceglie «Continua senza protezione» (DEK cancellata, primo accesso con pull) oppure esce dall'account. Una tabella `mt_e2e` irraggiungibile (404) con DEK presente blocca in `unsupported` invece di tornare in chiaro.
- **Perché:** Commissione Suprema, giudice sicurezza (G1#1, ALTA): chi ruba il token o l'amministratore del database poteva cancellare la riga e far ricaricare in chiaro tutti i dati, contro il modello di minaccia §1.2. Risolve anche lo stallo iOS dopo un rollback della disattivazione interrotto (G3#1, G5#1).
- **Scartate:** conferma con Face ID/codice del dispositivo (non protegge da nulla: l'attacco è remoto, chi conferma è l'utente); lasciare il comportamento e dichiarare il rischio in §1.3 (contraddice la promessa della funzione).
- **Effetto UX:** chi disattiva da un dispositivo vede, sugli altri, una richiesta di conferma una volta sola. Da mostrare a Matteo in S-50o.


## 2026-11-26 19:58 · Autorizzazione S-51 (Matteo, in chat)
Matteo autorizza modifiche a `MoneyTracker/Sync/` e `MoneyTracker/MoneyTrackerApp.swift` SOLO per S-51 (perdita dati con archivio volatile) e S-51b (prova automatica a due dispositivi). La scelta sulla protezione file del db va registrata qui da chi esegue, con alternative scartate.

Per il database SQLite reale e i file `-wal` e `-shm` si usa `.completeUntilFirstUserAuthentication`. I file restano protetti fino al primo sblocco dopo il riavvio. In seguito SwiftData può aprire l'archivio anche quando iOS avvia l'app a schermo bloccato. Scartata `.complete` perché un avvio a telefono bloccato dopo il primo sblocco può far fallire l'apertura dell'archivio. Scartato il ripiego silenzioso perché permette di scambiare dati effimeri per dati persistenti. Il ripiego in RAM mostra un banner fisso e blocca la sincronizzazione.


## 2026-11-27 · S-51d · Cancellazioni nella sincronizzazione
Matteo autorizza in chat, per S-51/S-51d, modifiche a `MoneyTracker/Sync/`, alla sync Android e ai due test esistenti che codificano il bug, `SyncServiceFlagOffTests.pushUploadsInOrderAndDeletesOnlyCurrentUsersOrphans` e `SyncEngineTest.pushUploadsDirtyAndMissingAndDeletesOrphansWithOneRequestEach`. Gli orfani cancellabili diventano esplicitamente noti alla base di sync.

La sync cancella sul server solo gli ID della base assenti in locale e non ricarica gli ID della base assenti sul server. La base dell'ultimo scambio riuscito è per utente e per tabella, in UserDefaults e SharedPreferences. Un campo JSON opzionale conserva gli ID già cancellati altrove fino al pull che li rimuove anche in locale: serve quando due push si susseguono o quando il pull viene ritardato. La base di push continua a contenere solo le righe condivise o appena caricate. In iOS, le letture in chiaro usano la paginazione già disponibile per evitare che il limite di risposta Supabase faccia risultare assenti righe ancora presenti.

Scartati il registro delle cancellazioni locali, il pull prima del push, i tombstone SQL e la rinuncia a propagare le cancellazioni. I percorsi di push delle migrazioni E2E sono invariati. Il rischio residuo è in S-51e.

Il §5 del progetto prevede l'adeguamento delle aspettative che falliscono per il cambio di protocollo. Su iOS, i test del login con remoto vuoto e del client in chiaro bloccato da E2E ora attendono la lettura degli ID prima dell'upsert. Su Android, i test della guardia, del consenso tra modalità e dei batch dichiarano la base coerente con lo scenario. Le verifiche sul blocco delle scritture, sulla conferma e sulle dimensioni dei batch restano attive.

I pull intermedi di migrazione mantengono la semantica precedente. Su Android il ripristino autenticato da questo dispositivo apre una nuova base dopo lo svuotamento deliberato del remoto, e il primo accesso con cloud vuoto accoda anche i movimenti creati prima del login. Gli ID remoti illeggibili sono registrati nella base Android. Se il dispositivo non ne ha mai avuto una copia, l'assenza locale non autorizza a cancellarli.

## 2026-11-27 · S-51f · Isolamento della vista radice

`MoneyTrackerApp.body` costruisce `RootView` sul MainActor. La closure `@Sendable` del `WindowGroup` restituisce la vista già costruita e il suo `body` compone l'interfaccia. Il coordinamento del ciclo di vita e la coda delle ricorrenze restano in `MoneyTrackerApp`, condivisi tra le finestre.

I rapporti di crash mostrano che SwiftUI può invocare la closure dalla coda `AsyncRenderer`. L'estrazione di `RootView` da sola ha superato la prima prova reale, ma l'ispezione del binario Debug ha rilevato ancora `swift_task_isCurrentExecutor` nella closure. Con `@Sendable` quella verifica è assente dalla closure nel binario Debug. Spostare anche la coda delle ricorrenze nella vista avrebbe creato una coda per finestra su iPad.

## 2026-11-27 · S-51g / S-51e / S-51h · Cancellazioni e test di sync

- S-51g: con lista remota dei conti vuota il pull elimina i conti locali già noti alla base. Se tutti i conti locali sono in attesa del primo push, resta la guardia sul pull vuoto. Quando coesistono conti noti e nuovi, questi ultimi conservano movimenti e budget locali.
- S-51e: la disattivazione usa il piano di S-51d nel preflight sul vault attivo. Il pull richiede gli ID previsti dal push e la verifica confronta l'intera copia allineata. Su iOS la ricevuta del vault è verificata anche prima di rimuovere i metadati della protezione. I percorsi di copia iniziale e le migrazioni SQL seguono le procedure esistenti.
- S-51h: il test del client precedente annulla e attende il push debounced del servizio moderno prima di contare le richieste. Le asserzioni originali sono tutte presenti.

## 2026-11-27 · S-52 · Autorizzazione e integrità dei collegamenti

Matteo autorizza in chat modifiche a `Sync/` su iOS e Android esclusivamente per S-52. I due ingressi UI di cancellazione del conto registrano la scelta esplicita nella sync. Su iOS il filtro della notifica SwiftData identifica il salvataggio remoto nel momento in cui viene emesso, prima della consegna differita su RunLoop. Su Android si mantiene la finestra di applicazione silenziosa con riallineamento del watcher.

Un push ordinario elimina un conto solo in presenza della scelta esplicita dell'utente. Le righe dipendenti ammesse dal confronto a tre vie si sincronizzano prima del conto. Se il server ha ancora movimenti collegati, il conto resta sul server. Una lettura incompleta che mostra ancora movimenti con quel conto preserva il conto locale. Un conto effettivamente cancellato altrove continua a sparire dal telefono. I movimenti ancora presenti sul server restano in locale, anche quando per effetto della FK hanno ormai il conto vuoto.

La riparazione in chiaro usa una RPC condizionale che aggiorna soltanto `account_id`, con controllo sul proprietario, sulla presenza del conto e sul marcatore di scollegamento deliberato. Il client richiede una copia locale con un conto ancora presente sul server e una riga priva di modifiche in coda. Un errore lascia il collegamento locale disponibile per il pull seguente. Scartato il caricamento integrale delle righe riparate, che poteva sovrascrivere una modifica concorrente. Scartata la classificazione di tutti i null come danno perché il form iOS permette esplicitamente di togliere un conto. Lo schema SQL è in CONSEGNA per Matteo e abilita la riparazione sui dati in chiaro. La protezione atomica della FK chiude la finestra tra il controllo del client e il DELETE.

## 2026-11-27 15:47 · Aggiornati due test esistenti (ok di Matteo)
- Cosa: `SyncRemoteGoldenTests` ora attende le letture paginate (order/limit, da S-50h `fd985e9`); `E2EGateTests:174` attende il `fetchIds(.accounts)` introdotto da S-51d.
- Perché: fallivano già prima di S-52 (verificato sul commit 2635388); il codice è giusto, i test erano indietro.
- Alternative scartate: lasciarli rossi.


## 2026-11-27 · S-70 · Autorizzazione Intents/ e gestione D-014
- **Chi decide:** Matteo (2026-11-26 in chat, riconfermato 2026-11-27).
- **Cosa:** autorizzata la modifica di `MoneyTracker/Intents/AddExpenseIntent.swift` (spese ed entrate) e l'aggiunta di `MoneyTracker/Intents/IntentCategoryMenu.swift`, esclusivamente per S-70a e S-70a2.
- **D-014 per S-70b:** specifica visiva nel progetto `.cantiere/progetto-s70-doppio-tap-simulazione.md` §3 + specifica di Matteo del 2026-11-27 19:05 + screenshot in `.cantiere/tmp/`; approvazione di Matteo prima del merge su `main` (S-70d).
- **Dettagli tecnici confermati:** «ultima usata» calcolata su `createdAt` decrescente per tipo (`uscita` / `entrata`, `isDone == true`, `!isTransfer`, non ricorrente, categoria ancora esistente); «suggerita» identica ad `AddTransactionView` (`LastUsedCategory.suggest` poi `KeywordCategoryClassifier` con >2 caratteri e ≠ `"Altro"`), solo se categoria disponibile; parametro opzionale `categoryName` aggiunto ad `AddIncomeIntent`; nella simulazione «E se…?» i conti esclusi dal totale sono selezionabili singolarmente nel menu (dopo gli inclusi, con `currentBalance`/`futureBalance`), «Tutti» resta il totale della Home (esclusi fuori) e i conti archiviati restano esclusi.

## 2026-11-27 · Movimenti, Ricorrenti, Abitudini, Statistiche (Matteo, in chat)
- Totali in fondo a ogni sezione di Movimenti, per qualsiasi mese, calcolati su ciò che la lista mostra (filtri compresi). Blocchi: Tutti = Uscite|Entrate; Fisse = Spese fisse|Entrate fisse; Uscite = Uscite; Entrate = Entrate; Trasf. = Trasferito; Ricorrenti = Uscite|Entrate programmate. Niente scritta «Mese successivo» (sostituisce S-70f).
- Occorrenze delle serie programmate come righe normali non effettuate (stesse dimensioni, angoli smussati), raggruppate in un gruppo tipo «In arrivo · pianificati» con totale a destra, in cima, SOLO nei mesi futuri; nel mese corrente restano in mezzo agli altri in ordine di data (Matteo, risposta B).
- Il filtro «Ricorrenti» diventa una sezione come le altre (niente pagina separata): solo serie programmate del mese, niente passato. Modifica/elimina serie restano.
- La vecchia pagina dei movimenti che si ripetono diventa «Abitudini», tasto in fondo a Statistiche. Criterio più severo: esclusi trasferimenti e rettifiche saldo, almeno 3 volte in 3 mesi diversi. Matteo autorizza la modifica in Domain/ per questo.
- Statistiche: tolti «↑/↓ rispetto al mese scorso», «Media mensile · ultimi 12 mesi», «2026 vs 2025» (il confronto annuale forse tornerà, da rivedere). Eccezione voluta al «solo visivo».
- Alternative scartate: tenere la pagina Ricorrenti separata (troppo confusa); soglia 2 occorrenze (coincidenze).

## 2026-11-27 · S-72 · Scelte tecniche del progetto (architetto)
- **Cosa:** progetto `.cantiere/progetto-s72-movimenti-abitudini.md`. Totali di sezione calcolati da una funzione pura sulle righe che la lista mostra (effettuati, pianificati, virtuali; trasferimenti esclusi da Uscite/Entrate, contati una volta per `transferGroupId` in «Trasferito»), blocco senza titolo. Logica nuova in file di `Views/` (iOS) e `ui/` (Android), non in Domain/. Unica modifica a Domain/: `RecurringSeriesDetector` (iOS e Android), autorizzata da Matteo. Android `domain/Statistics.kt` non si tocca: `prevMonthSpent`/`deltaPercent` servono al PDF, medie e totali annui restano coperti dai test e il confronto annuale potrebbe tornare. iOS `prevMonthSpent` resta per il PDF. In Ricorrenti la ricerca resta dentro il mese scelto. Filtro di sezione Android locale alla schermata, `TransactionFiltering` invariato.
- **Perché:** totali sempre uguali alla lista, zero test esistenti toccati oltre a quelli delle funzioni tolte da Matteo, nessuna zona intoccabile oltre l'autorizzazione.
- **Alternative scartate:** riusare `nextMonthTotals` di S-70f (calcola un altro mese e ignora ricerca e importi); aggiungere `Recurring` a `TransactionFiltering.TypeFilter` (tocca domain e i suoi test); rimuovere le funzioni morte di `Statistics.kt` (obbliga a cambiare `StatisticsTest`).

## 2026-11-27 · Risposte di Matteo al progetto S-72
- D2 ok: serie senza occorrenze nel mese si gestiscono dal mese in cui compaiono (pressione lunga); serie finite non compaiono in Ricorrenti.
- D3 sì: nel mese corrente anche i pianificati a mano stanno al loro giorno.
- D4 ok: eliminare NextMonthSummaryTests.swift e NextMonthSummaryTest.kt; adattare solo la navigazione di DemoShowcaseUITests, RecurrenceAppearanceUITests, RecurrenceCancelAndHomeUITests (asserzioni identiche).
- D1 = a: in Ricorrenti si vedono tutte le occorrenze del mese (già avvenute, da confermare, future); la differenza è visiva. «Niente passato» = niente storico dei mesi precedenti.

## 2026-11-28 00:35 · S-70k: nel comando «ultima usata» = solo storico stesso nome (come l'app)
- **Cosa:** il comando «Aggiungi movimento» propone le categorie con la stessa regola di AddTransactionView; tolta la riga «categoria dell'ultima spesa in assoluto».
- **Perché:** Matteo (prova S-70d) trovava «Svago · ultima usata» per «supermercato», mai usato: etichetta ingannevole.
- **Scartato:** tenere entrambe le righe (regola S-70a/S-70i).

## 2026-11-28 · S-73 · Saldi in Conti e regola delle date — APPROVATA DA MATTEO 2026-11-28 00:58 (proposta architetto)
- **Matteo:** sì al punto 1 (il numero sbagliato è la «→» piccola); in Conti NON si toglie niente: «A conti fatti», la «→» e tutto il resto restano, devono solo essere giusti. Regola date: opzione **B**.
**Punto 1 — Conti come la Home (bug).** La spesa fissa del 12/12 è salvata giusta (pianificata, non fatta): il saldo grande è uguale in Home e in Conti. Quello che sbaglia è il numero piccolo «→» sotto ogni conto e il totale «A conti fatti»: in Conti sommano TUTTI i pianificati di tutti i mesi, in Home solo quelli che pesano su questo mese (regola S-41). Stesso difetto su Android.
- **Proposta:** in Conti la «→» e «A conti fatti» usano la stessa regola della Home (stesso conto, stessi numeri ovunque). Supera la riga di S-41 «La tab Conti continua a mostrare "A conti fatti", previsione complessiva».
- **Come:** solo nelle schermate (`Views/`, Android `ui/`), nessun cambio a `Domain/`, ai dati o al saldo attuale. Nessuna migrazione. Task S-73a (iOS), S-73b (Android).
- **Scartato:** cambiare `AccountBalanceCache.futureBalance` in `Domain/` (zona intoccabile; un saldo che dipende dalla data dentro una cache invalidata solo al salvataggio resterebbe vecchio a cambio mese); lasciare «A conti fatti» globale e allineare solo le righe (il totale non sarebbe più la somma dei conti).

**Punto 2 — Regola delle date per uscite/entrate non fisse.** Oggi su iPhone una spesa normale con data futura (es. 15/01) conta SUBITO come pagata: scala il saldo di oggi in Home, Conti e Siri. Su Android invece diventa già «pianificata» da sola. Le fisse nascono sempre pianificate.
- **A. Bloccare la data al mese corrente (proposta di Matteo).** Pro: semplice da capire. Contro: toglie una funzione (non si potrebbe più segnare una spesa dimenticata del mese scorso, né pianificarne una futura), vietato dal restyling «nessuna funzione sparisce»; e non risolve davvero: una spesa del 30/11 inserita oggi 28/11 scalerebbe comunque il saldo di oggi.
- **B. Data futura ⇒ pianificata in automatico (CONSIGLIATA).** Date libere. Se la data è dopo oggi il movimento nasce «pianificato»: non tocca il saldo attuale, compare tra «In arrivo · pianificati» del suo mese e nella previsione solo del suo mese; quando arriva si conferma con lo swipe «Conferma», come fisse e ricorrenti. L'interruttore «Già effettuato» resta disponibile per forzarlo. Date passate o oggi: fatto, come ora. Pro: nessuna funzione tolta, stesso comportamento di Android, nessun calcolo nuovo (riusa pianificato/fatto). Contro: i movimenti futuri vanno confermati a mano quando arrivano; quelli futuri già inseriti come «fatti» restano così finché non li si sposta con lo swipe «Pianificato» (nessuna migrazione automatica: non sappiamo cosa intendevi). Task S-73c (iOS), S-73d (Android).
- **C. Conta la data, non la spunta.** Il saldo attuale considera solo i movimenti con data fino a oggi, tutto il resto diventa previsione da solo, senza conferme. Pro: zero tocchi. Contro: cambia il calcolo base dei saldi in `Domain/` (zona intoccabile), in statistiche, budget, Siri e Android; rischio alto per un restyling.
- **Raccomandazione:** Punto 1 sì; Punto 2 opzione B.
- **Stato:** in attesa di Matteo (S-73q).

## 2026-11-28 · S-80 · Spese divise e crediti da recuperare — APPROVATA da Matteo 2026-11-28 (S-80q)
- **Cosa:** nuova funzione (dopo Sentiero, ramo `feature-split`). Progetto completo: `.cantiere/progetto-split-rimborsi.md`. Vincoli di Matteo D1–D4 recepiti (saldo attuale reale; statistiche sulla sola quota, rimborsi non sono entrate; archiviazione retroattiva nel mese della spesa; partecipanti con nome/dovuto/ricevuto senza Contatti).
- **Scelte principali:** (A1) nessun campo nuovo su `Transaction`: due modelli nuovi `Split` (partecipanti in JSON) e `SplitPayment` (un incasso per riga), tabelle `mt_splits` / `mt_split_payments` e due `kind` nel vault; (A3) il movimento di entrata collegato è la verità sull'importo ricevuto; (A4) stato, residuo, quote uguali sono calcolati, non salvati; (A5) l'eccedenza ricevuta conta come entrata normale; (A6) il resto dei centesimi lo assorbe l'utente; (A7) impostazione globale «Includi nelle previsioni»; (A9/A10) cancellazione della spesa con domanda esplicita, orfani ignorati e mai cancellati in automatico; (A11) divisione solo su uscite singole (no ricorrenti/trasferimenti in v1); (A14) `schemaVersion` + `direction` per debiti e ricorrente+diviso futuri; (A15) sync tollerante se il server non ha ancora le tabelle.
- **Perché:** i client vecchi (e il payload E2E riscritto per intero) non possono perdere dati di una funzione che non conoscono; incassi paralleli da due telefoni devono sopravvivere alla sync a tre vie S-51d; i valori derivati non generano conflitti; formula unica `S = A − ΣR − C` copre aperto, saldato, archiviato.
- **Scartate:** campi split su `Transaction` (perdita dati con client vecchi, migrazione su tabella grande); incassi dentro il JSON dello split (incasso perso in silenzio nei conflitti); toggle per singolo credito (duplica «Archivia»); bloccare i rimborsi oltre il dovuto (il bonifico vero andrebbe spezzato); cancellazione a cascata dei rimborsi (denaro reale cancellato senza conferma).
- **Zone intoccabili toccate (da autorizzare con S-80q):** `Models/` (solo file nuovi), `Persistence/SchemaMigration.swift` (solo V4), `Sync/`, `Export/PDFReportGenerator.swift`, `Domain/NotificationManager.swift`. Non si toccano `Transaction`, `Account`, `AccountBalanceCache`, `BalanceTrail`, ricorrenze, Auth, Intents.
- **Domande a Matteo (§2.3):** Q1 quota anche nei totali di Movimenti e «Fisse del mese» (consigliato sì); Q2 eccedenza = entrata (consigliato sì); Q3 promemoria spento, 7/14/30 giorni; Q4 mockup S-80m prima del codice (D-014).
- **Stato:** ✅ approvata da Matteo il 2026-11-28 in chat: «tutto come consigliato» → Q1 sì, Q2 sì, Q3 promemoria spento di serie con 7/14/30 giorni, Q4 mockup S-80m approvati prima del codice; zone §8 autorizzate. **Non si parte ora:** esecuzione dopo Sentiero, ramo `feature-split`, solo su via libera di Matteo.

## 2026-11-28 12:18 · Merge di redesign-sentiero su main
- **Cosa:** Matteo approva in chat («porta tutto su main») il merge di `redesign-sentiero` su `main` dopo il checkpoint completo (Commissione 10/10, S-73a..j chiusi).
- **Come:** fast-forward (main non aveva commit propri), push su origin.
- **Dopo:** i nuovi lavori partono da `main` su rami dedicati (es. `feature-split` per S-80).

## 2026-11-29 · Proposte S-71/S-81/S-82 — APPROVATE da Matteo il 2026-11-29 12:48 («tutto come consigliato»)
- **Cosa:** progetti esecutivi dell'architetto: `.cantiere/progetto-s71-import.md` (import dei dati esportati), `.cantiere/progetto-s81-valute.md` (valute estere con cambio BCE), `.cantiere/progetto-s82-archivio.md` (Archivio con allegati sincronizzati). Ognuno ha la sua sezione «Domande per Matteo» con raccomandazioni; nessun codice prima di S-71q / S-81q / S-82q.
- **Ordine consigliato:** **S-71 → S-80 → S-81 → S-82 (fase A, poi fase B)**, poi S-60 banca. Motivi: S-71 non cambia lo schema ed è la rete di sicurezza (backup/ripristino) prima di tre migrazioni; S-80 è già approvato; S-81 è piccolo e indipendente; S-82 è il più grande e l'unico con file sul cloud, costi e dati sanitari (art. 9), quindi per ultimo e in due fasi. Una funzione alla volta, ognuna sul suo ramo da `main`.
- **Strategia di migrazione (vale anche per S-60):** **una versione di schema per funzione, assegnata all'avvio del ramo nell'ordine di esecuzione**, sempre leggera e solo additiva (modelli nuovi, nessun campo nuovo su `Transaction`/`Account`). Con l'ordine consigliato: S-80 = SchemaV4 / Room 4 · S-81 = SchemaV5 / Room 5 · S-82 = SchemaV6 / Room 6 · S-60 = SchemaV7 / Room 7 (i progetti S-80 e S-60 dicono «V4/Room 4»: vale la regola, non il numero scritto). **Mai modificare una versione già unita su `main`** (i telefoni di Matteo l'hanno già aperta: cambiarla rompe l'apertura del database). Test di catena: store V3 popolato → ultima versione, dati identici. Supabase: uno script SQL idempotente per funzione; l'elenco dei `kind` del vault nel `check` si riscrive ogni volta **completo** (precedenti + nuovi), quindi gli script vanno eseguiti nell'ordine delle funzioni.
- **Scartate:** un'unica migrazione per tutte le funzioni (obbliga a progettare subito anche ciò che non è approvato e lega i rilasci tra loro; ogni ritocco successivo richiederebbe comunque una versione nuova); una «fondazione» con tabelle vuote create in anticipo (tabelle senza codice, da cambiare comunque); campi nuovi su `Transaction` per valute/archivio (client vecchi e payload E2E riscritto per intero li cancellerebbero; vedi S-80 A1).
- **Scelte chiave:** S-71 export v2 completo (il JSON di oggi non ha trasferimenti collegati, ricorrenze, categorie, id dei conti), identità per id, doppioni per contenuto saltati di serie, «Sostituisci» = allineamento per id con backup automatico e Annulla. S-81 modello 1:1 `TransactionFx` con id = movimento, `Transaction.amount` resta in valuta principale (nessun calcolo cambia), fonte Frankfurter v1 (dati BCE, verificata il 2026-11-29) con riserva BCE, richiesta con la sola data, offline con cambio provvisorio corretto da solo. S-82 modelli 1:1 `ArchiveItem` + `ArchiveFolder` + `Attachment`, cartelle predefinite virtuali con id fissi, cartella mancante = «Da smistare», file immutabili caricati prima della riga, bucket privato senza nomi nel percorso, quota per utente lato server, E2E sui file con chiave derivata (HKDF) e fase di migrazione ripetibile, ingresso da Movimenti + card Home solo quando serve (nessuna tab nuova).
- **Falle trovate (da sistemare nei task):** export JSON incompleto (S-71a); elenco valute con HRK abolita e simbolo CHF «₣» errato (S-81z, se Matteo vuole); categorie non sincronizzate (accettato, cartelle dell'archivio invece sì).
- **Stime:** S-71 ≈ 40 h · S-81 ≈ 45 h · S-82 ≈ 105 h (A 66 + B 39; fase C share extension ≈ 19 h a parte) · tempo di Matteo ≈ 2,5 h in tutto (approvazioni, SQL, prove reali).
- **Stato:** ⏳ in attesa di Matteo (S-71q, S-81q, S-82q).

## 2026-11-29 14:44 · Autorizzazione Intents per SchemaV4 (S-80b)
- **Cosa:** Matteo autorizza («ok Intents») a modificare `MoneyTracker/Intents/AddExpenseIntent.swift:18` da `SchemaV3.self` a `SchemaV4.self`, e solo quella riga.
- **Perché:** dopo la migrazione a V4 l'intent «Aggiungi spesa» apre lo store App Group con lo schema vecchio e fallisce (CoreData 134506).
- **Alternative scartate:** lasciarlo così (Siri e Comandi rotti dopo l'aggiornamento).

## 2026-11-29 16:40 · S-80d SQL spese divise (architetto)
- **Cosa:** appendice «S-80d · SQL» in `.cantiere/progetto-split-rimborsi.md` (script idempotente in un'unica transazione, ritorno separato, controllo finale 19 righe).
- **Scelte (Q1, Q3, Q6, Q7 dell'appendice):** `participants` come `text` e non `jsonb` (il server non riscrive il JSON, niente conflitti finti nel merge); nessuna FK verso le transazioni né tra le due tabelle, solo `user_id → auth.users on delete cascade`; `mt_e2e_activate` conta i due kind nuovi solo se il client li manda (app vecchie → `bt_e2e_counts`, nessuna perdita); disattivazione rifiutata con `bt_e2e_split_pending` se il vault ha spese divise e la tabella in chiaro è vuota.
- **Rischi:** script non provato su un database vero (lo prova l'impresa su PostgreSQL 16 prima di Matteo); funzioni E2E riscritte per intero; caso raro di disattivazione bloccata (Q7).
- **Per S-80e/f:** mandare sempre `split`/`split_payment` nei conteggi (anche 0), gestire `bt_e2e_split_pending` come «stato cambiato», azzerare la base del merge della tabella quando risponde 404.
- **Prova 2026-11-29 16:48 (capocantiere):** PostgreSQL 16.16 locale con base Supabase simulata (ruoli anon/authenticated/service_role, auth.users, auth.uid(), 5 tabelle mt_* minime) + S-50n, S-50q, S-50q.1 (13/4/3 righe come su Supabase). Script A.1 eseguito due volte → 19 righe entrambe; prerequisiti mancanti → si ferma senza cambiare nulla. Prove: 2 split sulla stessa spesa ok, participants identico, kind futuro accettato, importo ≥1e13 rifiutato, RLS tra utenti e anon, bt_e2e_active con protezione attiva, vault kind nuovi ok e sconosciuti rifiutati, Q7 bt_e2e_split_pending, disattivazione con righe in chiaro ok, Q6 bt_e2e_counts per app vecchia con split, activate app nuova e app vecchia senza split ok, cascata alla cancellazione account. A.3 ritorno: tabelle e funzioni ripristinate, idempotente, riapplicazione A.1 ok. Resta all'impresa solo il server finto (A.5).

## 2026-11-30 · S-88: «Sostituisci» con backup senza spese divise le cancella
- **Cosa:** regola «il file è la verità»: Sostituisci con un backup v2 privo di `splits` cancella le spese divise presenti; l'anteprima mostra quante. Backup resta formatVersion 2 con chiavi opzionali (piano `.cantiere/tmp/s88-piano.md`).
- **Perché:** coerenza con Sostituisci per tutti gli altri dati; v3 scartata (le app S-71 rifiuterebbero il file).
- **Chi:** Matteo «sì va bene». Esecuzione: Claude Code (subagenti) invece di Antigravity, su richiesta di Matteo.

## 2026-11-30 · Roadmap di lancio
- **Prima del lancio:** S-88 (spese divise nel backup), S-89 login Apple/Google, S-92 prova 7 giorni + 4,99 € una tantum, S-83 lettura notifiche banca, S-91 tour nuovo della demo, S-90 stress test totale (per ultimo).
- **Dopo il lancio:** S-82 scontrini (Archivio), S-81 cambio valuta.
- **Chi:** Matteo. Il tour torna (era stato tolto in S-0) come tour nuovo.

## 2026-11-30 · S-88c: incassi con importo ≤ 0 accettati all'import
- **Decisione:** l'import (iOS e Android) accetta gli incassi delle spese divise con importo zero o negativo, come fa la sincronizzazione; i calcoli delle spese divise li contano zero. Nessuna modifica al codice.
- **Perché:** dati arrivati dalla sync con importi così devono poter tornare uguali da un backup, senza righe perse.
- **Alternativa scartata:** rifiutarli all'import: farebbe perdere righe al ripristino di dati sincronizzati.
- **Chi ha deciso:** Matteo

## 2026-12-01 · Decisioni sui progetti S-89, S-92, S-83, S-91
- **Decisione:** approvati i 4 progetti della notte (`.cantiere/da-approvare-2026-12-01.md`, colonna «Tua scelta»). Diverse dal consiglio: S-89 D1 **niente login Apple su Android**; S-89 D6 **nuovo identificativo app «Bucktrail»** (prima di configurare Apple e Google); S-92 D8 **contatti DSA con i dati personali di Matteo**; S-91 D7 **swipe Conti uniformato ai Movimenti** (S-91u). S-83 incluso nei 4,99 €; un eventuale collegamento PSD2/Enable Banking sarà un **abbonamento a parte**.
- **Perché:** scelte di Matteo, lette una per una con il capocantiere.
- **Alternative scartate:** quelle consigliate nelle righe indicate sopra.
- **Chi ha deciso:** Matteo

## 2026-12-01 · S-89i: ok a toccare Persistence/SharedStore.swift
- **Decisione:** Matteo autorizza S-89i a cambiare la riga `appGroupId` in `Persistence/SharedStore.swift` (zona intoccabile) per il nuovo identificativo `com.bucktrail.app` / `group.com.bucktrail.app`. Solo quella riga.
- **Perché:** senza, la nuova app condividerebbe l'archivio con la vecchia o non lo troverebbe.
- **Chi ha deciso:** Matteo

## 2026-12-01 · S-96: post 18 diventa «panoramica dell'app»
- **Decisione:** il post 18 (aperitivo) è sostituito da una panoramica dell'app (Sentiero, E se, spese divise, abitudini, altro). Resta palette 6 fucsia e stile della serie. Eccezione: la slide 1 presenta l'app invece di una situazione con numero. Post normale, che Matteo ricondivide nelle sue storie personali (copertina leggibile anche rimpicciolita).
- **Perché:** post decisivo per far venire voglia di scaricare l'app; la ricondivisione personale amplia il pubblico.
- **Scartato:** storia 9:16 separata (Matteo: basta il post ricondiviso).
- **Chi ha deciso:** Matteo

## 2026-12-03 07:40 · In Debug l'app si firma senza «Accedi con Apple»
- **Cosa:** la configurazione Debug usa `MoneyTracker/MoneyTrackerDebug.entitlements` (solo App Group); la Release resta su `MoneyTracker.entitlements` con Sign in with Apple.
- **Perché:** il team personale di Matteo non può firmare Sign in with Apple, quindi Run su iPhone falliva. Matteo vuole installare la 2.0 con Run da Xcode.
- **Effetto:** in Debug sul telefono il pulsante «Accedi con Apple» non funziona; login Google/email e tutto il resto sì. Da riallineare quando arriva l'account Apple Developer (dal 6/12).
- **Scartato:** cambiare l'id dell'app o togliere la capacità anche in Release.
- **Chi ha deciso:** capocantiere, su richiesta di Matteo.

## 2026-12-03 · Lancio rimandato a data indefinita
- **Cosa:** dopo il meet Startup Geeks Matteo rimanda il lancio; l'app resta sua. Le voci di pubblicazione vanno in `.cantiere/ARCHIVIO-PUBBLICAZIONE.md` e non si ripropongono.
- **Alternative scartate:** lancio il 12/01/2027.

## 2026-12-03 · «2.0 COCI» versione di lavoro permanente
- **Cosa:** Matteo sviluppa Bucktrail per sé; si usa sempre «2.0 COCI».

## 2026-12-03 · Automazioni iOS (S-83)
- **Decisione di Matteo:** una sola sezione in Impostazioni con Siri, Notifiche banca e Comando rapido. Guide con la stessa grafica, schermate iPhone intere ingrandibili e pulsante di importazione nel passaggio pertinente.
- **Comandi:** importare i due modelli forniti da Matteo. Il modello banca contiene l’evento e le variabili Corpo, Titolo e Data. In Comandi si scelgono l’app della banca e il nome della sorgente. Per Aggiungi movimento la guida copre il tocco posteriore doppio o triplo.
- **Build:** preparare la Release personale sul Mac e installarla solo al via di Matteo.

## 2026-12-03 · Dialoghi guidati e saldo conti in Siri (S-83siri)
- **Decisione di Matteo:** descrizione, importo e conto in quest’ordine. La categoria si chiede se per la descrizione manca una categoria già usata o suggerita. Conti e categorie non riconosciuti richiedono un nuovo tentativo prima di salvare.
- **Implementazione:** le frasi Siri esistenti richiamano due azioni guidate dedicate. La registrazione riusa il salvataggio delle azioni già configurate in Comandi. Questa soluzione conserva i parametri dei modelli e il comando del tocco posteriore rispetto a modificare le azioni già usate da quei flussi.
- **Saldo conti:** breve introduzione e una riga puntata per conto con nome, saldo e valuta. Tutti i conti attivi entrano nella lista, compresi quelli esclusi dal totale generale. Ordine decrescente per saldo, alfabetico a parità. Si usa il saldo corrente e la valuta configurata già usati da Bucktrail.

### 2026-12-04 16:50 · S-83 include la memoria di sistema

Matteo include nel perimetro di S-83 una memoria interna a tutta l’app, condivisa dai flussi e isolata per account. Scelta tecnica di Codex per la prima versione: grafo logico con relazioni tipizzate, persistito in SQLite locale dedicato. Le inferenze previste si risolvono con collegamenti indicizzati e vincoli, senza richiedere un motore a grafo dedicato o un archivio di note. La sincronizzazione fra dispositivi resta da decidere. Dettagli e collaudo nel progetto S-83 §22.6.

### 2026-12-04 · Giroconti come un solo movimento (S-83)

Matteo chiede una riga senza segno e categoria, con titolo facoltativo nei giroconti manuali e titolo «Trasferimento» da notifica bancaria. Esclude i giroconti da statistiche, spese fisse, budget e saldo futuro. Codex mantiene le due scritture contabili sotto lo stesso gruppo perché i saldi correnti devono continuare a riflettere addebito e accredito. Si evita la migrazione dello schema richiesta da un unico record fisico.

### 2026-12-04 · Conferma esplicita dei giroconti bancari (S-83)

Per riconoscere proprietà dei conti, il suggerimento combina due avvisi di verso opposto, stesso riferimento qualificato, valuta e importo uguali e due conti attivi distinti da verificare. In assenza di tali elementi l’utente sceglie i conti. Si scarta l’accorpamento per importo e orario soli. La conferma usa due scritture con ID stabili per coppia e riferimento, verifica le conferme già registrate e tiene fuori dalla modalità rapida i riferimenti da rivedere.

## 2026-12-05 10:35 · Riunione delle automazioni e dei ritocchi COCI

- Matteo conferma il fix visivo sull’iPhone e chiede checkpoint, merge, push e backup. `main` può avanzare fino a `checkpoint-2026-12-05-1035`.
- La COCI installata resta la Release da `5508d01`. La riunione riguarda il repository e il magazzino. Il filtro conserva le prove aperte e S-83n resta in piano.

## 2026-12-05 18:55 · S-83c: quando un conto è «Collegato»
Matteo: solo dopo la prima notifica arrivata da quella banca; prima è «In attesa». Nessun interruttore ON se «Ricevi bozze dalle notifiche bancarie» è spento. Scartato: conferma a mano «Ho creato l'automazione» (l'app non può verificarlo).

## 2026-12-06 · S-83: sistema a cinque strati e memoria di sistema (architetto, proposta da approvare)
Progetto: `progetto-s83-notifiche-banca.md` §§24–35.
- **Cinque strati in un solo verso**: classificazione → estrazione → associazione conto → trasferimenti → memoria. Ogni campo ha provenienza e stato; la scelta dell'utente vince, la memoria e il modello suggeriscono soltanto; mai registrazione automatica. *Scartato:* motore unico «tutto insieme» (non spiegabile né testabile per strato).
- **Estrazione = livello A** (regole certe + formati appresi dalle conferme, stessa forma dei profili con ancore, senza regex dell'utente). Stima sui campioni della ricerca: ≈ 58 % complete senza memoria, ≈ 89 % dopo una correzione per fonte; il resto sono valute estere escluse per scelta. *Scartati:* regex scritte dall'utente (inusabili), modello addestrato da zero (nessun corpus: 3 testi reali italiani; due runtime; manutenzione).
- **Modello sul telefono (livello B) solo sperimentale e con soglia** (§30.3): Apple `SystemLanguageModel` on-device e Gemini Nano girano solo su telefoni recenti e, su Android, solo in primo piano; quindi solo ad app aperta, solo per campi vuoti, con controlli certi (sottostringa esatta, importo fra i candidati) e mai sul conto. `PrivateCloudComputeLanguageModel` vietato (il testo uscirebbe dal telefono). *Scartato:* farlo subito (sui campioni noti aggiunge 0–1 casi: gli errori residui sono dati assenti).
- **Conto «probabile»** quando la fonte ha un solo conto collegato: precompilato, mai bloccato, fuori da «Conferma tutti» finché non ha 3 conferme senza correzioni. Scelta limitata ai conti collegati alla fonte, con «Un altro conto…». *Scartato:* «sola app = conto certo» (la banca può avere conti fuori da Bucktrail) e «sempre da scegliere» (troppi tocchi per l'utente con un conto per banca).
- **Wallet**: collegamento `assumed` con le stesse 4 cifre della carta, verificato in automatico dal primo pagamento abbinato all'avviso della banca; se le cifre differiscono si chiede una volta. Doppione Wallet+banca: azione predefinita «Tieni uno solo», mai fusione automatica.
- **Trasferimenti fra app**: fusione in una bozza (T1) solo con candidati esatti **e** un indizio (riferimento, nome dell'utente, istituto dell'altro lato, IBAN dell'altro conto, coppia appresa); senza indizi solo suggerimento (T2). Finestre: 30 min istantaneo, 96 h ordinario. Conferma col percorso `confirmOwnTransfer` esistente. Conferma la decisione 2026-12-04 (niente accorpamento per soli importo e orario). *Scartati:* fusione automatica per importo/orario (falsi abbinamenti con amici) e nessun abbinamento (Matteo lo chiede).
- **Memoria**: SQLite di sistema dedicato per account (`memory-v1-<scope>.sqlite`), stesso file SQL su iOS e Android, un solo scrittore (l'app), intent e listener in sola lettura con ripiego senza memoria; importo una tantum dei file esistenti (lasciati intatti); escluso da backup e sync; «Cosa ha imparato Bucktrail» per vedere, eliminare, azzerare. Nessuna modifica a SwiftData/Room. *Scartati:* JSON unico (riscrittura completa a ogni conferma, conflitti fra processi), Room per la memoria Android (schema diverso da iOS, niente SQL condiviso), GRDB/dipendenze esterne, colonne nuove nei modelli finanziari (migrazione su dati veri senza necessità).
- **Ordine**: misura (f0) e mockup in parallelo → memoria base iOS/Android → associazioni+Wallet e classificazione/formati in parallelo → trasferimenti → interfaccia → riuso negli altri flussi → collaudo → prova sul telefono; modello solo dopo la soglia. Motivo: tutti gli strati scrivono nella memoria; una sola migrazione sui dati veri invece di tre.

## 2026-12-06 19:22 · S-83 filtro/memoria: risposte di Matteo e modo di esecuzione
Matteo: «tutto come consigliato» a tutte le 7 domande dell'architetto (partire subito con la memoria senza aspettare S-83v; conto probabile fuori da «Conferma tutti» fino a 3 conferme; conversione di una spesa confermata in trasferimento solo su tocco; commissioni come spesa a parte; memoria fuori da backup e sync; modello sul telefono rimandato alla soglia; zone protette autorizzate nei limiti di §35). Telefono Android: Samsung S26 Ultra. Massima approvazione su tutto, decisioni al capocantiere, ripartire da soli quando tornano i crediti. Scelte mie: mockup S-83u0 approvati dal capocantiere confrontandoli col Sentiero (rivedibili da Matteo); nessuna installazione sull'iPhone senza il suo ok e il backup (S-83r2); il 9/12 resta la reinstallazione COCI per la firma.

## 2026-12-07 18:01 · Si va verso il lancio: versione 1.0 stabile (decisione di Matteo)
Matteo: «siamo prossimi al lancio, dobbiamo arrivare a una versione stabile e perfezionata, collaudata perfettamente e funzionante in ogni dove». **Annulla il rinvio del 2026-12-03**: l'archivio pubblicazione è riaperto, social e landing tornano da pianificare.
- **Piattaforme:** iOS e Android insieme: il giorno in cui esce iOS, Android deve essere pronta (i 14 giorni di test chiuso Google si gestiscono dopo, quindi la data Android dipende da quelli).
- **Ambito 1.0:** tutto ciò che c'è in `redesign-sentiero` (restyling Sentiero, S-83 notifiche banca e memoria, split S-80, import S-71, già in `main`). **Fuori:** valute (S-81), allegati (S-82), banca diretta S-60: eventuali funzioni successive.
- Alternative scartate: lancio solo iOS; includere allegati e valute (slitta di molto).

## 2026-12-07 18:12 · Ordine dei passi verso la 1.0 e squadra (Matteo)
1. **Chiudere tutto ciò che è aperto**, niente nuove funzioni: solo chiudere e perfezionare. 2. **Tour della demo** (S-91, da discutere con Matteo) e collaudo perfetto. 3. **Stress test totale** («il più completo mai fatto»: ogni bottone, tab, movimento, categoria, caso illogico o lento; punteggio iniziale e finale veritiero con tutti i giudici; correzioni in autonomia fino a 10/10 reale; testo in `.cantiere/STRESS-TEST-TOTALE.md`). Lo lancia Matteo, quando e come dice lui. 4. **Prove reali** di Matteo, un pomeriggio intero con Claude, solo dopo lo stress test. 5. **Pubblicazione.**
- **Squadra da oggi:** Matteo + capocantiere (Claude) + Antigravity (agy). **Codex non c'è più** (forse rinnovato in futuro). Si lavora anche in parallelo, ma con 8 GB: una sola build/simulatore alla volta.
- **Autonomia piena:** permessi e decisioni a Claude/agy; se finiscono i crediti si aspetta il reset e si riparte, oppure l'altro prende i lavori.

## 2026-12-08 01:36 · Giroconto iOS E3: si tiene il «commit a due fasi» con correzioni (capocantiere, per delega di Matteo)
Antigravity ha chiuso i 3 punti bassi del giroconto con un commit a due fasi (file di staging, rename atomico, auto-riparazione, ~370 righe service + ~386 store + 728 di test), molto più dei ~60 righe di una versione minima. Collaudo (sola lettura): corretto, nessuna duplicazione, zone intoccabili non toccate; riserve: staging orfani, coda in memoria, messaggio impreciso. **Scelta: tenere con le tre correzioni** (chiusura4). Alternativa scartata: rifare la versione minima (altro giro di codice nuovo su denaro, nuovi rischi, buoni test già esistenti). **Da ricordare:** lo stress test totale deve colpire in modo mirato la conferma dei giroconti (crash fra le fasi, Siri/Tocco posteriore concorrenti, disco pieno).

## 2026-12-09 · Banca generica archiviata, solo Wallet + ultime 4 cifre (Matteo)
Per la 1.0 si archivia (spento da flag, codice conservato) il discorso notifiche bancarie generiche; resta il collegamento con i pagamenti del telefono (Wallet, iOS e Android) con associazione per ultime 4 cifre; «Cosa ha imparato Bucktrail» tolto dalla UI (la memoria interna resta); nuovo pulsante «Pulisci cache» in Impostazioni; tour S-91 approvato sul mockup e implementato su iOS e Android. Riapertura post-lancio come S-83-post. Alternativa scartata: tenere tutto il generico per la 1.0 (troppo fragile).

## 2026-12-09 · S-93a · Scelte tecniche Wallet-only, Android Google Wallet e memoria (impresa)
- **Interruttore unico di funzione (`BankFeatureFlags`) su iOS e Android:** `BankFeatureFlags.genericNotificationsEnabled = false` spegne tutto il flusso generico (notifiche bancarie/SMS/Nexi, `RegisterFromNotificationIntent` nascosto con `isDiscoverable = false` e uscita immediata, catalogo banche `BankAccountCatalogSheet`/`BankLinkedAccountsModal`, giroconti fusi da banca, selettore app bancarie Android) senza cancellare motore né test esistenti (i test archiviati del generico passano `allowGenericSources = true` oppure sono disattivati con `XCTSkip`/`@Ignore` motivato). `BankFeatureFlags.memoryPanelEnabled = false` rimuove la voce e la rotta di «Cosa ha imparato Bucktrail» lasciando attiva la memoria SQLite interna. *Alternativa scartata:* cancellare i file del motore/UI generici (ostacolerebbe la riapertura `S-83-post` e perderebbe la regressione del parser).
- **Android Google Wallet (`com.google.android.apps.walletnfcrel`):** il `BankNotificationListener` in modalità Wallet-only accetta esclusivamente il pacchetto ufficiale di Google Wallet (`com.google.android.apps.walletnfcrel`, già usato come `GOOGLE_WALLET_SOURCE_ID`; Google Pay è stato rinominato in Google Wallet mantenendo lo stesso package ID; i vecchi pacchetti legacy come `com.google.android.apps.nbu.paisa.user` riguardano Google Pay India e non il mercato target). La lettura avviene tramite `NotificationListenerService` locale (nessun dato esce dal dispositivo). Limite noto Android: alcune carte/banche emettono notifiche Google Wallet senza le ultime 4 cifre nel testo, oppure il sistema operativo può non notificare pagamenti contactless se le notifiche di Google Wallet sono disattivate; in quel caso la bozza resta in cassetta con scelta conto manuale e associazione al volo (regola 2b). *Alternativa scartata:* accettare anche le app bancarie per compensare Google Wallet (violerebbe la decisione di spegnere il generico per la 1.0 e reintrodurrebbe duplicati).
- **Modello Wallet 4 cifre + regole (a)–(d) e migrazione:** stato persistito nel JSON locale `bank-inbox-v1.json` (`walletAccounts: [accountId -> { enabled, digits }]` + `walletMigrationVersion = 1`), nessuna migrazione SwiftData/Room (zero rischio su dati reali). Regole verificate con unit test su iOS e Android: (a) aggiunta di 4 cifre accende automaticamente il conto; (b) conferma di una bozza Wallet con carta sconosciuta associata a un conto lo accende e salva le 4 cifre; (c) spegnendo il conto le cifre smettono di instradare le bozze; (d) riaccendendolo tutte le cifre del conto vengono azzerate (ripartenza pulita). Validazione: 4 cifre ASCII esatte; unicità globale fra conti attivi con richiesta di conferma (sposta su questo conto / mantieni l'altro). Migrazione una tantum idempotente all'avvio: conserva ogni collegamento esistente a 4 cifre su conti attivi (accendendo il conto) e ignora in modo sicuro profili bancari/alias/conti archiviati senza toccare conti né movimenti.
- **Audit memoria (`.cantiere/tmp/audit-memoria.md`) — estensioni sicure implementate nella 1.0 vs post-lancio:**
  - *Estese ora (sicure, zero impatto sui calcoli):* (1) aggiornamento in tempo reale di `history_index` (`recordManualMovement`) al salvataggio di un movimento manuale (prima si aggiornava solo al riavvio/foreground successivo); (2) auto-applicazione della categoria suggerita dalla memoria nell'inserimento manuale (stesso rispetto di `categoryManuallySelected`); (3) suggerimento del conto più usato per quel nome movimento (preselezione sicura in nuovo movimento + etichetta «Ultimo usato»); (4) proposta facoltativa con chip cliccabile dell'importo ricorrente abituale («Solitamente …») quando la moda storica ha ≥ 2 occorrenze coerenti.
  - *Rimandate a dopo il lancio:* (a) sincronizzazione cross-device della memoria SQLite (richiede design E2E/merge dedicato e decisione utente); (b) suggerimenti per spese divise/partecipanti abituali o filtri di ricerca predittivi; (c) suggerimento automatico di spesa fissa/ricorrente dall'editor manuale (già coperto in cassetta bozze via M19; nell'editor manuale rischia di spuntare «Fissa» per errore su spese variabili). *Alternativa scartata:* scrivere automaticamente l'importo ricorrente nel campo importo senza tocco utente (rischio concreto di salvare importi sbagliati su spese variabili).

## 2026-12-09 · S-93b · Pulsante «Pulisci cache» in Impostazioni (impresa)
- **Perimetro sicuro della cache (`AppCacheCleaner` su iOS e Android):**
  - *iOS:* `URLCache.shared` (misurato tramite `currentDiskUsage` e svuotato con `removeAllCachedResponses()`), `Library/Caches/` (escluse cartelle di sistema gestite da iOS come `Snapshots`, `com.apple.dyld`, `com.apple.metal`, `com.apple.opengl`, `com.apple.nsurlsessiond`, `com.apple.UIKit.pboard`, `CloudKit` e i file SQLite gestiti da `URLCache` in `<bundle-id>/Cache.db*` / `fsCachedData` per evitare doppio conteggio o residui fantasma non eliminabili), `tmp/` (`temporaryDirectory`: PDF report e file temporanei), `Documents/Inbox/` (se presente, copie da «Apri in…») e cache in memoria rigenerabili (`AccountBalanceCache.shared.invalidateAll()`).
  - *Android:* `cacheDir` (incluso `cacheDir/exports/` con CSV/JSON/PDF temporanei di `ShareFiles`, con azzeramento immediato dei riferimenti locali `csv`/`json` in `SettingsSheet`) ed `externalCacheDir`. Esclusa `codeCacheDir` (gestita da ART).
  - *Protezioni:* mai toccati SwiftData/Room (`default.store*`, `databases/`), Keychain/AndroidKeyStore, chiavi/backup E2E, `UserDefaults`/DataStore/`SharedPreferences`, backup automatici di import (`Application Support/import/`, `noBackupFilesDir/import/`), `AuditLogger`, cassetta bozze Wallet (`BankInbox`), memoria SQLite (`MemoryStore`). Controllo esplicito anti-symlink (mai seguire collegamenti simbolici fuori dalla cache) e blocklist difensiva sui nomi di file utente.
  - *Alternative scartate:* (1) cancellare l'intera `Library/Caches` senza escludere `Snapshots`/`Cache.db` (iOS ricrea subito il file SQLite vuoto di `URLCache`, impedendo allo stato post-pulizia di azzerarsi a «Niente da pulire»); (2) includere `Application Support/import/` (sono i backup di sicurezza automatici per «Annulla ultima importazione» a 7/30 giorni, quindi dati utente protetti); (3) includere `codeCacheDir` su Android (gestita dal runtime ART, può degradare l'avvio).
- **UI e feedback:** sezione «Cache» tra «Info» e «Account» su entrambe le piattaforme, pulsante primario adattivo Sentiero (`ink`/`paper` o `ink`/`surface`; stato vuoto/disabilitato `fog`/`smoke` per mantenere contrasto AA in tema chiaro e scuro), nessun alert di conferma, spiegazione su due righe compatte in `inkSecondary` (`smoke`) senza troncamento in tutte le 7 lingue (verificato anche in DE e con testo grande), feedback immediato con aptico e toast capsule non bloccante (2,6 s).
- **Nota per S-91:** la nuova sezione «Cache» in Impostazioni andrà riflessa nella Guida/mappe Impostazioni del tour dal task S-91 (registrato in `.cantiere/tmp/AVANZAMENTO.md`).

## 2026-12-09 · S-91i · Scelte tecniche Tour e Guida iOS (impresa)
- **Motore suggerimenti custom (`GuideTipEngine`) in `UserDefaults` al posto di TipKit:** le regole della specifica (max 1 suggerimento visibile per volta sull'intera app, max 1 nuovo all'ora, max 2 comparse o 1 per T05/T06/T12, sparizione permanente su ✕ o al primo uso della funzione, silenzio assoluto in demo/benvenuto/giro/mappe/paywall/fogli, ripristino tramite «Rivedi i suggerimenti») e l'aspetto visivo inline Sentiero (tavole `Tip1..3.png`, incluso triangolino T10) sono governati in modo 100% deterministico, testabile con unit test puri (`GuideTourAndTipsTests`) e privo delle oscillazioni di TipKit tra versioni iOS. *Alternativa scartata:* TipKit di sistema (popover non conformi al mockup inline Sentiero, comportamento opaco su frequenza/cooldow e testabilità limitata).
- **Ancore reali live via `GuideAnchorRegistry` + `.onGeometryChange` (`.global`) al posto di `anchorPreference`:** su iOS 26/27 `anchorPreference` non attraversa le barriere di `TabView`, `NavigationStack`, `List` e sheet. Il registro centrale `@Observable` (`GuideAnchor.swift`), aggiornato tramite `.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) }` quantizzato a `0.5 pt` con rimozione sicura tramite token UUID in `.onDisappear`, segue in tempo reale ogni elemento durante scroll, rotazione e Dynamic Type; inoltre `GuideHostModifier` osserva il registro solo quando un overlay è attivo (zero overhead a riposo). *Alternativa scartata:* `anchorPreference` (non propagava oltre `TabView`/`NavigationStack`) o coordinate fisse percentuali (si rompono con Dynamic Type, scroll e lingue lunghe).
- **Host overlay unificato sul root (`RootView`) e nei fogli (`AddTransactionView`, `WhatIfView`, `AccountsView` edit, `SettingsView`):** spostando `.guideHost(.root)` sul `ZStack` esterno di `RootView` (fuori dal `.clipped()` di `ContentView`), il velo scuro copre l'intero schermo edge-to-edge (status bar, notch, banner demo, home indicator) senza bande chiare, mentre le tappe nei fogli vivono direttamente sul rispettivo foglio. I 4 quadranti attorno al buco assorbono i tocchi lasciando il buco 100% pass-through per i gesti reali interattivi (tappe 1.2, 1.4, 4.2).
- **Anteprime del Benvenuto (W1–W4) native SwiftUI adattive:** invece di immagini PNG statiche (che congelerebbero lingua italiana e tema chiaro), le 4 anteprime in `WelcomeView.swift` sono componenti SwiftUI leggeri costruiti sui token `DS.*` adattivi e tradotti nelle 7 lingue, fedeli a `Benvenuto.png` in chiaro, scuro e AX-XL senza appesantire il bundle.
- **Spesa scaduta per Tappa 1.2 solo nel container demo del giro (`GuideStore.ensureDemoOverdueExpenseIfNeeded`):** `DemoDataSeeder` non include spese scadute (i suoi test verificano conteggi e totali esatti). La spesa scaduta di prova viene creata solo all'avvio del Capitolo 1 con guardia esplicita `isDemoMode == true` sul container demo, mai su `realContainer` e senza toccare `DemoDataSeeder`.
- **Allineamenti S-93a, S-93b e S-91u:** Tappa 5.3, Tip T12, voce Guida e Mappa Impostazioni 2/2 usano Wallet («Pagamenti con il telefono») senza «Cosa ha imparato Bucktrail»; Mappa Impostazioni 2/2 include «Cache» (pin 5); Tappa 4.2, T09, Mappa Conti e «Gesti utili» riflettono i gesti reali di `SwipeRules.swift` (sinistra = elimina, tocca = modifica, tieni premuto = archivia/escludi). La voce «Prova e acquisto» resta dietro `StoreConfig.isPaywallEnabled` (spenta in Release come oggi).

## 2026-12-09 · S-91a · Scelte tecniche Tour e Guida Android (impresa)
- **Geometria live con `positionInRoot() + size` (non `boundsInRoot()`) e `GuideAutoScrollEffect` deterministico:** in Jetpack Compose `boundsInRoot()` restituisce il rettangolo tagliato dal viewport del `verticalScroll()`, risultando `Rect.Zero` per ancore fuori schermo sotto la piega (es. `HOME_OPEN_CREDITS_CARD`, `SETTINGS_QUICK_TILE_ROW`, `SETTINGS_IMPORT_SECTION`, `ADD_TX_FIXED_TOGGLE`). Usando `positionInRoot()` + `coords.size` ogni ancora registra sempre la propria geometria reale non tagliata, consentendo a `GuideAutoScrollEffect` di calcolare il delta esatto `rectInRoot.top - desiredTopPx` su qualsiasi schermo (da 360dp a 411dp+) e `fontScale` (fino a 1.5–2.0), mentre `TourSpotlightLayer` e `GuideMapOverlayLayer` filtrano la visualizzazione all'area visibile sicura. *Alternativa scartata:* percentuali fisse su `scrollState.maxValue` (instabili tra lingue lunghe, font grandi e schermi piccoli).
- **Host overlay per finestra Dialog (`ROOT`, `ADD_TRANSACTION`, `WHAT_IF`, `EDIT_ACCOUNT`, `SPLIT_DETAIL`, `SETTINGS`):** su Android `SheetPage` e `FullScreenForm` usano `Dialog(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)`, che apre una finestra Android separata con proprio spazio coordinate; montare `GuideHostOverlay(host)` direttamente dentro ciascun `Dialog` (incluso `SplitDetailScreen`, differenza architetturale voluta rispetto a iOS dove `SplitDetailView` è su `NavigationStack`) garantisce buco ed overlay allineati al singolo pixel e supporto nativo a `BackHandler`.
- **Persistenza locale in Jetpack DataStore (`bucktrail_guide_prefs`) separata da Room/sync:** lo stato del Benvenuto, dei capitoli completati, di «Primi passi» e del motore `GuideTipEngine` (cooldown 1h, max comparse, dismiss, contatori) vive in un DataStore dedicato, mai in Room e mai sincronizzato su Supabase; zero migrazioni DB, zero rischio sui dati utente.
- **Adattamenti di piattaforma Android nel Capitolo 5, Benvenuto e Guida:** 5.1 = riquadro Impostazioni rapide (`QuickAddTileService`), 5.2 = widget Saldo (`BalanceWidget`) + pressione lunga icona, 5.3 = Google Wallet + ultime 4 cifre (S-93a); Mappa Home 1/2 a 7 pallini (include FAB verde `+`); Mappa Impostazioni 1/2 usa «Blocco app» (biometria/PIN); Mappa Impostazioni 2/2 include Scorciatoie Android, Wallet e Cache (S-93b). Zero termini iOS (`Siri`, `Face ID`, `iPhone`, `Tocco posteriore`) nelle 301 chiavi `guide_*` delle 7 lingue, garantito da unit test automatico (`GuideTourAndTipsTest`).
- **Isolamento test strumentali preesistenti (`GuideFeatures.suppressAutomaticGuide`):** rileva automaticamente la presenza di `InstrumentationRegistry` e sopprime Benvenuto/suggerimenti automatici nei test UI esistenti finché un test S-91 non attiva esplicitamente `enableGuideInInstrumentationTests = true`. *Alternativa scartata:* modificare tutti i 18 test UI Android esistenti.

- **2026-12-09 · Guida: via «Mappe» e «Rivedi i suggerimenti»; mappe solo dal «?» (Matteo):** le mappe numerate compaiono solo toccando il «?» della schermata (Home, Movimenti, Statistiche, Pianifica, Conti, Nuovo movimento, Impostazioni). Tutto ciò che dicono i 12 suggerimenti è già nel tour, quindi «Rivedi i suggerimenti» non serve. Alternativa scartata: tenere la lista Mappe in Guida.
- **2026-12-09 · Demo sempre fresca (Matteo):** ogni capitolo del tour e ogni «?» partono da una demo completa e rigenerata; spegnendo la demo (anche a mano) torna allo stato iniziale. iOS: `demoResetHandler`; Android: `setDemoMode` rigenera e un Mutex impedisce due rigenerazioni sovrapposte.
- **2026-12-09 · Primi passi in tendina dal basso (Matteo):** sostituisce la scheda in Home e la sezione in Impostazioni resta come lista con freccia di riavvio; la tendina sparisce da sola quando tutte le voci sono spuntate; la scelta manuale prevale sul calcolo automatico.
- **2026-12-09 · Tappe «prova»: scorrimento verticale bloccato (Matteo):** `locksUnderlyingScroll` (iOS `scrollDisabled` sul TabView, Android `userScrollEnabled`/`verticalScroll(enabled)`), così dal riquadro bianco non si scorre più la schermata sotto.

## 2026-12-10 — «2.0 COPIA»: ramo separato per l'abbellimento grafico animato
- **Cosa:** le animazioni (tab bar viva, «+» che si espande, numeri che scorrono, salvataggio con premio, card di Home a cascata, swipe colorato, grafico che si disegna) si fanno SOLO in una copia: cartella `../MoneyTracker-copia`, ramo `copia-2-0` (partito da `redesign-sentiero` al commit 99f81a7). «2.0 COCI» (ramo `redesign-sentiero`) resta intoccata.
- **Perché:** Matteo (2026-12-10): se funziona si porta in COCI, altrimenti si butta.
- **Come si porta in COCI:** cherry-pick dei commit scelti da `copia-2-0` su `redesign-sentiero`, solo con l'ok di Matteo.
- **Alternativa scartata:** lavorare sullo stesso ramo con un flag (rischio di sporcare COCI).

## 2026-12-10 — «2.0 COPIA» approvata e portata in COCI
- **Cosa:** Matteo ha approvato le animazioni provate nella copia: merge di `copia-2-0` in `redesign-sentiero`; copia (cartella `../MoneyTracker-copia`, ramo `copia-2-0`, script di installazione) eliminata dal Mac.
- **Installazione sul telefono:** richiesta e poi fermata da Matteo (doveva uscire): COCI nuova NON è ancora installata; sul telefono resta anche l'app di prova «Bucktrail COPIA» (da togliere).

## 2026-12-10 — Mail di conferma/reset e cambio password (richiesta di Matteo)
- **Cosa:** le mail puntano a pagine di `bucktrailapp.com` (`account-confermato`, `reset-password`) con `token_hash` nel link; la pagina verifica il codice e, per il reset, mostra il modulo con due password, 5 regole (8 caratteri, minuscola, maiuscola, numero, speciale), occhio, «Conferma» grigio→nero; esiti «Fatto» (spunta verde) / «Si è verificato un problema» (x rossa, Riprova, ciao@bucktrailapp.com). In app: Impostazioni → Cambia password (attuale + nuova ×2, «Password dimenticata?» che riusa il flusso del login con esito neutro).
- **Perché così:** il link non dipende da «Redirect URLs» né da deep link, funziona uguale su iPhone/Android, nessuna modifica a `Auth/` per intercettare i link. La verifica della password attuale usa una chiamata a parte (iOS `URLSession`, Android `api.signIn` senza salvare) che non tocca la sessione.
- **Scelte mie (non chieste):** minimo 8 caratteri come quinta regola; lo spazio non conta come carattere speciale; stessa regola su web/iOS/Android; il token sparisce dalla barra degli indirizzi; `referrer: no-referrer`, nessun tracciamento sulle pagine; account solo-Apple/Google: «Imposta una password» via email; la registrazione NON è stata resa più severa (resta ≥6): da decidere.
- **Zona intoccabile `Auth/`:** Matteo ha autorizzato esplicitamente («aggiungi cambio password in impostazioni», 2026-12-10). Aggiunti solo file nuovi + `changePassword` in SupabaseManager.
- **Scartato:** deep link/Universal Link per il reset (S-60m): più lavoro e dipendenze (dominio Apple, assetlinks), senza vantaggi per l'utente.

## 2026-12-10 — Lezione: la regola di sicurezza del sito (CSP) blocca le pagine che chiamano servizi esterni
- La prova dal vivo del reset ha mostrato «Si è verificato un problema»: `_worker.js` impone `connect-src 'self' …cloudflareinsights` e bloccava la chiamata a Supabase. Corretto solo per `/reset-password` e `/account-confermato`. Le prove in Chrome con server simulato non vedono la CSP: **per le pagine del sito, provare sempre con le intestazioni vere** (script locale in `.cantiere/tmp`, o la pagina online con un link finto).
- Il sito si pubblica a mano (Cloudflare, cartella `SOCIAL/landing`): wrangler non è usato.

## 2026-12-11 — Bucktrail gratis al lancio, poi abbonamento per tutti (decisione di Matteo)
- **Cosa:** al lancio l'app è gratuita per tutti, con il collegamento a Wallet incluso. Non si dice mai «gratis per sempre». Quando Matteo deciderà, arriva un abbonamento per tutti, anche per chi l'ha scaricata gratis: ordine di grandezza 0,99–1,99 €/mese, con sconto se si paga l'anno intero. Con l'abbonamento si potrà permettere anche la banca diretta (PSD2) come livello più alto, per chi la vuole; chi non la vuole resta sul livello base.
- **Perché:** far usare l'app, creare l'abitudine, misurare download, fascia di mercato e recensioni, e solo dopo posizionarsi e fissare il prezzo (seguendo il percorso suggerito da Startup Geeks, senza pagarli).
- **Alternative scartate:** acquisto una tantum 4,99 € (vecchio piano S-92); lasciare gratis a vita chi scarica al lancio (mia proposta, non scelta da Matteo).
- **Conseguenze aperte:** (1) «senza abbonamento» e «4,99 € una volta» non si possono più promettere: da togliere dalla landing, dai termini e dai post social prima di pubblicare; (2) quali dati si misurano (contatori degli store + recensioni; fascia d'età non disponibile dagli store); (3) la 1.0 esce con paywall e abbonamento spenti ma predisposti; (4) il modello banca a 2 livelli del 03/12 resta valido.
- **Effetto sul codice ora:** nessuno: paywall, prova di 7 giorni (S-92) e login (S-89) restano spenti.

## 2026-12-11 — Termini di utilizzo: clausola finale completata
- **Cosa:** sostituito l'ultimo `[DA COMPLETARE]` di `termini.html` / `terms-en.html` con: limitazione di responsabilità nei limiti di legge (restano i diritti dei consumatori), backup/export a carico dell'utente e dati cifrati non recuperabili senza chiave, avviso nell'app per modifiche importanti, legge italiana, foro del consumatore per legge e altrimenti «foro del titolare». Data «Ultimo aggiornamento: 11 dicembre 2026»; tolta la dicitura «bozza da far verificare».
- **Perché:** Matteo ha approvato le proposte e confermato la rimozione della dicitura (11/12). Non è un parere legale: se un giorno ci sono utenti paganti, farlo vedere a un professionista.
- **Alternative scartate:** indicare una città per il foro (Matteo non l'ha fornita).
