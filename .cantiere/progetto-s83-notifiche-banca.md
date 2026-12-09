# Progetto S-83 — Movimenti dalle notifiche della banca (iOS + Android)

> **ARCHIVIATO per il lancio 1.0 (2026-12-09): attivo solo Wallet + ultime 4 cifre (S-93a).**
> Il codice del motore generico (notifiche banca/SMS/Nexi, profili banca, catalogo conti bancari, giroconti fusi da banca) e del pannello utente «Cosa ha imparato Bucktrail» resta conservato ma spento dietro i flag `BankFeatureFlags.genericNotificationsEnabled = false` e `BankFeatureFlags.memoryPanelEnabled = false` (iOS e Android) per essere ottimizzato e riaperto dopo il lancio (`S-83-post`).

> Architetto (Claude Code · Opus), 2026-12-01, lavoro notturno. **Proposta: va approvata (S-83z) prima del codice.**
> **Per chi esegue:** parti dal piano di passaggio in §23 e dall’ultima CONSEGNA. Usa §§0.1 e 22 per i criteri aggiornati e §17 per il contesto dei task precedenti.
> Fonti: `.cantiere/ricerca-s83-banche.md` (ricerca 2026-12-01), `.cantiere/banca-modello-economico.md` (prova reale iOS 27 e testi UniCredit),
> `.cantiere/progetto-s92-prova-acquisto.md` (§7, §15), `.cantiere/progetto-s89-login.md` (account, cancellazione).
> Nessun codice scritto: solo progetto. Dove scritto **«non verificato»** manca la fonte primaria.

---

## 0. Indice
1. Obiettivo e perimetro · 2. Stato attuale (codice) · 3. Fatti che vincolano (dalla ricerca) · 4. Approccio di lettura (opzioni e scelta) ·
5. Decisioni dell'architetto · 6. Pipeline e dati · 7. Estrazione dei campi (parser condiviso) · 8. Entrate/uscite, doppioni, preautorizzazioni, storni, Nexi ·
9. Categoria, conto, conferma · 10. iOS (Comandi, App Intent, Wallet, Messaggi) · 11. Android (NotificationListenerService, Play) ·
12. Privacy e sicurezza · 13. Messaggi non riconosciuti e apprendimento · 14. Legame con S-92, S-89 e modello economico ·
15. Schermate, testi, accessibilità · 16. Test, corpus, collaudo · 17. Task · 18. Cosa serve a Matteo (passo passo) · 19. Rischi ·
20. Decisioni da approvare da Matteo (S-83z) · 21–23. Memoria, filtro trasversale, passaggi · **24–35. Revisione 2026-12-06: classificazione,
estrazione e formati appresi, associazione conto e Wallet, trasferimenti fra app, memoria di sistema completa, modello sul telefono, casi, rischi, task**

Verifiche web fatte il 2026-12-01 per questo progetto: Google Play Help (permessi sensibili, «Financial features»), Android Developers
(`NotificationListenerService`), notizie e segnalazioni sulle «notifiche sensibili» di Android 15 (contenuto OTP nascosto ai listener non di
sistema). **Non trovata** nessuna regola Play specifica sul listener delle notifiche (nessun modulo di dichiarazione dedicato): valgono la
policy «User Data» (avviso evidente + consenso) e la dichiarazione «Financial features» → **non verificato** che basti (S-83v).

---

## 0.1 Filtro generico · revisione del 2026-12-04

Questa sezione aggiorna i criteri delle §§6–9, 16 e 17 per il filtro. Matteo ha confermato la ricezione su iPhone. I problemi riscontrati sono l’assegnazione sistematica a Portafoglio, l’importo a volte assente e la descrizione troppo lunga. Il filtro opera sull’input già ricevuto, funziona anche con una sorgente sconosciuta e usa i profili verificati per interpretare formati particolari. La memoria personale condivisa e i collegamenti ai crediti sono specificati nella §22.

> **Aggiornamento 2026-12-06:** classificazione, estrazione, associazione del conto, trasferimenti e memoria sono ora dettagliati nelle §§24–35. Dove contraddicono questa sezione vale l'elenco della §34 (conto «probabile» dentro le fonti collegate, testo mascherato conservato per imparare, messaggi misti con codice scartati).

### Interpretazione ed esiti

1. **Riconoscere l’evento.** Considerare titolo e corpo insieme, tenendo separate le righe. Distinguere movimento effettuato, operazione in attesa, annullamento, rifiuto e avviso informativo. Una parola isolata come «pagamento» in «pagamento rifiutato» o «verifica il pagamento» non prova un addebito. Nelle notifiche con più eventi, valutare ciascuna operazione separatamente se i dati sono attribuibili.
2. **Estrarre i dati.** Per ogni operazione individuare importo, valuta, data, eventuale controparte, riferimenti e indizi sul conto o sui conti coinvolti. Mantenere distinti i dati letti dalla notifica e le associazioni fatte da Bucktrail. Un campo può essere certo, assente o ambiguo. Un conflitto fra titolo e corpo su un dato essenziale va mostrato in cassetta.
3. **Proporre la macrocategoria.** Uscita, entrata o trasferimento fra conti propri. Tenere separati mezzo (carta, bonifico, contanti), sottotipo (stipendio, bolletta, commissione, rimborso ecc.) e direzione. Una ricarica, un bonifico verso una banca o il nome di un intermediario richiedono riscontro prima di proporre il trasferimento. Un pagamento di carta di credito va trattato come regolamento fra conti propri se entrambi sono identificati e gli acquisti sono già tracciati sul conto carta. Negli altri casi si chiede verifica per evitare di contare le spese due volte.
4. **Assegnare un esito.** Bozza pronta con tipo, importo, valuta e conto validi, entrambi i conti per un trasferimento. Bozza da completare con il motivo visibile per ogni campo essenziale mancante o ambiguo. In attesa per un evento bancario esplicitamente provvisorio o programmato. Nessun movimento per avvisi informativi, rifiuti e autenticazioni. Già ricevuta quando il riferimento all’evento è certo. Un testo troncato o di formato sconosciuto con indizi di movimento finisce tra le bozze da completare. Un avviso senza indizi di movimento non riempie la cassetta.
5. **Confermare.** Solo una conferma dell’utente crea o modifica un movimento. Le bozze in attesa o incomplete sono escluse dalla conferma in blocco. Prima di salvare si ricontrollano i conti e la presenza di un movimento già confermato, anche se la stessa azione viene ripetuta o arriva un aggiornamento mentre la bozza è aperta.

### Regole per i campi

- **Importi e valute.** Usare importi decimali esatti e conservare l’associazione con valuta e ruolo. Distinguere importo del movimento, saldo, plafond, tasso, commissione, rate e totali aggregati. Riconoscere simboli e codici, separatori locali e spazi Unicode. Un valore come `1.234` o un simbolo come `$` richiedono contesto affidabile. Mai ricavare l’importo dal saldo né calcolare una conversione dalla notifica per riempire un dato assente. Se sono espliciti l’importo originario e l’importo addebitato, proporre il secondo con la sua valuta. In caso di trasferimento con cambio, conservare distinti addebito e accredito e lasciare la bozza da completare se il flusso di conferma non può rappresentarli. Una commissione inclusa nel totale non genera una seconda voce.
- **Conti.** Proporre solo conti attivi con riscontro affidabile e compatibili con il movimento. Nessun ripiego sul primo conto o su Portafoglio. Portafoglio è ammesso per contanti con associazione esplicita o se l’utente lo sceglie. Per un trasferimento i due conti devono essere distinti e ciascun lato deve avere un ruolo.
- **Titolo.** Estrarre l’esercente, la controparte o una breve causale. Puntare a 1–3 parole quando bastano a riconoscerla. Tenere il nome leggibile senza includere importi, saldo, riferimenti, codice di autenticazione o frasi promozionali. Usare il sottotipo se è noto, altrimenti «Uscita» o «Entrata» solo se la direzione è nota. Applicare le regole di conservazione locale e mascheramento della §12 al testo sorgente.
- **Data e stato.** Preferire la data dell’operazione se è distinguibile da data valuta, scadenza e data della notifica. Per date ambigue o assenti usare la data di ricezione indicandola come tale. Una data futura esplicitamente riferita a un pagamento programmato lo lascia in attesa. Se manca la conferma definitiva, il passare del tempo da solo non trasforma l’autorizzazione in spesa.

### Doppioni, aggiornamenti e storni

- Separare l’identità della **consegna della notifica** dall’identità del **movimento**. Una chiave di consegna stabile o un riferimento bancario verificato e qualificato dalla sorgente possono dare un legame certo. Testo, importo, data vicina, nome e ultime cifre da soli segnalano solo una possibile corrispondenza. Questo criterio prevale sull’unione per impronta temporale della §6.4.
- Collegare autorizzazione, addebito, correzione o annullamento solo se il legame è certo. Gli eventi fuori ordine non riportano in attesa una voce già confermata dalla banca. In caso di conflitto, esporre la differenza per la revisione. Dopo la conferma in Bucktrail, un nuovo evento può proporre una correzione senza modificare il movimento esistente automaticamente.
- Il rilascio di una preautorizzazione chiude l’attesa senza generare un’entrata. Lo storno contabilizzato o rimborso effettivo è un evento finanziario separato, anche se parziale. Se il testo dice solo «storno» e lo stato contabile è incerto, chiedere verifica.
- Per due notifiche sui lati di un giroconto, o per una spesa già inserita a mano, mostrare la possibile corrispondenza se manca un legame certo. Un riepilogo o saldo di fine giornata non genera più movimenti. Un messaggio con operazioni distinte genera più bozze solo quando i campi sono attribuibili a ciascuna.

### Casi di accettazione aggiuntivi

Esempi sintetici, da aggiungere ai vettori condivisi iOS e Android. Il criterio vale anche con profili disabilitati.

| Caso | Esito atteso |
|---|---|
| Banca sconosciuta, pagamento `24,90 EUR`, disponibile `340,10 EUR` | Uscita da 24,90 EUR. Conto da scegliere. |
| `Addebito 1 234,50 EUR` e `Paid USD 1,234.50` | In entrambi i casi valore decimale 1234,50, nella valuta esplicita. |
| `Pagato 1.234` oppure `Pagato $20` senza altro contesto | Chiedere rispettivamente l’importo o la valuta. |
| `20 USD · addebitato 18,42 EUR · commissione inclusa 0,50 EUR` | Un’uscita di 18,42 EUR. |
| Trasferimento con 100 EUR addebitati, 108 USD accreditati e due conti propri | Due importi distinti nella stessa proposta. Nessuna conferma se il formato di salvataggio non può rappresentarli. |
| Acquisti 32 EUR, rata mensile 8 EUR, totale del piano 36 EUR | Chiarire quale evento è stato contabilizzato se il testo non lo specifica. Nessuna bozza dal totale del piano. |
| Notifica carta preceduta da OTP, poi conferma pagamento | L’OTP è scartato. La conferma è valutata autonomamente. |
| Preautorizzazione 100 EUR, poi addebito 83 EUR, infine arrivo tardivo della prima notifica | Con un legame certo resta una sola proposta a 83 EUR. |
| Rilascio preautorizzazione, rimborso parziale effettivo, semplice «storno» | Rispettivamente chiusura dell’attesa, proposta di entrata e verifica. |
| Due caffè uguali, o Wallet e banca mostrano apparentemente lo stesso acquisto | Segnalare la possibile corrispondenza senza fondere le voci solo per somiglianza. |
| Già confermata la stessa operazione, riconsegnata con riferimento certo | Nessun nuovo movimento. |
| `Disponibile 1200 EUR · carta •7554 · pratica 123456` | Nessun movimento. I numeri non diventano importi. |
| Conto archiviato, due conti candidati, o bonifico verso un conto di titolarità ignota | Bozza da completare. Nessuna assegnazione a Portafoglio. |
| Testo vuoto, avviso troncato, riassunto di più movimenti, due righe con importi attribuibili | Nessun movimento se vuoto. Verifica se troncato o ambiguo con indizi di movimento. Due bozze solo nell’ultimo caso. |
| Conferma ripetuta o contemporanea da due punti d’ingresso | Al massimo un salvataggio per la stessa bozza. |

---

## 1. Obiettivo e perimetro

Quando la banca manda una notifica di pagamento, prelievo o bonifico, Bucktrail la legge **sul telefono**, ne estrae importo, entrata/uscita,
esercente, data e ultime cifre della carta/conto e prepara un **movimento da confermare** («bozza») con conto e categoria già proposti. L'utente lo
conferma con un tocco (o tutti insieme). Funziona senza server, senza costi continui, senza account (S-89 non serve).
Sostituisce il collegamento PSD2 (Enable Banking/Salt Edge, troppo caro: `banca-modello-economico.md`).

**Cosa fa (v1)**
- iOS: nuova azione Comandi **«Registra da notifica»** usata da un'automazione che l'utente crea a mano («Quando ricevo una notifica da <app banca>»,
  iOS 27); azione **«Registra pagamento Wallet»** per l'automazione Wallet/Transazione; stessa azione usabile dall'automazione Messaggi (SMS della banca).
- Android: servizio di ascolto delle notifiche (`NotificationListenerService`) **solo per le app scelte dall'utente**.
- Entrambi: cassetta **«Da confermare»**, cassetta **«Da insegnare»** (messaggi non capiti), **«Incolla notifica»**, regole imparate dall'utente,
  abbinamento carta → conto, avviso di doppione, avviso «non riceviamo più notifiche da X».

**Cosa NON fa (v1)**
- Non registra movimenti senza conferma (D2). Non promette completezza: è un aiuto, non un estratto conto.
- Non legge gli SMS su Android (Play lo vieta a chi non è l'app SMS predefinita). Non legge email.
- Non manda mai il testo delle notifiche fuori dal telefono (né Supabase, né log, né analisi).
- Non scarica regole/profili da internet (si aggiornano con l'app).
- Non converte valute (S-81 è dopo il lancio): una spesa in valuta diversa resta bozza «da completare».
- Non tocca Models/Persistence/Domain/Sync/Auth/Export/ricorrenze/notifiche esistenti (§17, regole).

---

## 2. Stato attuale (letto nel codice il 2026-12-01)

| Cosa | iOS | Android |
|---|---|---|
| Aggiunta rapida esterna | `Intents/AddMovementIntent.swift` (`openAppWhenRun = false`, importo `Double` → `Decimal(roundedFromDouble:)`, `IntentContainer.shared`, `SyncService.shared.markTransactionDirty`) e `AddExpenseIntent.swift` (`AddExpense/AddIncome/CheckBalance`) | `shortcuts/*` (tile, scorciatoie), `data/QuickAddOps.save(... amount: Double ...)` |
| Movimento | `Models/Transaction.swift`: `name, amount: Decimal, type ("Uscita"/"Entrata"), category, categoryIcon, date, isDone, notes, account`. **Nessun campo «origine»** | `data/Entities.kt` (Room, `BucktrailDatabase` versione 4) |
| Conto | `Models/Account.swift`: **nessun campo ultime cifre** | idem |
| Categoria suggerita | `Domain/LastUsedCategory.suggest(for:history:availableCategories:)`, `Domain/KeywordCategoryClassifier.classify(_:)` (dizionario `CategoryKeywords.json`), `IntentCategoryMenu.incomeFallback` | `ClassifierProvider.classify`, equivalenti di dominio |
| Lettura notifiche | nessuna | nessuna (manifest: INTERNET, POST_NOTIFICATIONS, BOOT_COMPLETED, servizio tile) |
| Piattaforma | `IPHONEOS_DEPLOYMENT_TARGET = 26.5` (il trigger «notifica» esiste solo su iOS 27 dell'utente) | `minSdk 26`, `targetSdk 36` |

Conseguenze: le bozze, i collegamenti carta→conto e le regole **non possono stare nei modelli esistenti** (zona intoccabile, e un campo nuovo vorrebbe
dire migrazione di schema in conflitto con S-81). Vanno in un **archivio locale separato** (§6.3). Il movimento confermato è un `Transaction` normale,
creato **con `Decimal` esatto** (mai passando da `Double`, a differenza di `AddMovementIntent`).

---

## 3. Fatti che vincolano (dalla ricerca `.cantiere/ricerca-s83-banche.md`)

| # | Fatto | Fonte | Conseguenza |
|---|---|---|---|
| F1 | Testi esatti noti: **2 push UniCredit** (bonifico in entrata e in uscita) + **1 SMS Fineco**. Per le altre 29 banche: **non verificato** | A (Matteo), C | Niente regole per banca scritte «a fantasia»: serve un **corpus reale** |
| F2 | Stessa banca, formati diversi: «10 EUR» / «EUR 10.00», spazi doppi; Fineco «9,6 EUR» | A, C | Parser di importi robusto e indipendente dalla banca |
| F3 | Soglie: Nexi/Mediolanum/illimity da 2 €; Intesa, Isybank, BPER Card, MPS, Poste a scelta del cliente | B | Guida: abbassare la soglia; spese piccole possono mancare |
| F4 | Nexi Pay «modalità Pull»: la notifica può non avere importo/esercente | B | Bozza «da completare» o sorgente diversa |
| F5 | Push di carta all'**autorizzazione** (benzina/hotel: importo bloccato); nessuna push di storno documentata | B, C | Bozze, importo modificabile, avviso preautorizzazione |
| F6 | Fino a 4 notifiche per la stessa spesa (banca, Nexi, Wallet, SMS) | B, C | Deduplica + «una sorgente per carta» |
| F7 | Molte notifiche non sono movimenti (3DS, OTP, accessi, promemoria, marketing) | B | Filtro di scarto prima di tutto |
| F8 | Trigger iOS 27: funziona nella prova di Matteo (anche bloccato) ma perde eventi (forum: 7/10, 0/20) | A, D | Nessuna promessa di completezza; indicatore di salute; riconciliazione |
| F9 | Wallet: campi già separati ma fragile (rifiutate, esercente vuoto, ritardi di ore) | C/D | Wallet come canale facoltativo, sempre bozza |
| F10 | Android 15: contenuto delle notifiche con codici OTP nascosto ai listener non di sistema | stampa tecnica, segnalazioni KDE | Aiuta, ma il filtro OTP resta obbligatorio (Android < 15, codici non riconosciuti) |
| F11 | Android 13+: il listener è bloccato per app installate fuori dagli store («impostazioni con restrizioni») | stampa tecnica | Tester con APK: istruzioni per sbloccarlo |
| F12 | SMS falsi che imitano UniCredit/Poste/PayPal | C | Filtro per **app/pacchetto**, mai per titolo |

---

## 4. Approccio di lettura: opzioni e scelta

| Opzione | Come funziona | Pro | Contro |
|---|---|---|---|
| **A. Filtro generico per tutti** | Un solo estrattore: cerca un importo vicino a una valuta, parole di entrata/uscita, ultime cifre | Copre da subito banche mai viste; poco codice; nessuna manutenzione per banca | Sbaglia direzione o importo quando ci sono più numeri (saldo, soglia, cashback); esercente spesso perso; nessuna certezza |
| **B. Un modello per ogni banca** | Regole scritte banca per banca | Massima precisione sui formati noti | Oggi **impossibile senza inventare** (F1: 2 testi su 31 banche); i formati cambiano senza preavviso; ogni banca nuova = rilascio dell'app |
| **C. Per famiglie di formati** (es. «Nexi», «tracciato UniCredit») | Regole per circuito/processore | Meno regole di B | Le famiglie non sono documentate (F1); la stessa banca ha più formati (F2) |
| **D. Ibrido a strati (scelta)** | 1) **filtro di scarto** (OTP, 3DS, accessi, marketing); 2) **estrattore generico** robusto; 3) **profili dichiarativi** (dati JSON, non codice) per i tipi di messaggio verificati sul corpus; 4) **regole dell'utente** imparate dalle sue correzioni («Da insegnare») | Utile dal primo giorno (generico + UniCredit vero); migliora con dati reali senza inventare; i profili sono **dati testati** dagli stessi vettori su iOS e Android; l'utente risolve da solo i formati rari | Più pezzi da collaudare; serve un processo per far entrare i campioni (S-83b) |

**Scelta: D.** Motivo: la ricerca mostra che il valore non sta nelle regex ma nella macchina che **raccoglie, scarta, estrae e impara** (F1, F2).
Il generico dà una bozza ragionevole su qualunque banca; i profili correggono i casi verificati (oggi solo UniCredit bonifici); le regole
dell'utente coprono il resto senza aspettare un aggiornamento. Tutto finisce in **bozza da confermare**, quindi un errore del generico costa un tocco,
non un movimento sbagliato nei saldi.
Precedenza: **regola dell'utente > profilo > generico**. Un profilo entra **solo** con almeno un campione reale anonimizzato nei vettori (§16.2).

---

## 5. Decisioni dell'architetto

| # | Decisione | Perché | Scartato |
|---|---|---|---|
| N1 | **Approccio ibrido a strati** (§4 D): scarto → generico → profili JSON → regole utente | F1, F2: unico modo di essere utili senza inventare formati | Solo generico; un modello per banca; famiglie |
| N2 | **Sempre bozza da confermare** in v1 (cassetta «Da confermare»), con «Conferma tutti» | Preautorizzazioni (F5), doppioni (F6), trigger che perde o raddoppia (F8), notifiche false (F12), sola lettura S-92: un movimento sbagliato nei saldi è peggio di un tocco in più | Registrazione automatica (v2 eventuale, solo per regole «fidate» dopo N conferme senza correzioni: non ora) |
| N3 | **Archivio locale separato** («cassetta»): un file JSON versionato per piattaforma (`bank-inbox-v1.json`), **non sincronizzato**, **escluso dal backup** del telefono e dall'export Bucktrail | Zone intoccabili (Models/Persistence/Sync), nessuna migrazione di schema, privacy; volumi piccoli (≤ 500 voci) | Nuovo modello SwiftData/Room nello schema principale (migrazione + conflitto con S-81); sync delle bozze (testo bancario su server) |
| N4 | **Un solo motore** `BankNotificationEngine` (puro, senza UI né I/O) per iOS e Android, verificato da **vettori JSON condivisi** | Stessa regola, due implementazioni identiche (come S-92 E5) | Logica diversa per piattaforma |
| N5 | **Profili come dati**, non codice: `bank-profiles-v1.json` incluso nell'app; sintassi ad **ancore** (parole prima/dopo), niente regex scritte nei profili | Le regex hanno semantiche diverse tra `NSRegularExpression` e Kotlin; ancore = stesso comportamento, nessun rischio di backtracking | Regex nei profili; profili scaricati da server (superficie d'attacco, costi) |
| N6 | **Il testo della notifica non lascia mai il telefono** e non si salva se il messaggio è stato capito; si salvano solo i campi | Privacy (§12) | Salvare tutto «per debug» |
| N7 | **Codici e approvazioni (OTP, 3-D Secure, accessi) si scartano in memoria** prima di qualunque salvataggio, anche nella cassetta «Da insegnare» | Sono segreti di terzi | Salvarli mascherati |
| N8 | **Data del movimento = data della notifica**, salvo data+ora leggibili nel testo e compatibili (§7.5) | La data di sistema è affidabile; quella nel testo serve per i ritardi (Fineco: ore) | Solo testo; solo sistema |
| N9 | **Codice in cartelle nuove**: iOS `MoneyTracker/BankNotifications/` (motore, cassetta, intent, viste); Android `com.bucktrail.android.banknotif` | Zone intoccabili; regola S-92 E10 | Mettere l'intent in `Intents/` (zona protetta): non serve, gli App Intent funzionano da qualunque cartella del target |
| N10 | iOS: due azioni nuove **«Registra da notifica»** e **«Registra pagamento Wallet»**; nessuna modifica a `Intents/` esistente | Canali complementari (§10) | Un solo intent con campi facoltativi (guida più confusa) |
| N11 | Android: listener **filtrato per pacchetto** scelto dall'utente; il contenuto delle altre app non si legge nemmeno | Privacy, F12, revisione Play | Ascoltare tutto e filtrare dopo |
| N12 | **Doppioni: segnalati, mai fusi da soli**; prima difesa «una sorgente per carta» (guida + impostazione) | Due caffè da 1,20 € in 10 minuti sono veri | Fusione automatica per importo/ora |
| N13 | **Incluso nei 4,99 €** (§14) | Nessun costo continuo; è il vantaggio «basta Excel» | Abbonamento o acquisto separato |
| N14 | **Niente notifica nostra** in v1 quando arriva una bozza: contatore in Home e badge nella cassetta | Le notifiche sono zona intoccabile; la banca ha già avvisato; meno rumore | Notifica locale «nuova spesa da confermare» (eventuale v2) |
| N15 | Movimento confermato = `Transaction` **normale** (`isDone = true`), importo `Decimal` esatto; si sincronizza come ogni altro | Nessun cambio a Sync/Models | Campo «origine» nel modello |
| N16 | **Nessun Double** in tutto il percorso (testo → `Decimal`/`BigDecimal` → movimento) | Regola del progetto (Commissione, giudice 3) | Riutilizzare `AddMovementIntent.saveMovement` (usa `Double`) |

---

## 6. Pipeline e dati

### 6.1 Percorso di una notifica
```
iOS automazione / Wallet / Messaggi / Incolla        Android listener / Incolla
                 │                                          │
                 └──────────► NotificationEnvelope ◄────────┘
                                   │  (testo solo in memoria)
            1. Interruttore spento? fonte bloccata (§12.3)? limiti (§12.4)? → stop
            2. Filtro di scarto (§7.1): OTP/3DS/accessi/promemoria/marketing → stop (nulla salvato)
            3. Regola utente → profilo → generico (§7) → ParseResult
            4. Esito: bozza («Da confermare») | da completare | da insegnare | scartata
            5. Doppione interno (stessa impronta ≤ 10 min) → contatore, nessuna voce nuova
            6. Scrittura atomica nella cassetta (solo campi; testo solo per «da insegnare», mascherato)
                                   │
                    all'apertura dell'app (primo piano):
            7. Abbinamento conto (§9.2), categoria (§9.1), confronto con i movimenti esistenti (§8.3)
            8. Utente: Conferma / Modifica / Scarta / «È lo stesso di…» / Insegna
```
I passi 1–6 non leggono il database principale: possono girare **a telefono bloccato** (iOS) o nel servizio in background (Android) senza toccare SwiftData/Room.
I passi 7–8 avvengono solo con l'app aperta.

### 6.2 Tipi (identici sulle due piattaforme; nomi Swift, Kotlin uguale)
- `NotificationEnvelope { channel: iosNotification|iosWallet|iosMessage|android|paste, sourceId: String, sourceLabel: String, title: String, subtitle: String, body: String, postedAt: Date }`
  - `sourceId`: iOS = nome dell'app passato dall'automazione (normalizzato minuscolo senza accenti; il bundle id **non** è disponibile — non verificato, S-83s);
    Android = `StatusBarNotification.packageName` (fidato, lo dà il sistema); Wallet = `"wallet"`; incolla = `"paste"`.
- `ParseResult { outcome: draft|incomplete|teach|drop, dropReason?, kind: cardPayment|withdrawal|transferIn|transferOut|directDebit|refund|incomeOther|unknown, direction: out|in|unknown, amount: Decimal?, currency: String?, merchant: String?, last4: String?, eventAt: Date, preauthSuspect: Bool, profileId?: String, ruleId?: String, confidence: high|medium|low }`
- `BankDraft` (voce della cassetta) = `ParseResult` + `id (UUID)`, `createdAt`, `sourceId`, `sourceLabel`, `channel`, `fingerprint`, `status: pending|confirmed|discarded|duplicateOf`,
  `linkedTransactionId?`, `duplicateCount`, `maskedText?` (solo `teach`, §13), `expiresAt`.
- `CardLink { sourceId, last4?, accountId (UUID), createdAt }` — `last4` vuoto = conto predefinito di quella sorgente.
- `UserRule { id, sourceId, anchorBefore: String, direction, kind, accountId?, category?, ignore: Bool, createdAt, hits }` (§13.2).
- `SourceHealth { sourceId, lastSeenAt, lastDraftAt, count7d }` (solo date e contatori).

### 6.3 Cassetta (archivio locale)
- **iOS**: `Application Support/BankInbox/bank-inbox-v1.json`; protezione file `.completeUntilFirstUserAuthentication` (serve scrivere a telefono
  bloccato; `.complete` lo impedirebbe); `isExcludedFromBackup = true`; accesso serializzato da un `actor BankInboxStore`; scrittura atomica
  (file temporaneo + rename). **Da verificare nello spike S-83s** che l'intent giri nel processo dell'app a telefono bloccato e possa scrivere.
- **Android**: `noBackupFilesDir/bank-inbox-v1.json`; escluso anche in `data_extraction_rules`/`backup_rules` se presenti; accesso da un `Mutex`
  in un singleton dell'applicazione (listener e UI sono nello stesso processo); scrittura atomica (`AtomicFile`).
- Formato: `{ "version": 1, "drafts": [...], "cardLinks": [...], "rules": [...], "health": [...], "recentFingerprints": [...] }`.
  Versione sconosciuta o file illeggibile → si rinomina in `.corrupt` (tenuto 1, sostituisce il precedente), si riparte vuoti e lo si dice una volta
  all'utente («La cassetta delle notifiche è stata azzerata»). Mai crash.
- Limiti: ≤ 300 bozze `pending`, ≤ 100 voci `teach`; oltre si scartano le più vecchie **non** pending-con-importo prima; voci `confirmed/discarded`
  tenute **35 giorni** (servono per i doppioni), `teach` **7 giorni**, `pending` **60 giorni** (poi avviso «scadute» e via).
- **Cancellazione**: «Cancella tutto» in Impostazioni; logout/cambio utente (S-89 §10) e «Elimina account»/«Cancella tutti i dati» svuotano la cassetta
  (aggancio con una riga nel punto di logout già esistente — zona da approvare, D4); spegnere la funzione chiede «Tenere o cancellare le bozze?».
- **Non** va nel backup v2/CSV/PDF e **non** va in sync. Se l'utente reinstalla, le bozze si perdono (accettato e scritto nella guida).

### 6.4 Impronta (fingerprint) per i doppioni interni
`fingerprint = SHA-256( channel‖sourceId‖direction‖amount in centesimi (stringa)‖currency‖last4‖merchantNormalizzato‖floor(eventAt / 10 min) )`, esadecimale.
Una seconda notifica con la stessa impronta (o con quella della finestra di 10 minuti precedente) **non crea** una voce: incrementa `duplicateCount`.
Copre: stessa notifica ricevuta due volte, notifica Android aggiornata con la stessa chiave, automazione che scatta due volte.

---

## 7. Estrazione dei campi (parser condiviso iOS/Android)

File: iOS `MoneyTracker/BankNotifications/Engine/` (`BankNotificationEngine.swift`, `NoiseFilter.swift`, `AmountParser.swift`, `FieldExtractor.swift`,
`ProfileMatcher.swift`, `MerchantNameCleaner.swift`, `Fingerprint.swift`, `TextNormalizer.swift`); Android `banknotif/engine/` stessi nomi `.kt`.
Funzioni **pure**: niente rete, niente database, niente orologio (l'ora entra come parametro), niente `Locale.current` (le regole sono fisse).

### 7.0 Normalizzazione del testo (prima di tutto)
1. Testo di lavoro = `title + "\n" + subtitle + "\n" + body`, tagliato a **2 000 caratteri** (oltre: si tronca; il resto non si guarda).
2. Spazi: NBSP (U+00A0), spazio stretto (U+202F, U+2009), tab → spazio; spazi multipli → uno solo («UniCredit  c/c» → «UniCredit c/c»).
3. Per i confronti di parole: minuscolo + senza accenti (`folding` iOS / `Normalizer` NFD senza diacritici Android). Gli importi si leggono dal testo
   con spazi già normalizzati ma con maiuscole e simboli originali.
4. Caratteri di controllo e invisibili (U+200B–U+200F, U+2060, U+FEFF) rimossi; cifre non ASCII (es. arabe, a tutta larghezza `１２`) **non** sono importi.

### 7.1 Filtro di scarto (`NoiseFilter`) — esito `drop`, nulla viene salvato
Si scarta se vale **almeno una**:
- **Codice**: parola chiave di codice (`codice`, `otp`, `password`, `pin`, `passcode`, `code`, `codice di sicurezza`, `codice di verifica`,
  `codice dispositivo`, `one-time`, `securecode`, `3d secure`, `3ds`) **e** un gruppo isolato di 4–8 cifre non attaccato a una valuta.
- **Approvazione/accesso**: `autorizza l'operazione`, `conferma l'operazione`, `approva`, `tocca per verificare`, `tap to verify`, `verify`,
  `conferma il pagamento`, `richiesta di autorizzazione` (solo se seguita da «conferma/approva/tocca»), `accesso`, `login`, `nuovo dispositivo`,
  `operazione sospetta`, `paga con postepay` (F7) — **anche se c'è un importo** (un 3DS contiene l'importo dell'acquisto non ancora fatto).
- **Rifiutata**: `rifiutat`, `negat`, `non autorizzat`, `declined`, `non andat` a buon fine, `fallit`, `annullat` **prima** dell'autorizzazione.
  (Eccezione: `storno/rimborso` → §8.4.)
- **Promemoria/futuro/riepilogo**: `promemoria`, `ti ricordiamo`, `verra addebitat`, `sara addebitat`, `in scadenza`, `scade`, `riepilogo`,
  `estratto conto disponibile`, `iocontrollo`, `cashback` senza altro importo, `offerta`, `promo`, `scopri`, `pagopa`/`send` (avvisi di pagamento da fare).
- Nessuna cifra nel testo **e** nessuna parola di movimento (§7.3) → `drop` silenzioso (notifiche di servizio).
Le liste stanno in `NoiseFilter` (codice) e sono coperte dai vettori; **le parole sono un'inferenza** (nessuna fonte le documenta, ricerca §4):
il corpus le correggerà. Ordine: il filtro viene **prima** di regole e profili; una regola utente non può riattivare un messaggio con codice.

### 7.2 Importi (`AmountParser`) — `Decimal`/`BigDecimal`, mai `Double`
**Candidati**: un numero **attaccato a una valuta** (spazio facoltativo), prima o dopo:
- valute riconosciute: `EUR`, `€`, `euro` (parola), `USD`, `$`, `US$`, `GBP`, `£`, `CHF`, `Fr.`; altri codici ISO di 3 lettere maiuscole **solo**
  se nell'elenco ISO incluso (tabella fissa) → valuta = quel codice;
- numero: `[+-−]?` cifre con separatori `.` `,` `'` `’` e spazi **interni ai gruppi di 3** («1 234,56»).
- In assenza di candidati con valuta: numero dopo un'ancora (`importo:`, `importo di`, `di`, `pari a`, `amount`, `spent`, `paid`) **solo** se il profilo
  o la regola lo dice; il generico **non** prende numeri senza valuta (evita ore «14.03», telefoni «800575757», CAP, codici).

**Lettura del numero** (deterministica):
1. Togli segno (`+`, `-`, `−` U+2212) e ricordalo; togli spazi/apostrofi interni **solo** se separano gruppi di 3 cifre.
2. Se ci sono **sia `.` sia `,`**: l'**ultimo** è il decimale, l'altro le migliaia; i gruppi delle migliaia devono essere di 3 cifre, altrimenti non valido.
3. Se c'è **un solo tipo** di separatore:
   - compare **una volta** ed è seguito da **1 o 2 cifre** → decimale («9,6» → 9.6; «10.00» → 10.00; «12,40» → 12.40);
   - compare una volta ed è seguito da **esattamente 3 cifre** → migliaia («1.234» → 1234; «1,234» → 1234);
   - compare **più volte** → migliaia, tutti i gruppi di 3 («1.234.567» → 1234567), altrimenti non valido;
   - seguito da 4+ cifre → non valido.
4. Nessun separatore → intero («10» → 10).
5. Valido solo se `0 < valore ≤ 1 000 000 000` (stesso tetto di `IntentAmount.isValid`) e al massimo 2 decimali; poi scala a 2 decimali (nessun arrotondamento:
   più di 2 decimali = non valido).
6. Valute senza decimali (JPY, KRW): regola 3 uguale; nessuna eccezione in v1 (sono comunque «da completare», §8.6).

**Scelta tra più candidati**:
- Escludi i candidati preceduti (entro 4 parole) da: `saldo`, `disponibil`, `residuo`, `plafond`, `limite`, `soglia`, `balance`, `available`, `cashback`,
  `commissione` (la commissione si ignora in v1, nota in bozza), `massimale`.
- Se restano candidati con **lo stesso valore** → uno (es. importo ripetuto nel titolo e nel corpo).
- Se restano **valori diversi**: con un profilo vale la posizione del profilo; senza → esito `teach` (non si indovina).
- Nessun candidato ma parole di movimento presenti → `incomplete` (es. Nexi «Pull», F4) se la sorgente è attiva, altrimenti `teach`.

### 7.3 Direzione e tipo
Parole (testo normalizzato §7.0; prima il titolo, poi il corpo; vince il primo che decide):
| Tipo | Direzione | Parole (it / en) |
|---|---|---|
| `transferIn` | in | `ricevuto un bonifico`, `bonifico ricevuto`, `bonifico in entrata`, `accredito`, `accreditat`, `a tuo favore`, `received`, `credited`, `money in` |
| `incomeOther` | in | `stipendio`, `pensione`, `hai ricevuto`, `ti ha inviato`, `ricarica ricevuta`, `you received`, `sent you` |
| `refund` | in | `storno`, `rimborso`, `rimborsat`, `refund`, `reversal`, `riaccredit` |
| `transferOut` | out | `ordine di bonifico`, `bonifico disposto`, `disposto`, `bonifico inviato`, `hai inviato`, `you sent`, `transfer sent` |
| `withdrawal` | out | `prelievo`, `prelevat`, `atm`, `bancomat` + importo, `withdrawal`, `cash` |
| `directDebit` | out | `addebito diretto`, `sdd`, `domiciliazione`, `direct debit` |
| `cardPayment` | out | `pagamento`, `pagato`, `acquisto`, `autorizzat`, `utilizzo carta`, `speso`, `spesa di`, `addebit`, `you spent`, `you paid`, `payment`, `purchase`, `card transaction` |
- Segno esplicito accanto all'importo: `+` → in, `-`/`−` → out (vale più delle parole).
- Parole di entrambe le direzioni senza segno → `unknown` (la bozza chiede «Entrata o uscita?»).
- Nessuna parola → `unknown` e tipo `unknown`.
- Profilo o regola: forzano tipo e direzione.

### 7.4 Ultime cifre, esercente
- **Ultime cifre** (`last4`): 3–4 cifre finali dopo `***`, `**`, `xx`, `XX`, `••`, `…`, `*`, `carta`, `card`, `c/c n.`, `conto`, `ending`,
  `terminante con`, `finale` (es. «Carta ***2813» → `2813`; «c/c n.xxNNNN» → ultime 4). Si salvano **al massimo 4 cifre**. Un numero di 12+ cifre
  (PAN, IBAN, numero conto intero) non si salva mai: si scarta e nel testo `teach` si maschera (§13.1).
- **Esercente/controparte**: testo dopo `presso`, `per:`, `per`, `da`, `a favore di`, `ben.`, `beneficiario`, `ordinante`, `at`, `to`, `from`, `with`
  (solo se segue l'importo o il tipo), fino al primo tra: data, ora, `.` seguito da spazio, `info`, `per info`, `il`, `alle`, fine riga; poi
  `MerchantNameCleaner` (regole del §5 di `.cantiere/progetto-banca.md`, copiate in un file nuovo: prefissi bancari, date, ore, carte mascherate, numeri ≥ 6 cifre,
  codici paese finali), poi maiuscole/minuscole «a parole» se tutto maiuscolo, massimo **60** caratteri.
- Nome del movimento: esercente pulito; se vuoto → testo fisso per tipo (`bank_name_card` «Pagamento con carta», `bank_name_transfer_in` «Bonifico ricevuto»,
  `bank_name_transfer_out` «Bonifico inviato», `bank_name_withdrawal` «Prelievo», `bank_name_generic` «Movimento») + « · » + `sourceLabel`.

### 7.5 Data
- Base: `postedAt` (data della notifica: `Notifica.Data` di Comandi — formato da verificare in S-83s; Android `sbn.postTime`).
- Se il testo contiene **data e ora** (`gg/mm/aa`, `gg/mm/aaaa`, `gg.mm.aa` con ora `hh:mm` o `hh.mm`, es. «30/11/26 , 14:08») e il risultato cade in
  `[postedAt − 3 giorni, postedAt + 5 minuti]` (fuso del telefono) → si usa quella. Solo ora («alle ore 14.03») → stessa data di `postedAt` con quell'ora,
  se entro `[postedAt − 12 h, postedAt + 5 min]`. Altrimenti `postedAt`.
- Mai date future oltre 5 minuti. Formati `mm/gg` (inglese USA) non si leggono (ambigui): vale `postedAt`.

### 7.6 Profili (`bank-profiles-v1.json`, dati inclusi nell'app)
```json
{ "version": 1, "profiles": [
  { "id": "unicredit.transfer_in.v1",
    "sources": { "iosAppNames": ["unicredit"], "androidPackages": ["com.unicredit"] },
    "match": { "titleContainsAll": ["bonifico istantaneo"], "bodyContainsAll": ["hai appena ricevuto"] },
    "kind": "transferIn", "direction": "in",
    "amount": { "after": "bonifico istantaneo di" },
    "samples": ["S83-UC-001"] },
  { "id": "unicredit.transfer_out.v1",
    "sources": { "iosAppNames": ["unicredit"], "androidPackages": ["com.unicredit"] },
    "match": { "titleContainsAll": ["ordine di bonifico"] },
    "kind": "transferOut", "direction": "out",
    "amount": { "after": "bonifico di" },
    "merchant": { "after": "ben.", "until": ["<date>"] },
    "last4": { "after": "c/c n." },
    "samples": ["S83-UC-002"] }
]}
```
- Ancore: confronto sul testo normalizzato (§7.0); `after` prende il primo candidato §7.2 dopo l'ancora; `until` accetta parole o i segnaposto `<date>`, `<time>`, `<eol>`.
- `sources`: il profilo vale **solo** per quelle sorgenti (un testo uguale da WhatsApp non lo attiva).
- `samples`: obbligatorio, ID dei campioni reali nei vettori (§16.2); un profilo senza campioni non passa i test (controllo automatico).
- Il package `com.unicredit` è da fonte terza (ricerca §5): **da verificare** sul dispositivo prima di includerlo (S-83b).
- Nome app iOS «UniCredit»: da verificare in S-83s (è ciò che Comandi passa nel campo App).

### 7.7 Tabella di casi (minimo; i vettori completi ≥ 120 in S-83a)
| # | Testo (estratto) | Importo | Dir. | Altro | Esito | Fonte |
|---|---|---|---|---|---|---|
| 1 | «…hai appena ricevuto un bonifico istantaneo di 10 EUR alle ore 14.03…» | 10.00 EUR | in | tipo `transferIn`, ora 14:03 | bozza | **reale** UniCredit |
| 2 | «UniCredit  c/c n.xx1234  bonifico  di  EUR 10.00  disposto … ben.  TRADE REPUBBLIC  30/11/26 , 14:08 …» | 10.00 EUR | out | last4 1234, «Trade Republic», 30/11/26 14:08 | bozza | **reale** UniCredit (cifre mascherate) |
| 3 | «Autorizzato utilizzo Carta ***2813 Importo: 9,6 EUR, per: PEPCO 220135 MONZA.» | 9.60 EUR | out | last4 2813, «Pepco Monza» (il codice 220135 si toglie; la città resta: accettato) | bozza | **reale** SMS Fineco (fonte terza) |
| 4 | «Pagamento di 1.234,56 € presso ESSELUNGA» | 1234.56 | out | | bozza | sintetico |
| 5 | «You spent €20.76 at Tesco» | 20.76 | out | | bozza | sintetico (forma da thread Tasker) |
| 6 | «Pagamento EUR 1,234.56» | 1234.56 | out | | bozza | sintetico |
| 7 | «Pagato 1.234 EUR» | 1234.00 | out | | bozza | sintetico |
| 8 | «Pagato 12,345 EUR» | 12345.00 | out | 3 cifre dopo la virgola = migliaia | bozza | sintetico |
| 9 | «Pagamento 10 EUR. Saldo disponibile 1.250,00 EUR» | 10.00 | out | saldo escluso | bozza | sintetico |
| 10 | «Il tuo codice OTP è 482913. Non condividerlo» | — | — | | **drop** (nulla salvato) | sintetico |
| 11 | «Conferma il pagamento di 49,90 € su AMAZON» | — | — | 3DS | **drop** | sintetico |
| 12 | «Tap to verify an online payment with your card» | — | — | | **drop** | testo da ricerca (Revolut) |
| 13 | «Pagamento rifiutato 25,00 €» | — | — | | **drop** | sintetico |
| 14 | «Ti ricordiamo che il 05/12 verrà addebitato 9,99 €» | — | — | | **drop** | sintetico |
| 15 | «Nuovo movimento sulla tua carta. Tocca per i dettagli» | — | out? | Nexi «Pull» | **incomplete** | sintetico (F4) |
| 16 | «Storno di 30,00 € da ZALANDO» | 30.00 | in | `refund` | bozza | sintetico |
| 17 | «Pagamento 9.99 USD a NETFLIX» | 9.99 USD | out | valuta ≠ EUR | **incomplete** (§8.6) | sintetico |
| 18 | «Pagamento 10,00 EUR e 12,00 EUR» (due valori, nessun profilo) | — | — | | **teach** | sintetico |
| 19 | «Prelievo ATM 50 EUR carta *1234» | 50.00 | out | `withdrawal`, last4 1234 | bozza | sintetico |
| 20 | «Pagato 0,00 €» | — | — | importo 0 | **teach** | sintetico |
| 21 | «Pagato 99999999999 EUR» | — | — | oltre il tetto | **teach** | sintetico |
| 22 | «Pagamento −12,40 €» | 12.40 | out | segno U+2212 | bozza | sintetico |
| 23 | «Pagamento 12,40 € » con NBSP tra 12,40 e € | 12.40 | out | | bozza | sintetico |
| 24 | «Pagamento 1 234,56 €» (spazio stretto) | 1234.56 | out | | bozza | sintetico |
| 25 | testo di 50 000 caratteri con 10 000 «€» | — | — | tempo < 50 ms, troncato a 2 000 | teach/drop | avversario |
I casi «sintetico» servono a provare il **parser**, **non** sono formati di banche reali e non diventano profili (§16.2).

---

## 8. Entrate/uscite, doppioni, preautorizzazioni, storni, Nexi

### 8.1 Entrate vs uscite
Regola §7.3. La bozza mostra sempre il segno con **parola e icona** (non solo colore): «Uscita» / «Entrata». Con direzione `unknown` il pulsante
«Conferma» è disattivato finché l'utente non sceglie. Le entrate dichiarate dalle banche sono poche (ricerca: Poste, Revolut, ING, Hype, Intesa/MPS;
UniCredit bonifico istantaneo verificato): la guida lo dice («le entrate arrivano solo da alcune banche»).

### 8.2 Doppioni tra sorgenti diverse (banca + Nexi + Wallet + SMS)
1. **Prevenzione (prima difesa)**: nella configurazione l'utente indica per ogni carta **una sola sorgente**. La guida consiglia: app della banca;
   Wallet solo se la banca non notifica le spese con carta; Nexi Pay solo se è l'unica (F4). Android: si scelgono le app; se l'utente sceglie
   sia la banca sia Nexi Pay o Google Wallet compare l'avviso «potresti ricevere la stessa spesa due volte».
2. **Rilevamento in cassetta** (passo 7 §6.1): due bozze `pending` di **sorgenti diverse**, stessa direzione, **stesso importo al centesimo** e stessa valuta,
   `eventAt` entro **30 minuti** (entro **6 ore** se una delle due è Wallet, F9) e, se entrambe hanno `last4`, uguale → la seconda diventa
   «Possibile doppione di …» (riga collegata). Azioni: «È lo stesso» (scarta la seconda, `duplicateOf`) / «Sono due spese» (diventa bozza normale).
3. **Mai fusione automatica** (N12).

### 8.3 Doppioni con movimenti già nel database (manuali, ricorrenti, o arrivati da un altro dispositivo via sync)
All'apertura (passo 7), per ogni bozza `pending` si cercano `Transaction` con: stessa direzione (`type`), `amount` uguale al centesimo, non trasferimento,
`date` nel giorno di `eventAt` ± **2 giorni** (movimenti pianificati `isDone = false`: ± **7 giorni**), conto uguale se la bozza ha già un conto; massimo 3
candidati ordinati per distanza in giorni, poi somiglianza del nome (token in comune dopo `MerchantNameCleaner`).
- Con candidati: la bozza mostra «Forse l'hai già registrato: <nome, data>». Azioni: **«È questo»** → nessun movimento nuovo; se il candidato era
  pianificato (`isDone = false`) si propone «Segna come fatto» (unica modifica a un movimento esistente, su tocco esplicito); la bozza passa
  `confirmed` con `linkedTransactionId` = candidato. **«È un altro»** → si conferma normalmente.
- **Più dispositivi**: la cassetta non si sincronizza; se la stessa notifica arriva su iPhone e iPad (o due telefoni), il secondo dispositivo, dopo la sync,
  trova il movimento confermato sul primo come candidato di questo paragrafo. **Chiave di deduplica tra dispositivi** = (direzione, importo in centesimi,
  giorno ± 2, conto): non serve un campo nuovo nel modello.
- Movimento creato da una bozza e poi **cancellato** dall'utente: la bozza resta `confirmed` 35 giorni → la stessa notifica rinviata non ricrea nulla (impronta).

### 8.4 Preautorizzazioni e storni
- **Sospetta preautorizzazione** (`preauthSuspect = true`): tipo `cardPayment` **e** (esercente contiene una parola dell'elenco fisso `eni`, `q8`, `tamoil`,
  `esso`, `ip `, `agip`, `carburant`, `distribut`, `self`, `hotel`, `albergo`, `autonoleggio`, `rent`, `hertz`, `avis`, `europcar`, `noleggio` **oppure** testo con
  `preautorizz`, `pre-autorizz`, `blocco`, `bloccat`, `hold`, `pending`). Elenco = **inferenza** (ricerca §4: benzina 100 €, hotel, noleggi).
  La bozza mostra «L'importo potrebbe non essere quello finale: controllalo» e il campo importo già in modifica. Nessun calcolo automatico.
- **Aggiornamento dell'importo** (es. Revolut «Payment updated», **non verificato** in italiano): se arriva una notifica con parole `aggiornat`, `updated`,
  `importo definitivo`, `final amount` dalla **stessa sorgente**, stesso esercente pulito, entro 72 ore da una bozza o movimento confermato con importo diverso →
  - bozza ancora `pending`: si **aggiorna** l'importo (resta una sola bozza, con nota «importo aggiornato da X a Y»);
  - già confermata: nuova voce «Aggiorna importo di <movimento> da X a Y?» con «Aggiorna» (modifica solo `amount` del movimento collegato) / «Ignora».
- **Storno/rimborso** (tipo `refund`): bozza **entrata** con nome «Storno · <esercente>» e categoria del movimento d'origine se trovato (stesso esercente
  pulito, importo ≥ storno, ultimi 60 giorni), altrimenti regole §9.1. Mai cancellare il movimento originale da soli.
- **Rilascio della preautorizzazione senza addebito**: nessuna banca lo notifica (ricerca §4) → resta compito dell'utente (bozza scartabile; guida).

### 8.5 Nexi «Pull» e notifiche senza importo
Se la sorgente è attiva e il testo ha parole di movimento ma nessun importo → voce **«Da completare»**: nome «Movimento · Nexi Pay», data della notifica,
campo importo vuoto, conto da `CardLink` se c'è. Non pesa su nessun totale finché non viene confermata con un importo. Se in 7 giorni la stessa sorgente
produce solo «da completare», la cassetta mostra una volta il consiglio «Nexi Pay non mostra l'importo nella notifica: usa l'app della tua banca come
sorgente» (testo §15). **Da verificare subito con una notifica vera** (S-83q1, priorità 2 della ricerca).

### 8.6 Valute diverse dall'euro
Importo con valuta ≠ valuta dell'app → voce «Da completare» con «9,99 USD: inserisci l'importo addebitato in euro». Niente conversione (S-81 dopo il lancio).
Le neobanche spesso mostrano già l'importo in EUR (ricerca: N26, bunq): in quel caso è una bozza normale.

---

## 9. Categoria, conto, conferma

### 9.1 Categoria proposta (prima risposta valida vince; sempre una categoria **esistente** dell'utente)
1. **Regola dell'utente** con categoria (§13.2).
2. **Storico**: `LastUsedCategory.suggest(for: nomePulito, history:, availableCategories:)` (funzione esistente, solo chiamata).
3. **Parole chiave**: `KeywordCategoryClassifier.classify(nomePulito)` se ≠ «Altro» (iOS); Android `ClassifierProvider.classify`.
4. Per tipo: `withdrawal` → «Contanti» se esiste, altrimenti «Altro»; entrate → `IntentCategoryMenu.incomeFallback(categories:)` (iOS) / equivalente Android;
   `transferIn/Out` senza esercente → «Altro» (l'utente decide; **non** si marca come giroconto in v1).
5. «Altro». Icona = quella della categoria dell'utente (`Category.icon`), altrimenti `DS.categoryIcon(for:)`.
La categoria si calcola **all'apertura dell'app** (passo 7), non nell'intent (che non legge il database).

### 9.2 Abbinamento al conto
- `CardLink` (sourceId + last4) → conto. Se la bozza ha `last4` e non c'è collegamento: la bozza chiede «Su quale conto è la carta ••2813?» (elenco conti
  attivi) con «Ricorda per le prossime» acceso → crea il `CardLink`.
- Senza `last4`: `CardLink` della sola sorgente (conto predefinito di quella banca), altrimenti la domanda «Su quale conto?» con lo stesso «Ricorda».
- Conto archiviato o cancellato → collegamento ignorato, si richiede. Mai il «primo conto» in silenzio (diverso da `AddMovementIntent`).

### 9.3 Conferma dell'utente (scelta: **bozze da confermare**, N2)
| Opzione | Pro | Contro |
|---|---|---|
| Registrazione automatica | Zero tocchi | Preautorizzazioni con importo sbagliato, doppioni, notifiche false finiscono nei saldi e nel budget; a sola lettura (S-92) non si può scrivere; errore silenzioso = fiducia persa |
| **Bozze da confermare (scelta)** | Errori fermati con un tocco; l'utente impara a fidarsi; compatibile con S-92 | Un tocco per movimento (ridotto da «Conferma tutti») |
| Automatica solo per profili «alta fiducia» | Meno tocchi sui casi noti | Oggi i profili verificati sono 2: vantaggio minimo; si valuta in v2 con dati veri |

**Conferma**: crea `Transaction(name:, amount: Decimal esatto, type:, category:, categoryIcon:, date: eventAt, isDone: true, notes: "", account:)`
(iOS, nel `ModelContext` principale; `AccountBalanceCache.shared.invalidateAll()`; `SyncService.shared.markTransactionDirty(id)` — chiamate, non modifiche).
Android: la funzione di inserimento esistente usata dal modulo di aggiunta (da individuare in `TransactionOps`/`Repository`, **con importo esatto**;
se esiste solo la versione `Double` di `QuickAddOps`, si chiama il livello sotto: l'impresa lo scrive nel commit) + segna per la sync come fa l'aggiunta manuale.
**Note**: vuote (niente testo bancario nel movimento: finirebbe in sync).
**«Conferma tutti»**: conferma solo le bozze complete (importo, direzione, conto), senza avvisi di doppione aperti; le altre restano. Chiede conferma
con il numero («Registrare 6 movimenti per 143,20 €?»).
**Modifica**: apre il modulo di aggiunta esistente precompilato? **No** (zona viste esistente, rischio); la bozza ha un suo piccolo editor (nome, importo,
entrata/uscita, data, conto, categoria) nella cartella nuova.

---

## 10. iOS: Comandi, App Intent, Wallet, Messaggi

### 10.1 Cosa Apple permette (e cosa no)
- L'app **non può creare** l'automazione: la crea l'utente in Comandi (prova di Matteo 2026-11-30). Si può solo guidarlo e offrire l'azione.
- Trigger «Quando ricevo una notifica da <app>» (iOS 27): con «Automazione» acceso parte **da solo, senza conferma, anche a telefono bloccato**
  (prova di Matteo); scatta per **ogni** notifica di quell'app (→ filtro di scarto); variabile «Notifica» con Titolo, Sottotitolo, Corpo, App, Data, Mittente…
- Perde eventi (F8) → indicatore di salute (§10.5) e nessuna promessa.
- Ipotesi **non verificate** da provare in S-83s: «Riassumi notifiche» di Apple Intelligence altera il testo passato? Full immersion/Focus blocca il trigger?

### 10.2 Azione «Registra da notifica» (`MoneyTracker/BankNotifications/Intents/RegisterFromNotificationIntent.swift`)
- `AppIntent`, `openAppWhenRun = false`, `authenticationPolicy = .alwaysAllowed` (deve girare a telefono bloccato; scrive solo nella cassetta, mai nel
  database: nessun dato esistente esposto né modificato a telefono bloccato).
- Parametri (tutti `String`, così Comandi converte qualunque variabile in testo): **`Testo`** (obbligatorio: la guida fa trascinare la variabile
  «Notifica»), `Titolo` (facoltativo), `App` (facoltativo: «Notifica › App»), `Data` (facoltativo; se vuoto = ora attuale).
  Da verificare in S-83s: come Comandi converte «Notifica» intera in testo (solo corpo? titolo + corpo?). Se la conversione è povera, la guida usa
  tre campi separati (Corpo, Titolo, App). Nessun parametro `Double`.
- Esecuzione: costruisce `NotificationEnvelope(channel: .iosNotification)` → passi 1–6 §6.1 → **nessun dialogo** (`.result()` senza testo), nessuna
  rete, nessuna lettura del database. Tempo massimo atteso < 200 ms; mai `throw` verso Comandi (un errore farebbe comparire un avviso all'utente a ogni
  notifica): gli errori si contano in `SourceHealth` e si mostrano in app.
- Interruttore della funzione spento → l'azione ritorna subito senza leggere il testo.
- Testi dell'azione (titolo, descrizione, parametri) localizzati 7 lingue (§15).

### 10.3 Azione «Registra pagamento Wallet» (`RegisterWalletTransactionIntent.swift`)
- Per l'automazione «Wallet» (ex «Transazione»): parametri `Importo` (String), `Esercente` (String), `Carta` (String), `Nome` (String, facoltativo).
  I campi sono già separati (ricerca §3): `Importo` passa da `AmountParser` (§7.2), `Carta` → `sourceLabel` e `last4` se contiene cifre finali.
- Channel `.iosWallet`, `sourceId = "wallet"`. Scatta anche su pagamenti **rifiutati** e con esercente vuoto/importo 0 (F9): importo 0 → scarto; esercente
  vuoto → nome «Apple Pay · <carta>». Sempre bozza.
- Disponibile anche su iOS 26.5 (l'automazione Wallet esiste da prima di iOS 27): è l'unica via per chi non ha iOS 27.

### 10.4 Automazione Messaggi (SMS della banca)
Comandi ha l'automazione «Messaggio» (mittente / contiene). La guida la propone **solo** per banche che avvisano via SMS (Fineco SMS, carte all'estero
Nexi/Mediolanum, ricerca §3): stessa azione «Registra da notifica» con `Testo` = «Contenuto del messaggio», `App` = «SMS <banca>».
Da verificare in S-83s: che l'automazione Messaggio parta **senza conferma** su iOS 27. **Rischio**: chiunque può mandare un SMS col nome della banca
(F12) → il mittente si filtra nel trigger (numero/nome della banca) e la bozza mostra sempre «da SMS: controlla».

### 10.5 Guida passo passo in app (iOS)
Schermata «Collega le notifiche della banca» (§15): 1) scegli la banca dall'elenco (o «Altra»); 2) per quella banca: come attivare le notifiche e
abbassare la soglia (testi solo dove la ricerca ha il percorso: Intesa, Isybank, BPER Card, MPS, Poste, Mediobanca Premier, Sella, Banco BPM; altrove
«nelle impostazioni dell'app della banca»); 3) pulsante **«Apri Comandi»** (`shortcuts://`) + 6 passi illustrati: Automazione → «+» → «Notifica» →
scegli l'app → «Esegui subito» (interruttore Automazione acceso, Avvisa spento) → azione «Registra da notifica» di Bucktrail → nel campo Testo la
variabile «Notifica»; 4) **«Prova adesso»**: istruzioni per farsi mandare una notifica (es. un bonifico istantaneo di 1 € a sé stessi, o una spesa) e
schermata che aspetta la prima voce di quella sorgente («Ricevuta! 1,00 € da UniCredit») — se dopo 10 minuti nulla: «Non è arrivato niente:
controlla i passi 3–6».
**Indicatore di salute**: per ogni sorgente «Ultima notifica: 2 ore fa». Se una sorgente attiva tace da **7 giorni** → banner nella cassetta «Da UniCredit
non arriva nulla da 7 giorni: controlla l'automazione» (non distingue «nessuna spesa» da «automazione rotta»: il testo lo dice).
Screenshot della guida: fatti su iOS 27 da Matteo o dall'impresa sul simulatore (S-83e); nessuna immagine Apple protetta.

### 10.6 Riconciliazione (F8)
Nessun automatismo nuovo in v1: la guida dice che alcune notifiche possono mancare e suggerisce di confrontare una volta al mese con l'estratto conto,
usando l'**import CSV già presente** (feature-import) se l'utente lo vuole. Il confronto doppioni §8.3 vale anche per i movimenti importati (sono
`Transaction` normali). Una riconciliazione dedicata è fuori da v1.

---

## 11. Android: NotificationListenerService

### 11.1 Componenti (`com.bucktrail.android.banknotif`)
- `BankNotificationListener : NotificationListenerService` nel manifest:
  `android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"`, `android:exported="true"`, intent-filter
  `android.service.notification.NotificationListenerService`, `android:label` localizzato. **Nessun** altro permesso nuovo (niente `QUERY_ALL_PACKAGES`,
  niente SMS, niente servizio in primo piano, niente accessibilità).
- `onNotificationPosted(sbn)`: 1) funzione spenta → return; 2) `sbn.packageName` **non** nell'elenco scelto → return **senza leggere gli extras**
  (unica cosa annotata in memoria: il nome del pacchetto, per l'elenco «app che ti hanno mandato notifiche», §11.3); 3) salta `FLAG_GROUP_SUMMARY`,
  `FLAG_ONGOING_EVENT`, il proprio pacchetto; 4) testo = `EXTRA_TITLE`, `EXTRA_SUB_TEXT`, `EXTRA_BIG_TEXT` se presente altrimenti `EXTRA_TEXT`
  (`EXTRA_TEXT_LINES` uniti a capo); 5) impronta di consegna `(sbn.key, hash del testo)` ricordata 24 h → la stessa notifica aggiornata non si rielabora;
  6) passi 1–6 §6.1 su `Dispatchers.Default` in uno scope del servizio (annullato in `onListenerDisconnected`/`onDestroy`).
- Nessuna lettura di Room nel listener (come iOS).

### 11.2 Permesso e avviso evidente (policy «User Data» di Google Play)
1. Schermata **avviso evidente** in app, **prima** di aprire le impostazioni di sistema (testo §15, approvato da Matteo): cosa legge (solo le notifiche
   delle app scelte), cosa ne fa (estrae importo ecc. sul telefono), cosa **non** fa (non invia il testo, non legge le altre app, non legge SMS),
   pulsanti «Continua» / «Non ora». Nessun permesso chiesto senza questo passo.
2. «Continua» → `Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS` con il `ComponentName` (Android 11+), ripiego
   `ACTION_NOTIFICATION_LISTENER_SETTINGS`.
3. Al ritorno: `NotificationManagerCompat.getEnabledListenerPackages(context)` contiene il pacchetto? Sì → scelta delle app; no → stato «non attivo» con
   «Riprova». Nessuna insistenza (policy: rispettare il rifiuto).
4. **Installazioni fuori da Play** (tester con APK, Android 13+): il sistema blocca il listener («impostazioni con restrizioni», F11) → schermata con i passi
   «Info app → ⋮ → Consenti impostazioni con restrizioni». Per gli utenti Play non serve.
5. Spegnere la funzione in app → `requestUnbind()` e invito a togliere il permesso dalle impostazioni (link diretto).

### 11.3 Scelta delle app (filtro per pacchetto)
- Elenco 1 «Banche riconosciute installate»: pacchetti noti in `bank-profiles-v1.json` + elenco fisso di pacchetti bancari (solo quelli **verificati** su un
  dispositivo, S-83b), dichiarati in `<queries><package android:name="…"/></queries>` del manifest per poterli vedere senza `QUERY_ALL_PACKAGES`.
- Elenco 2 «Altre app che ti hanno mandato notifiche negli ultimi 7 giorni»: solo nome del pacchetto + etichetta, **raccolti in memoria/file senza contenuto**
  mentre il listener è attivo (si svuota dopo 7 giorni). Serve per banche non in elenco. Le app di messaggistica/email/social (elenco fisso:
  WhatsApp, Telegram, Messaggi Google, Signal, Gmail, Outlook, Instagram, Facebook, Messenger, TikTok…) sono **nascoste** dall'elenco 2 (F12, §12.3).
- Google Wallet (pacchetto da verificare: Play services o app Wallet, ricerca §3) selezionabile come sorgente con l'avviso doppioni §8.2.

### 11.4 Batteria e chiusure dei produttori
- Il listener lo tiene vivo il sistema (nessun servizio in primo piano). Alcuni produttori (Xiaomi, Huawei, Oppo, Samsung «app in sospensione») possono
  scollegarlo: **non verificato** per i modelli attuali → guida generica: «Escludi Bucktrail dall'ottimizzazione batteria» con
  `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS` (solo apertura della pagina, **non** `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, che Play limita).
- All'apertura dell'app: se permesso concesso ma listener non connesso da > 1 ora → `NotificationListenerService.requestRebind(component)`.
- Indicatore di salute uguale a iOS (§10.5).

### 11.5 Revisione Google Play (cosa dichiarare; lo fa Matteo in S-83q3)
- **Data safety**: il testo delle notifiche è elaborato **solo sul dispositivo** (non «raccolto» secondo la definizione Play di dati trasmessi fuori dal
  dispositivo — **da verificare** in S-83v); i movimenti confermati vanno in sync come oggi (già dichiarati come informazioni finanziarie se la sync lo è).
- **Financial features declaration**: aggiornare indicando gestione delle finanze personali (opzione esatta **non verificata**: S-83v).
- **Note per la revisione** (App access): come attivare la funzione e perché serve il listener (testo §15 «note revisori»), video breve se richiesto.
- Policy «Accessibility API»: **non** usata (nessun servizio di accessibilità).

---

## 12. Privacy e sicurezza

### 12.1 Cosa si salva (e cosa mai)
| Dato | Dove | Quanto | Sync / backup / export |
|---|---|---|---|
| Testo di una notifica **capita** | solo memoria, durante l'elaborazione | 0 (si butta subito) | mai |
| Testo di una notifica **non capita** (`teach`) | cassetta, mascherato (§13.1) | 7 giorni o finché l'utente la risolve | mai |
| OTP / 3DS / accessi / rifiutate | da nessuna parte | 0 | mai |
| Campi estratti della bozza (importo, direzione, esercente, data, ultime 4 cifre, sorgente) | cassetta | 60 giorni pending, 35 dopo la decisione | mai |
| Collegamenti carta → conto (ultime 4 cifre + id conto) e regole utente (ancore di testo) | cassetta | finché l'utente non li cancella | mai |
| Movimento confermato | database principale | come ogni movimento | **sì**, come ogni movimento (note vuote) |
| Log | nessun testo, nessun importo; solo contatori («3 bozze, 1 scartata») | — | — |
Niente analisi, niente crash report col testo, niente `print`/`Log.d` del testo (anche in DEBUG: il collaudatore lo cerca con `grep`).
Con **Protezione avanzata (E2E)** il movimento confermato si cifra come ogni altro (nessun cambio).

### 12.2 Modello di minaccia
| Minaccia | Difesa |
|---|---|
| Notifica falsa da un'altra app (WhatsApp, SMS truffa) che inietta un movimento | Android: filtro per **pacchetto** dal sistema; iOS: automazione legata all'app scelta dall'utente; profili validi solo per le loro sorgenti; app di messaggistica rifiutate (§12.3); **sempre bozza**; esercente/sorgente mostrati in chiaro |
| Una banca vera manda un phishing «hai ricevuto 500 €» dentro la sua app | Improbabile; comunque solo bozza |
| Un'altra app o un comando rapido condiviso chiama «Registra da notifica» in massa | Solo comandi installati dall'utente possono chiamarla; limiti §12.4; solo bozze, cancellabili in blocco |
| Testo enorme o costruito per bloccare il parser (ReDoS) | Taglio a 2 000 caratteri; parser a scansione lineare (nessuna regex con quantificatori annidati); fuzz con tempo massimo (§16.3) |
| Furto di codici OTP tramite la nostra cassetta | Filtro §7.1 **prima** del salvataggio; Android 15 li nasconde già (F10); test avversari |
| Lettura della cassetta da un altro processo | Sandbox dell'app; protezione file iOS; `noBackupFilesDir` Android; fuori dai backup |
| Telefono rubato e sbloccato | Come il resto dell'app (blocco Face ID esistente protegge anche la cassetta: le viste sono dentro l'app) |
| Fuga del testo verso il server | Il motore non ha rete; nessun campo testuale nuovo in `Transaction`; note vuote; test che verifica che nessuna chiamata di rete parte dalla cartella `BankNotifications`/`banknotif` |

### 12.3 Fonti rifiutate
Elenco fisso di app di messaggistica/email/social (nomi iOS e pacchetti Android): «Registra da notifica» con `App` in elenco → scarto + una volta l'avviso in
app «Hai collegato <WhatsApp>: Bucktrail legge solo le app delle banche». Su Android non sono selezionabili. **Eccezione**: canale `iosMessage` (SMS) solo
se l'utente l'ha scelto nella guida (§10.4), sempre marcato «da SMS».

### 12.4 Limiti contro l'inondazione
Per sorgente: massimo **30** voci nuove all'ora e **200** al giorno; oltre si contano e basta («Troppe notifiche da X: ne abbiamo ignorate 57»).
Cassetta: limiti §6.3. Testo: 2 000 caratteri.

---

## 13. Messaggi non riconosciuti e apprendimento

### 13.1 Cassetta «Da insegnare»
- Entra un messaggio della sorgente attiva che **non** è scarto (§7.1) ma non dà una bozza (nessun importo con valuta, importi ambigui, importo non valido).
- Testo salvato **mascherato**: ogni sequenza di **6 o più cifre** (anche separate da spazi/trattini: IBAN, carte, telefoni, riferimenti) → `••••` + ultime 2;
  e-mail → `•••@•••`; nient'altro (gli importi restano, servono per insegnare). 7 giorni, poi via.
- Azioni: **«Crea movimento»** (editor della bozza con i numeri trovati come scelte rapide) · **«Insegna»** (§13.2) · **«Ignora messaggi come questo»**
  (regola `ignore`) · **«Elimina»** · **«Copia testo anonimizzato»** (foglio di condivisione del sistema: l'utente decide se mandarlo al supporto; nessun
  invio automatico).

### 13.2 «Insegna» (regole dell'utente, senza regex)
1. L'utente tocca il numero che è l'importo (chip con tutti i candidati §7.2, anche senza valuta).
2. Sceglie Entrata/Uscita, facoltativi conto e categoria.
3. Bucktrail salva `UserRule { sourceId, anchorBefore = le ultime 1–3 parole (normalizzate) prima dell'importo, direction, kind, accountId?, category? }`.
   Mostra l'anteprima «Prossima volta: “… bonifico di **10,00**” → Uscita su Conto UniCredit».
4. Applicazione: stessa `sourceId` **e** ancora presente → importo = primo candidato dopo l'ancora; direzione/conto/categoria dalla regola. Precedenza §4.
5. Elenco regole in Impostazioni con contatore d'uso, modifica, eliminazione. Massimo 100 regole.
Regole utente = dati locali, non sincronizzati (v1). Una regola non può sbloccare un messaggio scartato dal filtro §7.1.

### 13.3 «Incolla notifica»
Pulsante nella cassetta: incolla dagli appunti (richiesta esplicita, `UIPasteboard`/`ClipboardManager` solo al tocco) → canale `paste`, `sourceId = "paste"`,
stesso motore. Serve per SMS su Android, notifiche perse, prove. Le bozze da incolla sono marcate «incollata».

---

## 14. Legame con S-92, S-89 e il modello economico

- **S-92 (4,99 € una tantum): S-83 è incluso** (N13). Motivi: zero costi continui (tutto sul telefono, nessun server, nessun fornitore); è il vantaggio
  concreto contro «basta Excel» senza tradire «senza abbonamento»; il PSD2 a pagamento resta un eventuale abbonamento separato (`banca-modello-economico.md`,
  S-92 §15). Durante i 7 giorni di prova funziona tutto.
- **Sola lettura dopo la prova** (S-92 §7): la cassetta **continua a raccogliere** bozze (non sono dati dell'utente nel database, solo il file locale) ma
  **«Conferma»/«Conferma tutti»/«Crea movimento»/«Segna come fatto»/«Aggiorna importo»** passano dal blocco di S-92 (`.requiresFullAccess` iOS,
  `guardWrite` Android) → paywall «Hai N movimenti pronti da registrare». Dopo l'acquisto si confermano senza perdite (limiti §6.3: le pending durano 60 giorni).
  Nessuna notifica giornaliera (N14): il numero sta nel banner Home. Questo **chiude la domanda aperta in S-92 §15**.
  Gli intent S-83 **non** hanno bisogno del blocco (scrivono solo la cassetta). Il censimento dei punti di scrittura S-92d/g va **esteso** ai pulsanti S-83.
- **S-89 (login)**: nessuna dipendenza. Logout/cambio utente/elimina account svuotano la cassetta (§6.3), aggancio nel punto già toccato da S-89 §10.
- **Sync**: nessun cambio (movimenti normali).
- **Ordine**: S-83 dopo la riunione di S-92 (usa il blocco), ma motore puro e corpus possono partire prima (§17).

---

## 15. Schermate, testi, accessibilità

### 15.1 Struttura (stile «Sentiero», stessi componenti delle righe vicine; colori `[?]` Matteo in S-83c dopo il mockup S-83m)
| Schermata | Dove | Contenuto |
|---|---|---|
| **Banner Home** | iOS `DashboardView` (una riga, come gli avvisi esistenti) / Android `HomeScreen` | «5 movimenti dalla banca da confermare» → cassetta. Nascosto a 0 |
| **Cassetta** | `BankNotifications/Views/BankInboxView.swift` / `banknotif/ui/BankInboxScreen.kt` | Segmenti «Da confermare (n)» · «Da completare (n)» · «Da insegnare (n)»; righe: icona categoria, nome, sorgente + «••2813», data, importo con segno e parola; badge «Possibile doppione», «Importo da controllare», «da SMS», «incollata»; pulsanti in testa: «Conferma tutti», «Incolla notifica»; banner di salute §10.5 |
| **Dettaglio/editor bozza** | `BankDraftEditor` | nome, importo, Entrata/Uscita, data, conto (con «Ricorda per ••2813»), categoria; azioni Conferma · Scarta · «È lo stesso di…»; per «Da insegnare»: testo mascherato + Insegna |
| **Configurazione** | Impostazioni → nuova sezione **«Movimenti dalla banca»** | interruttore; iOS «Collega una banca» (guida §10.5), «Automazione Wallet», «SMS della banca»; Android avviso evidente → permesso → scelta app; sorgenti con salute; carte↔conti; regole imparate; «Cancella tutto» |
| **Guida** | `BankSetupGuideView` / `BankSetupGuideScreen` | passi §10.5 / §11.2–11.4, elenco banche con note (soglie, Nexi, entrate sì/no) |
Android: aggiornare `android-parita.md` con le righe nuove.

### 15.2 Testi (chiavi `bank_notif_*` uguali su iOS e Android, 7 lingue: it, en, de, es, fr, ja, zh-Hans)
Li scrive il **redattore** (S-83h), li approva Matteo (APPROVAZIONI). Elenco minimo: titoli e descrizioni delle 2 azioni Comandi e dei parametri; cassetta
e segmenti; badge; editor; «Conferma tutti» con plurali (`.stringsdict` / `plurals`); guida iOS (6 passi) e Android (avviso evidente, permesso,
restrizioni APK, batteria); note per banca (solo fatti della ricerca, con «potrebbe»: niente promesse); avvisi (Nexi Pull, valuta, preautorizzazione,
doppione, fonte rifiutata, salute, inondazione, cassetta azzerata); paywall S-92 contesto «movimenti pronti»; nomi fissi §7.4; testo privacy del sito
(it/en, §12.1 in parole semplici) e **note per i revisori** Apple/Google (en). Le parole chiave del parser (§7.1, §7.3) **non** sono testi dell'interfaccia
e non si traducono: coprono italiano e inglese (le notifiche bancarie italiane).
Tono: «ti aiuta a non dimenticare le spese», mai «registra tutto in automatico».

### 15.3 Accessibilità
- Importi letti da VoiceOver/TalkBack come «uscita, 12 euro e 40, Pepco, carta che termina con 2813» (etichetta composta, non lettura carattere per carattere).
- Entrata/uscita mai solo col colore (parola + segno + icona). Badge con testo, non solo icona.
- Azioni a scorrimento sempre anche come pulsanti nel dettaglio (`accessibilityActions` / `customActions`).
- Dynamic Type fino a AX-XL / font 200 %: nessun taglio negli importi (la riga va a capo); prova in tedesco (testi lunghi).
- Bersagli ≥ 44 pt / 48 dp; contrasto AA nei due temi; nessun `preferredColorScheme`, solo colori adattivi.
- La guida non dipende dalle immagini: ogni passo ha il testo completo.

---

## 16. Test, corpus, collaudo

### 16.1 Automatici
- **Motore** (iOS `MoneyTrackerTests/BankNotifications/*`, Android `app/src/test/.../banknotif/*`): vettori JSON condivisi
  `bank-notification-vectors-v1.json` (copia **identica** in `MoneyTrackerTests/Fixtures/` e `app/src/test/resources/`; un test confronta l'hash SHA-256 dei due
  file con quello scritto in `vectors.sha256`). Formato di un caso:
  `{ "id", "origin": "real|synthetic|adversarial", "sampleId?", "envelope": {channel, sourceId, title, subtitle, body, postedAt}, "now", "rules?": [], "expected": {outcome, kind, direction, amount ("12.40" stringa), currency, last4, merchant, eventAt, preauthSuspect, profileId} }`.
  Minimo **120 casi**: tutti quelli §7.7, ogni ramo §7.1–§7.5, ogni regola §8.2–§8.6, ogni campione reale del corpus, 20 avversari.
- **Profili**: test che ogni profilo ha ≥ 1 `samples` presente nei vettori con `origin = real`; test che un testo del profilo arrivato da una sorgente
  diversa **non** attiva il profilo.
- **Cassetta**: scrittura atomica, file corrotto → `.corrupt` + ripartenza, limiti, scadenze, impronta 10 minuti, cancellazione al logout.
- **Doppioni** §8.2/§8.3 con orari a cavallo dei limiti (29:59 / 30:01 minuti; 2 giorni; Wallet 6 h).
- **Conferma**: il movimento creato ha `amount` `Decimal` esatto (es. «0,10» → 0.10, non 0.1000000001), note vuote, data = `eventAt`, conto giusto; sola lettura S-92
  → nessuna scrittura (conteggio movimenti invariato).
- **iOS intent**: test unitario di `perform()` con cassetta finta (niente database aperto); a funzione spenta non legge il testo.
- **Android listener**: test Robolectric/unità con `StatusBarNotification` finte: pacchetto non scelto → extras non letti (mock che fallisce se letti);
  riepiloghi di gruppo ignorati; stessa chiave aggiornata → una voce.
- **Rete**: test statico (script in `.cantiere/strumenti/` o test) che fallisce se nei file `BankNotifications/` o `banknotif/` compaiono `URLSession`,
  `URLRequest`, `OkHttp`, `HttpURLConnection`, `Supabase`, `print(`/`Log.` con variabili di testo.

### 16.2 Corpus reale (la parte che conta)
- **Raccolta**: Matteo (S-83q1, automazione che scrive in una Nota), familiari/amici (S-83q2, screenshot o testo copiato), tester (funzione «Copia testo
  anonimizzato», §13.1).
- **Grezzo** (con dati personali): **solo** nel magazzino Drive `02_RISORSE/lavorate/s83-corpus-grezzo/` (mai in git, mai in `.cantiere/`).
- **Anonimizzazione** (S-83b, prima di entrare in git): nomi di persona → `MARIO ROSSI` (stessa lunghezza non richiesta); ultime cifre → cifre diverse con
  la stessa quantità (`2813` → `1234`, `xxNNNN` resta così); numeri di conto/IBAN/telefoni personali → zeri con la stessa forma; importi ed esercenti
  commerciali **restano** (servono); numeri verdi pubblici della banca restano. Ogni campione: `sampleId` (`S83-<BANCA>-NNN`), banca, app/pacchetto, versione
  app se nota, lingua del telefono, data, tipo di evento, canale (push/SMS/Wallet), testo letterale anonimizzato (titolo, corpo).
- **File**: `MoneyTrackerTests/Fixtures/bank-notification-corpus-v1.json` (stesso schema dei vettori, `origin = real`) + copia Android.
- **Regola**: un profilo nuovo (§7.6) entra solo con i suoi campioni; ogni campione nuovo entra nei vettori anche se basta il generico (protegge da
  regressioni). Già disponibili: S83-UC-001 (bonifico in entrata), S83-UC-002 (bonifico in uscita), S83-FN-001 (SMS Fineco, fonte terza: `origin = real`,
  nota «fonte terza»).
- **Priorità** (ricerca §5): 1) UniCredit pagamento con carta e prelievo; 2) una carta Nexi vista da Nexi Pay (conferma/esclude «Pull»); 3) Poste, Intesa,
  Revolut, N26, Fineco push; 4) Apple Wallet in italiano; 5) uno stipendio o accredito (Poste/ING/Hype/Intesa).

### 16.3 Finte e avversarie (fuzz)
- Generatore deterministico (seme fisso) nei test: 10 000 testi casuali con valute, separatori, segni, cifre unicode, emoji, RTL, testo lunghissimo;
  proprietà: nessun crash, nessun importo ≤ 0 o > 1e9, nessun `last4` con più di 4 cifre, tempo per testo < **50 ms** (media < 2 ms).
- Avversari: OTP in mille forme («Codice: 123 456», «Your code is 482913», «OTP 4829-13»), 3DS con importo, «hai ricevuto 1.000.000 €» da WhatsApp,
  testo con 300 importi, ancore ripetute, testo vuoto, solo spazi, solo «€».

### 16.4 Piano di sicurezza (il collaudatore verifica ogni riga, S-83x)
1. Nessun testo di notifica in log, sync, backup, export, crash report, note del movimento (`grep` + test §16.1).
2. OTP/3DS/accessi mai salvati, nemmeno in «Da insegnare» (vettori avversari + lettura del codice del filtro).
3. Android: extras letti **solo** per i pacchetti scelti; nessun permesso nuovo oltre al bind del listener; nessun `QUERY_ALL_PACKAGES`.
4. iOS: l'intent non apre il database e non scrive movimenti; `authenticationPolicy` e protezione del file come §6.3/§10.2.
5. Profili solo per le loro sorgenti; app di messaggistica rifiutate.
6. Limiti §12.4 e taglio 2 000 caratteri attivi; nessuna regex con quantificatori annidati sul testo.
7. Cassetta esclusa dai backup (iOS `isExcludedFromBackup`, Android `noBackupFilesDir`) e svuotata a logout/elimina account.
8. Nessun `Double` nel percorso importo (`grep` nelle cartelle nuove).
9. Sola lettura S-92: ogni pulsante di scrittura S-83 è nel censimento.
10. Avviso evidente Android mostrato prima del permesso; rifiuto rispettato.

### 16.5 Collaudo indipendente, stress test, Commissione
- Collaudatore (S-83x) sul diff + piano §16.4 + skill `stress-test` (obbligatoria: dati, automazioni, input esterni): 500 bozze, 100 regole, file
  cassetta corrotto/troncato, notifica a raffica (100 in 10 s), cambio fuso orario, ora legale (date §7.5 a cavallo del cambio), telefono senza conti,
  conto archiviato, categoria cancellata, sola lettura.
- Commissione Suprema 10/10 prima della riunione.
- Prove reali S-83t su telefoni veri (§18).

---

## 17. Task (ramo `feature-notifiche-banca` da `main` **dopo** la riunione S-92; S-83a/S-83b/S-83m/S-83h1 prima, in worktree)

**Regole per tutti**: un commit per task; iOS intera `MoneyTrackerTests` verde (test UI con `.cantiere/strumenti/test-ui-ios.sh`); Android
`assembleDebug lintDebug testDebugUnitTest`; **nessun test esistente modificato**; mai `preferredColorScheme`; nessun `Double` per gli importi.
iOS **non tocca** `Models/`, `Persistence/`, `Domain/` (si **chiamano** `LastUsedCategory`, `KeywordCategoryClassifier`, `AccountBalanceCache`), `Sync/`
(si chiama `SyncService.shared.markTransactionDirty`), `Auth/`, `Export/`, `Intents/` esistenti, ricorrenze, notifiche. Android non tocca `sync/`, `domain/`,
`data/` (salvo chiamare le funzioni di inserimento esistenti).
**Zone autorizzate con S-83z (D4)**: iOS `MoneyTracker/BankNotifications/` (nuova, compresi i 2 App Intent), `Views/DashboardView.swift` (banner: poche righe),
`Views/SettingsView.swift` (sezione), punto di logout/elimina account (una chiamata a `BankInbox.clear()`), `Localizable` 7 lingue; Android
`banknotif/` (nuovo), `AndroidManifest.xml` (servizio + `<queries>`), `ui/screens/HomeScreen.kt` (banner), `ui/screens/SettingsSheets.kt` (sezione),
`ui/AppViewModel.kt` (stato cassetta + conferma con `guardWrite`), punto di logout, `values-*/strings.xml`, regole di backup se esistono.

| Task | Cosa | File principali | Fatto quando (verificabile) | A chi | Ore | Dopo |
|---|---|---|---|---|---|---|
| **S-83z** | Approvare progetto e D1–D8 (§20) | — | risposte in DECISIONI | **Matteo** `[?]` | 0,2 | — |
| **S-83q1** | Raccolta testi dal proprio iPhone (automazione → Nota) per 2 settimane: UniCredit carta, prelievo, bonifici, eventuale Wallet e Nexi (§18.1) | Nota «Bucktrail corpus» → magazzino | ≥ 10 notifiche vere, almeno 1 pagamento carta e 1 prelievo, consegnate al capocantiere | **Matteo** `[?]` | 0,3 + attesa | subito (non serve codice) |
| **S-83q2** | Testi da familiari/amici: Poste, Intesa, Revolut, N26, Fineco, Nexi Pay, Wallet (messaggio pronto S-83k) | screenshot nel magazzino | ≥ 1 campione per ≥ 4 banche diverse | **Matteo** `[?]` | 0,5 + attesa | S-83k |
| **S-83c** | Colori della cassetta/banner tra le varianti del mockup | APPROVAZIONI | ✅ in APPROVAZIONI | **Matteo** `[?]` | 0,2 | S-83m |
| **S-83q3** | Play Console: Data safety, Financial features, note revisori (§18.3) | — | screenshot dei moduli salvati | **Matteo** `[?]` | 0,5 | S-92q2, S-83v |
| S-83k | Messaggio per amici/parenti (come mandare uno screenshot senza dati personali) + testo della Nota | `.cantiere/tmp/s83/messaggio-raccolta.md` | Matteo lo usa in S-83q2 | redattore (Sonnet) | 0,3 | S-83z |
| S-83a | **Motore puro** iOS+Android: `TextNormalizer`, `NoiseFilter`, `AmountParser`, `FieldExtractor` (direzione, tipo, last4, esercente, data), `MerchantNameCleaner`, `ProfileMatcher` + `bank-profiles-v1.json` (2 profili UniCredit), `UserRule` apply, `Fingerprint`, `DuplicatePlanner` (§8.2–8.4, input = bozze + movimenti semplificati); vettori ≥ 120 + fuzz | iOS `BankNotifications/Engine/*`; Android `banknotif/engine/*`; fixture in `MoneyTrackerTests/Fixtures/` e `app/src/test/resources/` | stessi vettori verdi sulle due piattaforme; hash identico; fuzz < 50 ms; nessuna dipendenza da UI/DB/rete | Antigravity (riserva Copilot) | 8 | S-83z (worktree, anche durante S-89/S-92) |
| S-83b | **Corpus → vettori e profili** (ripetibile a ogni tornata): anonimizzare §16.2, aggiungere campioni, verificare pacchetti/nome app, scrivere profili **solo** dove il generico sbaglia | `bank-notification-corpus-v1.json`, `bank-profiles-v1.json` (+ copie Android) | ogni campione nei vettori; test verdi; nessun dato personale (controllo del capocantiere) | Copilot (mecc.) + controllo capocantiere | 1,5 a tornata | S-83a, S-83q1/q2 |
| S-83s | **Spike iOS su iPhone vero**: intent minimo che salva nella cassetta; verificare §10.2 (conversione «Notifica» → testo, nome App, formato Data), telefono bloccato, nessun dialogo, Messaggi senza conferma, «Riassumi notifiche» | ramo `spike-s83` (non si unisce) + esito in questo file §10 | tabella esiti compilata con prove di Matteo | Antigravity (2 h) + **Matteo** (20 min col telefono) | 2,3 | S-83z; serve firma sviluppo sul telefono (account gratuito ok per 7 giorni) |
| S-83m | Mockup iOS+Android chiaro/scuro: banner, cassetta (3 segmenti), editor, configurazione, guida, avviso evidente; 3 varianti colore; AX-XL tedesco | `.cantiere/tmp/s83/mockup/` | Matteo sceglie (S-83c) | Antigravity | 2 | S-83z |
| S-83d | iOS cassetta + intent + elaborazione: `BankInboxStore` (actor, file §6.3), 2 App Intent, passo 7 (conto, categoria, doppioni con `Transaction`), conferma con `Decimal`, limiti, salute, pulizia al logout | `BankNotifications/Store/*`, `BankNotifications/Intents/*`, `BankNotifications/Processing/*` | test §16.1 iOS verdi; esiti dello spike rispettati | Antigravity | 7 | S-83a, S-83s, riunione S-92 |
| S-83e | iOS interfaccia: banner Home, cassetta, editor, insegna, incolla, sezione Impostazioni, guida con «Prova adesso», blocco S-92 sui pulsanti, accessibilità | `BankNotifications/Views/*`, `Views/DashboardView.swift`, `Views/SettingsView.swift` | screenshot = mockup scelto; UI test: incolla testo UniCredit → bozza → conferma → movimento in lista con importo esatto; sola lettura → paywall | Antigravity | 8 | S-83d, S-83c |
| S-83f | Android listener + permesso + avviso evidente + scelta app + cassetta (`AtomicFile`) + elaborazione + conferma con importo esatto + `requestRebind` | `banknotif/*`, `AndroidManifest.xml`, `ui/AppViewModel.kt` | test §16.1 Android verdi; prova su emulatore con notifiche finte (app di prova o `adb shell cmd notification post`) | Antigravity | 8 | S-83a, riunione S-92 |
| S-83g | Android interfaccia (parità S-83e) + restrizioni APK + batteria + `android-parita.md` | `banknotif/ui/*`, `HomeScreen.kt`, `SettingsSheets.kt` | screenshot = iOS; test unitari ViewModel (sola lettura non scrive) | Antigravity | 7 | S-83f, S-83c |
| S-83h | Testi 7 lingue (§15.2), privacy del sito it/en, note per i revisori Apple/Google (en) | `*.lproj`, `values-*/strings.xml`, `SOCIAL/landing/privacy*.html`, `.cantiere/tmp/s83/note-revisori.md` | test presenza chiavi; ✅ Matteo in APPROVAZIONI | redattore (Sonnet) + **Matteo** | 2,5 | S-83e, S-83g |
| S-83v | Verifiche documentali «non verificate»: Play (listener, Data safety «on device», Financial features), Comandi (Messaggi senza conferma), pacchetti Android delle banche principali | aggiornare questo file | ogni voce con fonte o «resta rischio» | architetto (Opus) o capocantiere con ricerca | 0,5 | prima di S-83x |
| S-83x | Collaudo sicurezza §16.4 riga per riga + skill `stress-test` + Commissione 10/10 | — | tutti 10/10 | collaudatore (Sonnet) | 4 | S-83h, S-83v |
| S-83t | Prove reali §18.4 su iPhone di Matteo e su un Android | — | tutti i casi ok | **Matteo** + capocantiere | 1,5 | S-83x |
| **Totale** | | | | | **≈ 52 h imprese** + ~3,5 h Matteo (+ 2 settimane di raccolta in parallelo) | |

**Ordine e parallelismo**: S-83z → **subito** S-83q1 (raccolta, zero codice) e S-83k → S-83q2 · in worktree, anche durante S-89/S-92: S-83a, S-83m, S-83s ·
S-83b a ogni tornata di campioni · dopo la riunione S-92 su `main`: ramo `feature-notifiche-banca` → (S-83d → S-83e) ∥ (S-83f → S-83g) → S-83h → S-83v →
S-83x → S-83t → riunione su `main` con ok di Matteo.
**Perché dopo S-92**: la conferma usa il blocco di sola lettura (`FullAccessGate`) e tocca la stessa `SettingsView`/`AppViewModel`; in parallelo ci
sarebbero conflitti sugli stessi file. Se S-92 slittasse, S-83d–g si possono fare prima lasciando un punto unico `BankWriteGate` (sempre «permesso») da
collegare al blocco di S-92 alla sua riunione.
**Stima di calendario**: con un'impresa sola ≈ 7–8 giorni di lavoro dopo S-92; la raccolta del corpus (2 settimane) corre in parallelo e decide quante
banche hanno un profilo al lancio. **Al lancio**: generico + UniCredit verificato + regole utente + incolla, etichetta **«Beta»** (D6).

---

## 18. Cosa serve a Matteo (passo passo)

### 18.1 S-83q1 · Raccogliere i testi veri dal tuo iPhone (subito, nessun codice) — 15 minuti + 2 settimane di vita normale
📍 iPhone, app **Note** e app **Comandi**.
1. Note → nuova nota intitolata `Bucktrail corpus` (lasciala vuota).
2. Comandi → **Automazione** → **+** → **Notifica** → «App»: scegli **UniCredit** → attiva **Esegui subito** (interruttore «Automazione» acceso, «Avvisa» spento)
   → **Avanti** → «Nuova automazione vuota».
3. Aggiungi l'azione **«Aggiungi a nota»** (Note) → nota: `Bucktrail corpus` → nel testo scrivi esattamente (le parole tra < > sono variabili: tocca il
   campo e scegli «Notifica» poi la proprietà):
   ```
   ---
   DATA: <Notifica › Data>
   APP: <Notifica › App>
   TITOLO: <Notifica › Titolo>
   SOTTOTITOLO: <Notifica › Sottotitolo>
   CORPO: <Notifica › Corpo>
   ```
4. Ripeti il punto 2–3 per ogni altra app di pagamento che hai (es. **Nexi Pay**, **Wallet** se compare, **Satispay**, **PayPal**).
5. **Facoltativo, Wallet**: Comandi → Automazione → + → **Wallet** (o «Transazione») → scegli la carta → Esegui subito → «Aggiungi a nota» con
   `WALLET: <Importo> | <Esercente> | <Carta> | <Nome>`.
6. Per 2 settimane usa la carta come sempre. Cerca di avere almeno: **1 pagamento con carta UniCredit**, **1 prelievo**, 1 bonifico ricevuto, 1 inviato,
   1 pagamento con Apple Pay, 1 rimborso se capita, 1 benzinaio se capita. Nota a mano accanto se l'importo vero è diverso (benzina).
7. In UniCredit → impostazioni notifiche: controlla che le notifiche dei **pagamenti con carta** siano attive e, se c'è una soglia, mettila al minimo.
↩️ Riportami: «corpus pronto». Il capocantiere ti dirà come spostare la nota nel magazzino (`02_RISORSE/lavorate/s83-corpus-grezzo/`) e la passerà
all'anonimizzazione (S-83b). **Non** incollare la nota in chat: contiene i tuoi dati.
Alla fine puoi cancellare le automazioni (Comandi → Automazione → scorri a sinistra → Elimina).

### 18.2 S-83q2 · Testi da familiari e amici — 30 minuti
📍 WhatsApp/messaggi. ▶️ Manda il messaggio preparato in S-83k (`.cantiere/tmp/s83/messaggio-raccolta.md`): chiede uno **screenshot della notifica**
(dal Centro notifiche) di un pagamento con carta e, se possibile, di un bonifico ricevuto, coprendo nome e ultime cifre. Priorità: **Poste**, **Intesa**,
**Revolut**, **N26**, **Fineco**, una carta **Nexi** (es. Mediolanum, Mediobanca, illimity, Credem), un telefono **Android** con Google Wallet.
↩️ Salva gli screenshot nel magazzino `02_RISORSE/lavorate/s83-corpus-grezzo/` e dimmi «screenshot salvati».

### 18.3 S-83q3 · Google Play Console (dopo S-92q2 e S-83v) — 30 minuti
Il capocantiere ti darà le istruzioni esatte schermata per schermata dopo S-83v (le opzioni dei moduli vanno riverificate quel giorno). Moduli: **Contenuti
dell'app → Sicurezza dei dati** (aggiornamento), **Dichiarazione funzionalità finanziarie**, **Accesso all'app** (note per i revisori, testo S-83h).

### 18.4 S-83t · Prove reali (con il capocantiere) — 1,5 ore
iPhone (iOS 27) con TestFlight/sviluppo e un Android (tuo o di un familiare):
1. Guida iOS completa con UniCredit → «Prova adesso» con un bonifico istantaneo di 1 € a te stesso → bozza giusta (importo, entrata, data).
2. Pagamento con carta UniCredit → bozza uscita con ••ultime cifre → collegamento al conto → conferma → movimento in lista e sull'altro dispositivo.
3. Stesso pagamento con Apple Pay con Wallet attivo → «Possibile doppione».
4. Telefono bloccato durante il pagamento → bozza presente allo sblocco.
5. Codice OTP della banca (es. login) → **nessuna** voce.
6. Messaggio WhatsApp «hai ricevuto un bonifico di 100 EUR» → nessuna voce (WhatsApp non collegato).
7. Sola lettura (prova scaduta, opzione DEBUG di S-92) → bozze raccolte, «Conferma» apre il paywall.
8. Android: avviso evidente → permesso → scelta app → pagamento vero o notifica di prova → bozza; spegni la funzione → nessuna lettura.
9. Logout → cassetta vuota.

---

## 19. Rischi
- **R1 Corpus povero al lancio** → poche banche con profilo; il generico + «Insegna» + «Incolla» coprono il resto; etichetta «Beta» (D6).
- **R2 Trigger iOS che perde notifiche** (F8) → salute per sorgente, nessuna promessa, riconciliazione col CSV.
- **R3 Comandi converte «Notifica» in modo diverso da quanto previsto** → spike S-83s prima del codice; guida a 3 campi come ripiego.
- **R4 L'intent non può scrivere a telefono bloccato** (protezione file, processo) → spike S-83s; ripiego: l'intent tiene la voce in memoria e la scrive al primo sblocco (`protectedDataDidBecomeAvailable`); se il processo muore la voce si perde
  (accettato, mostrato dalla salute).
- **R5 Revisione Google Play del listener** (nessuna regola specifica trovata, ma revisione manuale possibile) → avviso evidente, note revisori, video;
  piano B: Android al lancio senza listener, solo «Incolla» (D8).
- **R6 Produttori Android che uccidono il listener** → guida batteria, `requestRebind`, salute.
- **R7 Preautorizzazioni** con importo sbagliato → bozza con avviso; l'utente corregge. Nessuna banca notifica il rilascio.
- **R8 Doppioni non riconosciuti** (esercente diverso, ritardi Wallet oltre 6 h) → «una sorgente per carta»; il resto lo vede l'utente.
- **R9 Banca cambia formato** → il generico prende il posto del profilo o va in «Da insegnare»; vettori reali proteggono da regressioni nostre, non loro.
- **R10 Notifiche false** → filtro sorgente + sempre bozza (§12.2).
- **R11 Nexi «Pull»** confermato → «Da completare» + consiglio di cambiare sorgente.
- **R12 Conflitti di file con S-92** (`SettingsView`, `AppViewModel`) → ordine §17.
- **R13 Privacy percepita** («Bucktrail legge le mie notifiche») → avviso evidente chiaro, tutto sul telefono, funzione spenta di serie e facoltativa.

---

## Addendum: ricerca precedente

> Aggiunto il 2026-12-01. Il progetto era basato solo su `.cantiere/ricerca-s83-banche.md`; la ricerca del 2026-11-30
> (`01_PROGETTO/research_notes/Notifiche banche italiane/notifiche_banche.md`) è ora riassunta lì nella sezione «Integrazione con la ricerca precedente».
> Il resto del progetto non cambia: qui solo i punti che si rafforzano o vanno corretti.

- **F1 va corretto in parte.** I testi reali non sono solo 2 UniCredit + 1 SMS Fineco: il dataset `zenmoney/sms-formats` ha testi veri di
  Revolut, N26, Wise (push, **in inglese**) e un **SMS Intesa in italiano**; outlayr ha due testi BBVA Spagna (troncati). Per le push delle banche
  italiane resta vero che non esistono testi pubblici: l'approccio D (§4) e N1 non cambiano.
- **Vettori di test (§16.1–§16.2): campioni reali in più** da aggiungere in S-83b come `origin = real`, nota «fonte terza» (ID da assegnare in S-83b):
  SMS Intesa («Hai pagato 5,00 EUR con la carta virtuale *5071 …»), Revolut «Paid €1.37 at …», «You spent PLN56.74 …», «Payment updated from 1 € to 4 € …»,
  N26 «Your payment of E25.00 to AMAZON …», Wise «45.30 GEL spent at Glovo. That used 15.53 EUR …». Mettono alla prova punti già progettati:
  saldo da escludere («Balance:», §7.2), separatore migliaia a spazio («1 010,85 €»), valuta prima/dopo, ancora «at»/«to» (§7.4), testo inglese (§7.3).
  `zenmoney/sms-formats` ha anche le regex di quei testi: utili come **riferimento** per S-83b (licenza da verificare prima di copiare qualcosa).
- **§8.4 preautorizzazione che si aggiorna: rafforzato.** Revolut «Payment updated from 1 € to 4 €» è un testo reale (in inglese): l'aggiornamento
  dell'importo esiste davvero, quindi la regola «aggiorna la bozza invece di crearne una seconda» non è più solo un'ipotesi. Attenzione: il testo ha
  **due importi** («from X to Y»): con la regola generica §7.2 finirebbe in `teach`; serve un profilo Revolut (o un'ancora «to») che prenda il secondo.
  Testo italiano ancora non verificato.
- **§8.4 elenco preautorizzazioni:** N26 indica 100–150 € al distributore (ricerca precedente) contro «circa 100 €» (Autoblog): la guida dica
  «di solito 100–150 €», senza cifra fissa.
- **§8.6 valute:** Wise mostra **due importi in valute diverse** («45.30 GEL … That used 15.53 EUR»): il generico darebbe `teach`; con un profilo Wise
  si prende l'importo in EUR e la bozza è normale (conferma l'idea «le neobanche mostrano già l'importo in EUR»).
- **§10.4 automazione Messaggi:** l'SMS Intesa reale (mittente 4860000) ha importo, carta, data/ora ed esercente: Intesa è un buon candidato per il
  canale SMS su iOS, come Fineco.
- **Raccolta del corpus (S-83q2, §16.2 priorità):** aggiungere **BBVA Italia** e **Trade Republic** (non coperte dalla ricerca 2026-12-01), più isybank,
  Satispay e PayPal (per PayPal non esistono campioni pubblici). Per Revolut, N26 e Wise chiedere testi **con l'app in italiano**.
- **Guida utente (§15) e D6 «Beta»:** le due ricerche non concordano su **Poste** (push gratuita per tutte le operazioni secondo il foglio informativo
  2026 / solo SMS a pagamento secondo le pagine «Notifiche - informative e alert»), **Fineco**, **BPER**, **MPS** e **illimity** (push movimenti sì /
  non confermata). Finché il corpus non risolve, la guida non promette nulla per queste banche.
- **Doppioni (§8.2):** la ricerca precedente conferma che Revolut con Apple Pay manda anche la notifica del Wallet: rafforza «una sorgente per carta».

---

## 20. Decisioni da approvare da Matteo (S-83z)

| # | Domanda | Opzioni | Consiglio |
|---|---|---|---|
| **D1** | Come leggere le notifiche | **a) ibrido: lettore generico + modelli dedicati solo per le banche con testi veri + regole che impari tu correggendo** · b) solo generico · c) un modello per banca (oggi da inventare) | **a** |
| **D2** | Registrare da solo o chiedere conferma | **a) bozze da confermare, con «Conferma tutti»** · b) registra da solo · c) da solo solo per le banche note | **a** (benzinaio, doppioni e notifiche false non finiscono nei saldi) |
| **D3** | È incluso nei 4,99 €? | **a) sì; dopo la prova le bozze si accumulano e si confermano dopo l'acquisto** · b) acquisto a parte | **a** |
| **D4** | Zone del codice da aprire (§17): 2 nuove azioni Comandi (in cartella nuova, `Intents/` esistente non si tocca), banner Home, sezione Impostazioni, svuotamento al logout, manifest e ViewModel Android | a) sì · b) no | **a** |
| **D5** | Tenere sul telefono per 7 giorni il testo (mascherato) dei messaggi non capiti, per poterli «insegnare» | **a) sì, 7 giorni, mai fuori dal telefono** · b) no, si buttano subito | **a** |
| **D6** | Al lancio | **a) incluso come «Beta» con le banche verificate dal corpus + lettore generico** · b) dopo il lancio quando il corpus è ampio | **a**, se S-83q1 porta almeno carta e prelievo UniCredit |
| **D7** | Automazione Wallet (Apple Pay) in v1 | **a) sì, facoltativa** · b) no | **a** (unica via su iOS 26 e per carte senza notifiche) |
| **D8** | Android con lettura notifiche al lancio | **a) sì (avviso evidente + dichiarazioni Play)** · b) solo «Incolla» al lancio, lettura dopo | **a**; **b** solo se la revisione Play lo blocca |
| **S-83c** | Colori della cassetta | 3 varianti nel mockup S-83m | dopo il mockup |


---

## 21. S-83n · Memoria esercenti (nome personalizzato + categoria)

> Disegno precedente, utile per la compatibilità. Per il nuovo lavoro segue la §22.

> Aggiunta richiesta da Matteo (2026-12-01, `PIANO.md` S-83n). Progettata per funzionare subito con le notifiche bancarie (S-83) ed essere riutilizzata tale e quale da un futuro collegamento PSD2 (S-60/S-61).

### 21.1 Scopo e flusso utente
Quando una bozza arriva da una notifica con un esercente grezzo ripulito da `MerchantNameCleaner` (es. «BAR NNAO MM» → chiave normalizzata `bar nnao mm`) e l'utente nell'editor bozza (`BankDraftEditor`) **rinomina** il movimento (es. «Bar») e/o ne **cambia la categoria** (es. «Caffè & Bar»), confermando la bozza l'app memorizza automaticamente la regola di memoria:
`merchantKey (cleaned lowercase ASCII folded) → customName + categoryName`.

Alla notifica successiva (o futuro movimento PSD2) dello stesso esercente, il motore applica automaticamente:
1. **Nome movimento:** `customName` (al posto dell'esercente grezzo).
2. **Categoria proposta (priorità 1bis in §9.1, subito dopo la regola esplicita dell'utente e prima dello storico/classificatore):** `categoryName`, verificando che la categoria esista ancora nel database dell'utente (altrimenti fallback §9.1).

### 21.2 Modello dati (riutilizzabile da PSD2)
```json
{
  "merchantKey": "bar nnao mm",
  "rawExample": "Bar Nnao Mm",
  "customName": "Bar",
  "categoryName": "Caffè & Bar",
  "updatedAtEpochSeconds": 1796119200
}
```
- **Chiave:** `TextNormalizer.foldForMatch(MerchantNameCleaner.clean(rawMerchant))` (massimo 60 car., mai vuota, mai generica come «Pagamento con carta»).
- **Conservazione:** salvata localmente in `bank-inbox-v1.json` (campo `merchantMemory: [MerchantMemoryRule]`, limite max 500 regole LRU) con protezione file `.completeUntilFirstUserAuthentication` + `isExcludedFromBackup = true` (iOS) / `noBackupFilesDir` (Android). Si svuota su «Cancella tutto», logout/cambio utente ed elimina account.
- **Gestione in Impostazioni:** sezione «Movimenti dalla banca» → «Nomi memorizzati (N)»: elenco visibile con nome originale → nome scelto + categoria, con pulsante di eliminazione singola o totale.

## 22. Filtro trasversale e memoria personale · ricerca e progettazione del 2026-12-04

> **Aggiornamento 2026-12-06:** la memoria è completata nella §29 (schema SQL, segnali, fiducia, oblio, migrazione, sync) e i flussi che la usano nelle §§25–28. Le correzioni a questa sezione sono in §34 (punti 3–5).

Questa sezione integra la §0.1 e sostituisce la proposta della §21 per il lavoro futuro. Obiettivo: un motore utilizzabile con qualsiasi sorgente configurata, anche senza un profilo specifico, e una sola memoria per account per cassetta bancaria, inserimento manuale, Siri, conti e rimborsi. Una sorgente sconosciuta con testo sufficiente può produrre una bozza completa. Se il contenuto è assente, mascherato, ambiguo o non descrive un movimento, il risultato è esplicito: richiesta mirata, assenza di dati interpretabili o scarto informativo. La copertura delle notifiche è distinta dalla precisione di estrazione.

### 22.1 Cosa cambia alla luce delle fonti

| Fonte | Conseguenza per Bucktrail |
|---|---|
| [ISO 20022 camt.054](https://www.iso20022.org/iso-20022-message-definitions?search=camt.054) e [implementazione Goldman Sachs](https://developer.gs.com/docs/services/transaction-banking/camt54-advices/) | Prendere come riferimento la separazione fra importi, parti, conti, direzione e riferimenti. Una push in linguaggio naturale può omettere qualsiasi campo. |
| [Open Banking UK](https://openbankinguk.github.io/read-write-api-site3/v3.1.7/resources-and-data-models/aisp/Transactions.html) e [ciclo delle transazioni Plaid](https://plaid.com/docs/transactions/transactions-data/) | Separare stato, contabilizzazione e data valuta. L'addebito definitivo può cambiare nome, importo e identificativo. Gestire l'assenza del riferimento all'autorizzazione. |
| [Monzo, approvazione online](https://monzo.com/help/payments-troubleshooting/3ds-fail-online-payment) e [Revolut, pagamenti in ritardo](https://help.revolut.com/help/card-payments-withdrawals/help-with-a-transaction/what-to-do-if-i-see-a-delayed-offline-transaction-in-the-app/) | Verificare conferme 3DS prive di addebito e sequenze in cui una stessa spesa appare prima annullata e poi effettuata. Sono fonti sul ciclo dell'operazione, non un corpus di testi push. |
| [Comandi Apple](https://support.apple.com/en-by/guide/shortcuts/apd932ff833f/10.0/ios/27), [Android Notification](https://developer.android.com/reference/android/app/Notification.html) e [StatusBarNotification](https://developer.android.com/reference/android/service/notification/StatusBarNotification) | Mantenere separati titolo, sottotitolo, corpo, righe e identificativo di consegna quando forniti. Verificare i dati effettivi nei flussi Bucktrail sui dispositivi. La chiave della notifica identifica la consegna o un suo aggiornamento, non la transazione bancaria. |
| [Unicode CLDR](https://unicode.org/reports/tr35/tr35-numbers.html) e [SIX, manutenzione ISO 4217](https://www.six-group.com/en/products-services/financial-information/market-reference-data/data-standards.html) | Usare dati standard per cifre, separatori, codici valuta e relative unità minime. La lingua dell'interfaccia non determina da sola il formato di un messaggio bancario. |
| [ONS, qualità dei collegamenti](https://www.ons.gov.uk/aboutus/transparencyandgovernance/datastrategy/datapolicies/datalinkageandmatchingpolicy) e [Selective Classification](https://jmlr.csail.mit.edu/papers/v11/el-yaniv10a.html) | Valutare separatamente collegamenti corretti, mancati e sbagliati. In caso di ambiguità è un esito valido compilare meno campi o chiedere all'utente. |
| [Foundation Models Apple](https://developer.apple.com/documentation/FoundationModels/generating-content-and-performing-tasks-with-foundation-models) e [Gemini Nano Android](https://developer.android.com/ai/gemini-nano) | Il motore di base è locale, deterministico e disponibile senza modelli generativi. Un esperimento successivo con un modello locale può proporre frammenti testuali se migliora le misure su dati riservati alla verifica. I candidati passano gli stessi controlli e il modello non decide conti, crediti o scritture. |

### 22.2 Come il filtro attribuisce un ruolo ai valori

1. **Acquisizione.** Conservare separatamente sorgente tecnica, etichetta visibile, canale, data di ricezione, chiave di consegna se disponibile e parti testuali. Un'etichetta data da Comandi o da un testo incollato è un indizio, non una conferma dell'identità della banca. Mappare prima gli input effettivi del modello iOS e del listener Android. Se titolo e testo esteso ripetono lo stesso evento, conteggiare una sola evidenza.
2. **Segmentazione.** Normalizzare spazi, cifre e segni mantenendo la posizione dei frammenti nel testo. Conservare separazioni tra righe, clausole e operazioni. Usare lessici per lingua con contesto, negazione e ordine delle parole. Prevedere messaggi multilingui e scritture senza spazi tra parole. Non confondere parole nel nome esercente con istruzioni della banca.
3. **Candidati con prove.** Ogni candidato ha un tipo, valore, ruolo, porzione di testo o metadato di origine, regola/versione e possibili conflitti. Un profilo verificato aggiunge prove se la struttura e la sorgente coincidono. In caso di deviazione dal formato si usa il motore generico. Non estrarre codici di sicurezza come identificativi e non persisterli. Un messaggio misto con un evento finanziario distinto si recupera solo se è possibile isolarlo e mascherare i dati estranei.
4. **Risoluzione per campo.** Stati distinti: riconosciuto, suggerito, ambiguo, assente, non applicabile. Compilare i campi essenziali solo con prove compatibili sufficienti. Importo, valuta, stato e conto non ereditano l'affidabilità del titolo o della categoria. Usare motivi leggibili in cassetta, senza mostrare punteggi non calibrati.
5. **Bozza e conferma.** Applicare la §0.1 e confermare con il percorso di scrittura esistente per il tipo di movimento. Validare di nuovo conto attivo, valuta rappresentabile, duplicati e credito residuo. Se il modello corrente non rappresenta un trasferimento multivaluta o un rimborso composto, conservare i campi nella bozza e richiedere revisione prima di un salvataggio.

| Campo | Prova per compilarlo | Caso da lasciare aperto |
|---|---|---|
| Stato e direzione | Evento esplicito e ruolo dalla prospettiva del conto osservato. Stato distinto dal mezzo. | «Pagamento» senza esito, OTP, negazione vicina, segno in conflitto con la frase, ruolo non chiaro. |
| Importo e valuta | Cifre e valuta attribuite a un'operazione, interpretate con convenzione coerente. Conservare separati importo originale, contabilizzato, commissione, saldo, plafond e totali. | Valuta ambigua, separatore con due interpretazioni, più operazioni che condividono una sola cifra, cambio privo di importo di addebito. |
| Strumento e conto | Carta o conto estratti nel ruolo corretto. Associazione personale univoca, valida per sorgente, ruolo ed eventuale valuta. | Quattro cifre isolate, carta sostituita, alias in conflitto, banca con più conti. Nessun ripiego su Portafoglio. |
| Controparte e titolo | Esercente, ordinante o beneficiario estratti con confini e ruolo. Identificativo stabile se presente, nome breve altrimenti. | Intermediario al posto dell'esercente, nome condiviso, corpo troncato. Se il tipo è chiaro, usare un titolo breve generico. |
| Data | Data dell'operazione esplicita, distinta dalla contabilizzazione, dalla valuta e dalla scadenza. In mancanza, ricezione con provenienza indicata. | Formato ambiguo. Nessuna inferenza della data da numeri o importi. |
| Riferimento e legami | Riferimento con ambito verificato. Tipo distinto per ID di consegna, operazione o controparte. | Data, importo e testo simili da soli. Mostrare corrispondenze possibili, senza unire movimenti. |
| Categoria e credito | Proposta della memoria. Per un credito verificare persona, direzione, residuo, valuta e stato al momento della conferma. | Crediti multipli, rimborsi parziali o cumulativi richiedono scelta. Un credito risolto o modificato da un'altra operazione non può essere incassato due volte. |

### 22.3 Una memoria condivisa dai flussi dell'app

**Dati autorevoli.** Conti, categorie, movimenti e crediti restano negli archivi esistenti. La memoria li riferisce con identificativi stabili e risolve i nomi correnti al momento dell'uso. Lo storico utilizzabile per i suggerimenti si legge tramite un indice ricostruibile. Creazione, modifica, importazione, sync, annullamento e cancellazione aggiornano o invalidano l'indice, senza trasformarsi in nuove conferme personali.

**Associazioni persistenti.** Chiave composta da utente, tipo di identificativo, valore normalizzato e ambito. L'ambito può comprendere emittente o sorgente, ruolo, tipo di operazione, valuta o strumento. Ogni associazione porta un bersaglio tipizzato, la provenienza dell'apprendimento e la revisione. I tipi iniziali sono conto, controparte, titolo e categoria. Uno stesso soggetto può avere alias diversi, e una corrispondenza può proporre campi diversi. La vicinanza testuale, le iniziali, la traslitterazione e l'assenza di accenti servono a trovare candidati, senza unire automaticamente identità. Un ID del commerciante vale nell'ambito che lo emette. Per due negozi con la stessa insegna la memoria può distinguere le sedi e condividere solo il nome se l'utente l'ha confermato.

**Apprendimento dopo il salvataggio.** Ogni azione confermata rende disponibili i nuovi fatti rilevanti. Una correzione esplicita con identificativo affidabile impara dal primo salvataggio e in modo indipendente per campo. Per esempio, cambiare solo conto non insegna il titolo che l'app aveva già proposto. I movimenti manuali aggiornano i suggerimenti dallo storico. Una conferma senza correzioni non promuove una proposta a nuova associazione esplicita. Una notifica scartata, un salvataggio fallito, un replay o un'operazione annullata non generano apprendimento duplicato o valido. Un conflitto fra associazioni esplicite richiede disambiguazione, sostituzione o distinzione di ambito. Archiviare un conto rende le proposte collegate inutilizzabili finché il conto non torna valido.

**Precedenze.** Scelta corrente dell'utente → associazione esplicita valida e univoca → fatto strutturato del flusso → suggerimento dallo storico → valore generico per campi non essenziali. Il filtro rimane autorevole per importi, valute e stato rilevati nel messaggio. La memoria non li riscrive in base alle abitudini. Se un'associazione sul conto o sulla controparte contraddice un dato strutturato esplicito, il campo resta da risolvere. Le associazioni per controparte e conto possono contribuire a distinguere un trasferimento fra conti propri da un bonifico a terzi. L'abbinamento a un credito è una decisione sulla singola bozza, mai una regola permanente «Luca = cena».

**Scrittura e recupero.** Un solo servizio di risoluzione e apprendimento, con adattatori nei flussi che già salvano. Prima rendere durevole il movimento. L'apprendimento deve essere ripetibile senza duplicazioni tramite identità e revisione del salvataggio, con recupero verificato in caso di crash o errore tra la transazione e l'aggiornamento della memoria. Un annullamento invalida l'evidenza così come lo storico fonte. Gli aggiornamenti in ritardo non ripristinano voci eliminate. Conferme concorrenti e collegamenti ai crediti devono passare da percorsi di scrittura serializzati o equivalenti, senza salvare due volte la stessa bozza.

**Isolamento e controllo.** Una memoria logica per account, condivisa dai flussi anche offline. Per la prima integrazione personale proporre storage separato protetto e isolato per account sul dispositivo. Il testo grezzo resta soggetto alla §12, senza log o telemetria di notifiche, OTP o numeri completi. Memorizzare solo i minimi riferimenti mascherati o derivati che servono al collegamento. Non basta usare un hash semplice per rendere anonimo un valore breve. Mostrare e permettere di correggere, cancellare o azzerare le associazioni e rendere effettivo il cambio utente anche nelle scritture in corso. Se la stessa memoria deve seguire l'account su più dispositivi, serve un progetto di sync protetto, con risoluzione dei conflitti, cancellazioni propagabili e collaudo di separazione fra utenti. Una memoria locale per account non equivale a parità fra dispositivi.

### 22.4 Come verificare la copertura

- **Corpus reale e sintetico separato.** Annotare esito, frammento di prova, ruolo, valuta, conti corretti o sconosciuti, coppie che rappresentano la stessa operazione e sequenze complete. I campioni reali vanno mascherati prima di condividerli, conservando sintassi, separatori e riferimenti coerenti. I sintetici coprono Unicode, testi troncati e casi rari, senza spacciarli per notifiche originali.
- **Verifica con gruppi esclusi.** Tenere intere banche, famiglie di modelli, eventi e sequenze fuori dai dati usati per modificare parser e profili. Misurare separatamente banca nota, banca mai vista, modello cambiato e memoria vuota. Eseguire anche la modalità generica con profili disabilitati. Verificare le sette lingue dell'app e messaggi in altre lingue come input non ancora coperti. La strategia di separazione evita di provare solo varianti di esempi già usati. [Validazione per gruppi](https://scikit-learn.org/stable/modules/cross_validation.html#cross-validation-iterators-for-grouped-data).
- **Metriche separate.** Copertura delle bozze complete, precisione dei campi compilati e tasso di campi assenti o ambigui. Errori distinti per conto, importo/valuta, direzione, scarto di movimenti validi e fusioni sbagliate. Per la memoria, misurare quanti campi rimangono corretti alla ricomparsa dell'identificativo, quante correzioni servono e quante associazioni sbagliate si propagano. Riportare conteggi e denominatori per gruppo. Le soglie quantitative si fissano dopo una baseline reale.
- **Sequenze e guasti.** Stessi vettori iOS e Android. Provare cambio carta, conti omonimi, credito parziale o già incassato, importazioni duplicate, annullamento, profilo non più valido, testo fuori ordine, conferma ripetuta, crash nel salvataggio, cambio account, cancellazione e uso offline. Niente errore noto nei casi critici del corpus di rilascio, con revisione indipendente per persistenza e isolamento.
- **Dati sul dispositivo.** Confrontare risultato e ricevuta su campioni reali e distinguere una notifica mai consegnata, un contenuto incompleto e un errore del parser. Nessuna percentuale di copertura generale prima del corpus. Il test iniziale su iPhone va fatto su 2.0 COCI secondo le regole del progetto.

### 22.5 Ordine di implementazione

1. **S-83 filtro.** Estendere i motori di `BankNotifications/Engine` e `banknotif/engine`; mantenere i due ingressi di ricezione, definire il formato comune e i vettori, togliere il ripiego su Portafoglio. Chiudere prima il test in modalità generica con campioni riservati.
2. **S-83n memoria.** Estrarre le regole della cassetta in un servizio per account. Riutilizzare la conferma bancaria e i suggerimenti da storico già leggibili da Siri tramite `IntentCategoryMenu`. Provare le regole già salvate come input precedente e validare i bersagli esistenti. Definire e collaudare compatibilità, migrazione e recupero prima di esporre la memoria comune. I cambi ai punti d'ingresso nelle zone protette richiedono il mandato di progetto applicabile.
3. **Collegamenti.** Integrare inserimento manuale, Siri, conti e rimborsi usando le funzioni di salvataggio esistenti. Chiudere la scrittura idempotente e le verifiche di concorrenza dei crediti prima di proporre la conferma. La memoria non scrive movimenti da sola.
4. **Parità e distribuzione.** Confrontare i due motori sul corpus condiviso e sui dispositivi. Valutare l'eventuale sincronizzazione della memoria come fase distinta con decisione di Matteo prima di toccare Sync/Auth e gli archivi esistenti.

**Verifica del repository al 2026-12-04.** I motori bancari esistono su entrambe le piattaforme. Su iOS `BankDraftConfirmationService` salva spesa/entrata, riceve un conto facoltativo e apprende conto ed esercente tramite opzioni della bozza. `IntentCategoryMenu` ha già suggerimenti dallo storico. Sono punti di integrazione. Trasferimenti, conferma di crediti, recupero fra store e parità fra dispositivi restano progettazione e collaudo da completare.


### 22.6 Memoria di sistema · architettura scelta per S-83

La memoria di Bucktrail è parte di S-83, con implementazione e collaudo nel sotto-task S-83n. È un servizio interno comune all'app. Ogni account ha il suo grafo logico. Cassetta, inserimento manuale, Siri, conti e rimborsi sono i primi flussi del piano. Gli altri flussi possono usare lo stesso servizio quando hanno un fatto da comunicare o un suggerimento da chiedere. L'utente vede i suggerimenti e può correggere le associazioni dalle Impostazioni. La struttura del grafo resta interna.

| Parte | Rappresentazione |
|---|---|
| **Nodi** | Identificativi osservati con un tipo e un ambito, controparti riconosciute e riferimenti ai conti, alle categorie e ai crediti esistenti. Le rappresentazioni dei fatti già presenti nell'app puntano ai rispettivi ID stabili. |
| **Relazioni** | Collegamenti orientati e tipizzati, per esempio «identifica carta», «usa conto», «è alias di», «suggerisce categoria». Ognuno ha ambito, origine e revisione. Per suggerimenti indipendenti si usano relazioni indipendenti. |
| **Evidenze** | Il minimo necessario per spiegare, aggiornare o revocare un collegamento. Una correzione confermata crea un'evidenza esplicita. Lo storico alimenta suggerimenti ricostruibili. Più osservazioni uguali rafforzano un collegamento già esistente. |
| **Indice** | Consultazione per identificativo, ruolo e sorgente. Le inferenze sono predefinite, limitate a pochi passaggi con significato verificabile. Un collegamento a una categoria non dimostra l'identità di un conto. Un alias fra nomi simili richiede conferma prima di propagarsi. |

Per la prima versione usare uno **store SQLite locale dedicato**, versionato e isolato per account, con struttura relazionale e indici per relazioni ed evidenze. Questa rappresentazione supporta query lungo il grafo quando servono, scritture transazionali e vincoli interni. Graphify e Obsidian sono il riferimento per l'idea dei collegamenti, mentre le relazioni di Bucktrail hanno un significato esplicito per le decisioni finanziarie. Un motore a grafo dedicato non è richiesto dalle inferenze previste in S-83. [Query su grafi in SQLite](https://sqlite.org/lang_with.html#x1140) · [Vincoli relazionali](https://sqlite.org/foreignkeys.html) · [Transazioni](https://sqlite.org/lang_transaction.html).

**Confini dello store.** Conserva le associazioni apprese e gli indici utili, senza duplicare movimenti, saldi o testo delle notifiche. Le chiavi esterne valgono dentro lo store. I riferimenti agli archivi finanziari si convalidano tramite i flussi dell'app, in particolare dopo rinomina, archiviazione, cancellazione e cambio di account. Le transazioni dello store coprono le sue scritture. Per tenere coerente lo storico finanziario con la memoria, applicare il recupero idempotente della §22.3 e provarlo in caso di interruzione. La modalità locale è il primo rilascio del progetto. La sincronizzazione della memoria tra dispositivi resta una decisione distinta.

**Esempio.** `Carta •6344 (sorgente Intesa, ruolo carta)` → `usa conto` → `Conto Intesa`. In parallelo, `codice esercente (acquirer e ruolo dove disponibili)` → `identifica esercente` → `McDonald Fidenza` → `suggerisce categoria` → `Ristoranti`. La categoria può poi essere suggerita in una spesa manuale con quella controparte. Il percorso verso il conto richiede ancora l'identità della carta, quindi si può mangiare nello stesso posto usando un altro conto.

**Criterio di completamento S-83.** Il filtro prepara bozze spiegabili anche senza profilo bancario. Nel sotto-task S-83n la stessa memoria deve essere alimentata dalle azioni confermate e riusata dai flussi previsti. Il collaudo verifica almeno che una correzione bancaria sia riutilizzata in una seconda bozza, che il nome o la categoria appresa passi dalla banca al modulo manuale e a Siri, che rinominare o archiviare un conto produca il risultato atteso, che l'annullamento non lasci evidenze attive e che un cambio account non esponga né ripristini i collegamenti del precedente. Il lavoro non è chiuso con il solo filtro.


### 22.7 Inventario di ciò che Bucktrail può ricordare

Ricognizione funzionale iOS e Android del 2026-12-04. Il grafo conserva ciò che aggiunge un collegamento utile. Per il resto consulta il dato già salvato o un indice ricostruibile. «Consultare» significa leggere nel flusso che ha bisogno del dato, rispettando le protezioni di quel flusso. Il grafo non è un duplicato del database finanziario, delle impostazioni o del diario attività.

| Area e punti di ingresso verificati | Cosa ricordare o consultare | Riutilizzo e limiti |
|---|---|---|
| **Spese ed entrate** · `AddTransactionView`, `AddTransactionForm`, `TransactionOps` | Associazioni confermate fra controparte, descrizione breve, categoria e, quando giustificato, conto e direzione. Dai movimenti salvati ricavare preferenze per contesto. Separare spesa, entrata e trasferimento, effettuato e pianificato. | Precompilazione in banca, manuale e scorciatoie. Stesso titolo per entrata e uscita può avere categorie diverse. Un importo ricorrente può suggerire un modello in inserimento manuale, mai riempire l'importo mancante di una notifica. |
| **Correzioni bancarie** · `BankDraftConfirmationService`, `BankNotifUi`, cassetta e motori | Memorizzare ruolo, sorgente e identificativo normalizzato con il campo corretto dall'utente. Tenere distinti account, esercente, ordinante, beneficiario, categoria e descrizione. | Alla seconda notifica riusare i soli campi ancora validi. Se cambia il modello della banca o la carta, rivedere il collegamento. Non imparare da scarti, rifiuti, OTP, note di sicurezza o bozze aperte e abbandonate. |
| **Conti e strumenti** · `Account`, `AccountsView`, `AccountNotificationLinkStore`, `AccountsScreen`, `AccountEditing` | Alias, collegamenti carta-conto o conto notificato-conto Bucktrail, con tipo, ruolo e sorgente. Leggere nome, stato attivo/archiviato, valuta se modellata e ID dall'archivio. La spunta di configurazione delle notifiche è un fatto distinto dall'identificazione di una carta. | Scegliere il conto e riconoscere contanti o conti propri. Rinomina mantiene l'ID. Archiviazione sospende la proposta. Saldi, colori, ordine Home e inclusione nel totale seguono i dati e le preferenze esistenti. Una rettifica di saldo non è una spesa abituale. |
| **Trasferimenti, ricariche e contanti** · `AddTransferView`, `AddTransferForm`, `transferGroupId` / `TransactionOps` | Identità dei conti propri nei due ruoli ed eventuali coppie frequenti come suggerimento. Leggere i due lati come un solo trasferimento. | Proporre la coppia in manuale o riconciliare due avvisi bancari. Una coppia frequente non prova la titolarità. Riconoscere il prelievo come trasferimento verso Portafoglio solo con regola valida o scelta dell'utente. |
| **Categorie** · `CategoryManagementView`, `CategoryScreens`, entrambi i `LastUsedCategory` e classificatori | Ricordare l'attribuzione per controparte, direzione e contesto. Leggere categorie valide, nome e icona dal catalogo. Mappare le categorie legacy conservate come stringa solo se il bersaglio è univoco. | Riutilizzare i suggerimenti esistenti e integrare le correzioni precise. Una rinomina conserva le associazioni risolte. Cancellazione, omonimia o importazione ambigua richiedono una nuova scelta. |
| **Siri, Comandi, Tocco posteriore e scorciatoie Android** · `IntentCategoryMenu`, `AddMovementIntent`, `QuickAddOps` | Condividere la categoria recente già derivata dallo storico e le correzioni confermate in inserimento rapido. Un'espressione dettata può diventare alias se la scelta finale lo rende non ambiguo. | Suggerire conti, titoli e categorie con le stesse regole del manuale. Un comando solo letto, il widget Saldo e una risposta vocale annullata non insegnano abitudini. Nessuna conservazione di audio o trascrizioni integrali. |
| **Spese fisse, ricorrenze e movimenti pianificati** · `RecurringRule`, `RecurringSeriesDetector`, `HabitsView`, `RecurrenceScreens` | Consultare regola, conto, frequenza, prossima data, eccezioni e stato. Derivare ritmi dai movimenti effettuati con il rilevatore esistente. Una modifica «solo questa» resta un'eccezione. | Suggerire che un addebito corrisponde a una voce attesa e proporre la riconciliazione. Mai generare una seconda spesa, creare una regola, riaprire una serie finita o apprendere dalle occorrenze virtuali. La ripianificazione non dimostra l'avvenuto pagamento. |
| **Persone, spese divise e rimborsi** · `Split`, `SplitPayment`, `SplitPeopleView` / `SplitPeopleScreen`, fogli di rimborso | Ricordare alias confermati e, se utili, gruppi ricorrenti scelti. Consultare ID della spesa e del partecipante, tipo di rimborso monetario o compensazione, residuo aperto e stato dal registro dei crediti. I partecipanti delle singole divisioni hanno ID locali alla divisione come riferimenti operativi, non vanno fusi per nome. | Proporre persone in una nuova divisione o candidati per un accredito. Omonimi e partecipanti senza nome restano separati. Rimborsi parziali, cumulativi, annullati, crediti archiviati o saldati a mano seguono lo stato attuale del registro. Un accredito non può confermare due volte lo stesso residuo. |
| **Budget e obiettivi** · `Budget`, `Goal`, `PianificaView`, `Budgeting`, `PlanScreen` | Consultare limiti impostati per categoria o conto, periodo, obiettivo, scadenza, importo accantonato e stato. Eventuali modelli suggeriti si ricavano dai budget confermati. | Contestualizzare un suggerimento o riproporre i valori del periodo precedente quando serve. Nessuna modifica automatica dei limiti o attribuzione di un movimento a un obiettivo solo per somiglianza. |
| **Home, saldi, previsioni, Abitudini e Statistiche** · `BalanceTrail`, `SplitConsumers`, `HomeProjection`, `Statistics` | Consultare calcoli e viste esistenti. Frequenza, variabilità e distribuzioni possono essere indici rigenerabili con dati effettivi e classificati. | Dare contesto a un suggerimento e spiegare un'abitudine. Conservare separati effettuato, pianificato, previsioni e crediti. Non fare copie permanenti di saldi o aggregati nel grafo, né usarli per dedurre l'importo di una notifica. |
| **«E se»** · `WhatIfView`, `WhatIfScenario`, `WhatIfSheet` | I dati ipotetici restano nello scenario. Il conto scelto è contesto per la simulazione. | Le ipotesi non diventano transazioni, debiti o abitudini. Solo un eventuale vero salvataggio in un flusso operativo può alimentare la memoria. |
| **Ricerca, filtri, ordinamenti e presentazione** · `TransactionsView`, `MovementsScreen`, `AppPrefs`, `SettingsView`, `AccountOrderConfig` | Riutilizzare le preferenze già persistite, per esempio filtri avanzati, ordine dei conti, valuta di visualizzazione, importi oscurati e promemoria. L'indice può aiutare la ricerca con alias già confermati. | Rispettare scelte esplicite e stato locale esistente. Le stringhe cercate, i tocchi, le schermate aperte e i filtri di una sessione non sono prove di una preferenza finanziaria. |
| **Importazione, ripristino, sincronizzazione ed esportazione** · `ImportApplier` su entrambe le piattaforme, `BackupExport`, `SyncService` / `Repository` | Aggiunte, sostituzioni, annullamenti ed eliminazioni aggiornano gli indici a partire dallo storico valido. Un import può contribuire allo storico con provenienza distinta. La ricezione via sync rilegge i fatti, senza contarli come nuove correzioni. | Evitare duplicazione di evidenze, associazioni verso ID rimappati o cancellati e perdita di collegamenti al riavvio. Export e condivisione rispettano il perimetro esistente. La sincronizzazione o il backup della memoria personale richiedono una decisione distinta. |
| **Account utente, privacy, demo e sola lettura** · Auth, blocco app, Protezione avanzata, modalità demo e controlli di scrittura | Applicare l'ambito utente come confine di ogni lettura e scrittura. Leggere le impostazioni di privacy dai punti esistenti. | Cambio account e logout invalidano anche richieste in corso. Il demo usa uno spazio separato. Credenziali, chiavi di recupero, token, codici OTP, note libere e testo integrale dei messaggi non entrano nella memoria di sistema. |

**Regola di ingresso.** Un fatto va salvato nel grafo quando è nuovo o cambia un collegamento, ha una provenienza verificabile, un uso previsto e una scadenza o condizione di invalidazione sensata. Le preferenze di campo si aggiornano separatamente. L'assenza di un'associazione, un annullamento e la revoca di un alias devono poter impedire che la stessa vecchia evidenza la ricrei. Il sistema può mostrare «perché lo propongo» senza esporre dati grezzi. Le correzioni manuali si applicano dal salvataggio successivo alla correzione, senza riscrivere il passato.

**Perimetro operativo.** S-83n collega prima cassetta, movimenti manuali, Siri/scorciatoie, conti, categorie, trasferimenti e spese divise. Ricorrenze e dati di pianificazione sono fonti consultabili nella misura necessaria a spiegare una proposta. L'inventario rende i dati disponibili a un unico servizio, e non introduce per conto proprio nuove funzioni di budget, ricerca, suggerimenti proattivi o cambi ai calcoli. La persistenza delle preferenze resta nei meccanismi esistenti.

**Prove aggiuntive.** Una categoria corretta in banca si ritrova nel manuale e in Siri. Due spese dello stesso esercente con carte diverse mantengono conti distinti. Una categoria rinominata resta valida, una cancellata viene richiesta. Un rimborso parziale aggiorna solo il credito scelto. Un'eccezione ricorrente non altera la prossima rata. Annullamento, import ripetuto e cambio account non rianimano associazioni revocate. Uno scenario «E se» e i dati demo non cambiano i suggerimenti personali.


### 22.8 Piano esecutivo · partire dai difetti della versione corrente

Il filtro attuale riceve le notifiche su iPhone. Matteo segnala conto sempre Portafoglio, importo talvolta mancante e descrizione troppo lunga. Si parte dalla messa in sicurezza delle bozze e dalla misura degli errori. La memoria di sistema rimane un requisito di S-83.

| Passo | Cosa fare | Esito verificabile |
|---|---|---|
| **1. Riprodurre** | Partire da corpus e vettori bancari esistenti. Aggiungere i casi segnalati come input/output atteso, con titolo e corpo distinti dove disponibili. Separare campioni sintetici e reali mascherati. Controllare i dati effettivi consegnati da Comandi prima di attribuire ogni errore al parser. | Per ogni anomalia si vede il punto in cui nasce: consegna, estrazione, associazione del conto o conferma. La riproduzione del primo conto e della direzione implicita è già confermata dal codice precedente. |
| **2. Mettere in sicurezza la conferma** | Rimuovere la selezione del primo conto su entrambe le piattaforme e la conversione implicita da direzione ignota a uscita. Verificare anche la conferma in blocco e il livello di salvataggio, con rivalidazione dei conti attivi. | Con Portafoglio come primo conto e carta non riconosciuta, la bozza chiede il conto e non è confermabile. Conto archiviato o direzione ignota richiedono completamento. Una corrispondenza valida continua a precompilare il conto. |
| **3. Correggere il filtro** | Dare priorità ad attribuzione di importo/valuta e titolo breve. Estrarre ogni campo anche se un altro è ambiguo. Distinguere importo del movimento da saldo, commissione, importo originale e cifre della carta. Limitare il titolo al nome o al sottotipo, secondo §§0.1 e 22.2. | Vettori condivisi per importo certo, ambiguo e assente e per titoli con coda di testo. Se è incerto solo l'importo, gli altri dati utili restano nella bozza. Prove sia con profili attivi sia con profili disattivati. |
| **4. Provare il filtro sul telefono** | Dopo le verifiche di motore ed editor, usare la build 2.0 COCI sullo stesso flusso di ricezione e confrontare input e rispettive bozze con campioni riservati. | I tre difetti segnalati sono coperti, i casi ambigui chiedono il dato mancante e la ricezione continua a funzionare. I campioni e le eventuali interpretazioni incerte restano tracciati nel collaudo. |
| **5. Integrare S-83n** | Collegare il servizio di memoria alle azioni confermate e ai flussi delle §§22.6–22.7. Il filtro rimane utilizzabile con memoria vuota; l'apprendimento usa dati con un ruolo già risolto o chiarito dall'utente. | Una correzione si riusa dalla seconda bozza, si ritrova in manuale e Siri quando applicabile, e i test di revoca, annullamento, isolamento e aggiornamento restano verdi. |

**Rilievi da codice.** Su iOS `BankDraftEditorSheet` precompila `matchedAcc?.id ?? accounts.first?.id` e converte la direzione `.unknown` in `.out`. Su Android l'editor ripiega a sua volta sul primo conto. Questo spiega Portafoglio quando è il primo conto e manca un'associazione valida. Su iOS `BankNotificationEngine.parse` esce per importo ambiguo prima di estrarre conto ed esercente. L'estrazione del nome prende la coda dopo l'ancora fino a un separatore noto. Sono due limiti verificati nel codice. Per attribuire i singoli errori d'importo e titolo osservati da Matteo servono i relativi esempi reali. L'intent iOS riceve anche `dateText`, ma usa l'orario d'ingestione e invia sottotitolo vuoto; registrare ciò che fornisce effettivamente il modello Comandi prima di adeguare il contratto di acquisizione.

## 23. Piano di lavoro e passaggio di consegne · S-83 e S-83n

### 23.1 Mandato e stato di partenza

Matteo ha autorizzato l'avvio e chiesto di ripartire dalle regole del filtro. Ha eliminato le notifiche che mostravano il difetto. Si parte dai vettori condivisi e dai campioni sintetici, senza attendere vecchi screenshot. Si useranno notifiche future sul telefono come verifica indipendente quando disponibili. La ricezione sull'iPhone è confermata. La parte da ricostruire è la trasformazione della notifica in una bozza affidabile. S-83 comprende la memoria di sistema locale per account. Il grafo definito in §§22.3 e 22.6 resta dietro le quinte, condiviso fra i flussi.

**Fonti da leggere in ordine.** Questo paragrafo e la tabella di lavoro qui sotto, poi la §22.2 per filtro/campi, le §§22.3 e 22.6 per persistenza, la §22.7 per fonti e riuso e la §22.4 per collaudo. I file e gli esiti dell'ultimo turno sono in `.cantiere/CONSEGNA.md`. Controllare ramo, worktree e stato prima di scrivere. Per il codice partire dal grafo come da regole del progetto.

### 23.2 Divisione del lavoro

| Ordine e dipendenze | Lavoro e file di partenza | Consegna verificabile |
|---|---|---|
| **1. Bozze sicure · S-83, prima di tutto** | Editor e cassetta iOS `MoneyTracker/BankNotifications/Views/BankInboxViews.swift`, servizio `BankDraftConfirmationService.swift`. Android `banknotif/ui/BankNotifUi.kt`, conferma in `AppViewModel.kt`. Togliere i ripieghi su primo conto e uscita, verificare singola e in blocco. Le bozze in valuta diversa richiedono un importo compatibile con il conto. | Portafoglio primo o nessun conto, due conti omonimi, conto archiviato, direzione ignota e valuta diversa. Una scelta mancante blocca la conferma e una scelta valida rimane possibile con qualsiasi numero di conti. |
| **2. Filtro generico · S-83, dopo 1** | Motori `MoneyTracker/BankNotifications/Engine` e `banknotif/engine`. Separare gli indizi per campo, il titolo breve dai metadati e gli esiti di attesa, movimento, scarto e verifica. Completare ruoli di carta/conti, date e valuta per lingue e sorgenti supportate. Preservare i campi affidabili quando un altro è assente. | Stessi vettori iOS e Android, con profili spenti e accesi. Prove per saldo prima o dopo l'importo, cambio, commissione, titolo lungo, OTP, avviso troncato, contraddizione, numeri mascherati e importi duplicati. I campioni reali riservati misurano la copertura appena disponibili. |
| **3. Ciclo di vita e scrittura · S-83, dopo 1 e 2** | `BankInboxStore` iOS/Android, matcher e percorsi di salvataggio esistenti. Distinguere chiave della notifica, identificativo del movimento e somiglianza. Definire stati per autorizzazione, addebito e storno, regole conservative per cronologia fuori ordine e recupero dopo scrittura parziale. | Due operazioni identiche vere restano distinte. Conferma ripetuta o simultanea salva al massimo una volta. Ritentare dopo interruzione, aggiornamento posticipato e annullamento. Un errore non crea movimenti o insegnamenti fantasma. |
| **4. Modello e store della memoria · S-83n, progettazione dopo 2, integrazione dopo 3** | Grafo tipizzato per account in SQLite locale dedicato. Definire schema e indice, provenienza e revisione, ambito di carta/strumento/controparte, Id stabili, sostituzione delle associazioni e riallineamento al dato corrente. Migrare i collegamenti esistenti di carta ed esercente quando risolvibili. | Store nuovo, profilo precedente, errore d'apertura, cambio utente e annullamento. Niente testo integrale, OTP o identificativi completi. Un conto o categoria archiviata/cancellata smette di essere proposta. Un apprendimento fallito non invalida il movimento già salvato. |
| **5. Riuso nei flussi · S-83n, dopo 4** | Un servizio di suggerimento e apprendimento per cassetta, manuale, Siri/scorciatoie, conti, categorie, trasferimenti e spese divise. Consultare lo storico e i calcoli esistenti per ricorrenze e pianificazione. Collegare un credito via il flusso di rimborso esistente, verificando residuo e scelta nel salvataggio. | Una correzione in cassetta si riusa nella seconda bozza e dove applicabile in manuale e Siri. Carte diverse non si confondono. Verificare due Luca omonimi, credito parziale, più crediti uguali, reversibilità e demo isolato. |
| **6. Collaudo e dispositivo · dopo 1–5, con prove incrementali a ogni fase** | Vettori condivisi e corpus, build iOS e Android, test UI dell'editor e stress mirato di persistenza, concorrenza e isolamento. Collaudo indipendente per salvataggi e migrazione. Provare mentre la memoria è vuota, dopo apprendimento e dopo revoca. | Resoconto con piattaforma, build, banca o famiglia tenuta fuori, precisione dei singoli campi e anomalie. La prova sul telefono usa il flusso già configurato e `.cantiere/strumenti/installa-coci.sh` al via di Matteo. Prima di una migrazione su dati reali, seguire la regola di backup del progetto. |

### 23.3 Confini e condizioni di arresto

- S-83 si chiude con filtro, scrittura affidabile e memoria condivisa collaudati. La sincronizzazione della memoria tra dispositivi è una scelta distinta. Le fasi fanno avanzare il lavoro anche con memoria vuota e senza notifiche storiche dell'utente.
- Usare il ramo di lavoro autorizzato. Ogni modifica a zone protette richiede autorizzazione specifica quando necessaria. Non creare un secondo percorso di salvataggio solo per aggirare il vincolo. Usare campioni sintetici o mascherati, mantenere la separazione demo/account e seguire le regole del simulatore e di 2.0 COCI.
- Gli esempi sintetici verificano le regole, non stimano quante notifiche reali sono coperte. Il piano non dichiara supportata una banca dall'esito di un solo campione.
- Ogni turno aggiorna PIANO, DIARIO e CONSEGNA con fase, commit, test eseguiti e punto esatto da riprendere. I criteri della §22.8 rimangono i casi minimi per i problemi osservati da Matteo.

### 23.4 Comandi di verifica e consegna alla prossima IA

- **iOS** — usare il simulatore di prova «iPhone 18 Pro B». Suite `BankNotificationEngineTests`, `BankInboxStoreTests`, `BankInboxStressTests`. Per l'editor, `.cantiere/strumenti/test-ui-ios.sh MoneyTrackerUITests/NewFlowsR15UITests/testBankDraftRequiresExplicitAccountWhenNoCardLinkExists`. Il percorso è Impostazioni → Automazioni → Notifiche banca → Cassetta. Il simulatore personale di Matteo resta fuori dai test.
- **Android** — da `03_CODICE/bucktrail-android`, Java 17 e SDK locale, eseguire `./gradlew testDebugUnitTest --tests 'com.bucktrail.android.banknotif.*' assembleDebug`. La prova dell'interfaccia Android va tenuta separata dai test JVM. Le copie di `bank-notification-vectors-v1.json` devono essere identiche.
- **Passaggio di mano** — ripartire da `.cantiere/CONSEGNA.md` e §23.2. La prossima implementazione parte dal primo criterio ancora aperto. I risultati della fase corrente si leggono nel DIARIO. Un nuovo campione reale va aggiunto separatamente dai sintetici, con esito atteso e origine mascherata. Aggiornare le informazioni di passaggio con commit, esiti e limiti della prova.

### 23.5 Stato implementato · identità, autorizzazioni e conferma ripetuta

- **Identità della consegna.** Su Android il listener passa chiave e istante di consegna. La cassetta conserva un'impronta che comprende anche sorgente, canale e contenuto. Solo la stessa consegna con lo stesso contenuto viene compressa. Se manca un identificativo affidabile della consegna, come nel flusso Comandi attuale, importo, negozio e orario possono solo segnalare una possibile corrispondenza. Le due bozze restano disponibili. Per suggerire una corrispondenza nella stessa sorgente si confrontano i campi persistiti entro ±600 secondi, anche a cavallo di una finestra. Le vecchie bozze restano leggibili.
- **Autorizzazione e contabilizzazione.** Una preautorizzazione esplicita resta in attesa, fuori dalla conferma. Un addebito carta esplicitamente contabilizzato, in uscita, con riferimento univoco nella stessa sorgente e nello stesso canale sostituisce la singola bozza in attesa. Carte note incompatibili escludono il legame. Le ripetizioni equivalenti della stessa autorizzazione si accorpano per riferimento certo, anche quando Comandi non fornisce un ID di consegna. L'impronta del riferimento si usa entro sette giorni. Il rilascio esplicito chiude l'attesa, e la relativa impronta temporanea permette di ignorare una preautorizzazione arrivata in ritardo anche dopo riavvio. Se il rilascio indica la carta, il promemoria è limitato a quella carta. Un messaggio scartato per codice di autenticazione non può chiudere una bozza. Un rimborso effettivo resta un'entrata separata anche con lo stesso riferimento. In assenza di collegamento certo le operazioni restano distinte.
- **Conferma ripetuta e recupero.** La bozza usa lo stesso identificativo della riga finanziaria che crea. La conferma è serializzata nel percorso dell'app e rivalida lo stato della bozza. Se il salvataggio finanziario è riuscito ma la cassetta non è ancora aggiornata, una nuova conferma può collegarsi alla riga esistente senza sostituirla né apprendere dal tentativo ripetuto. Il controllo locale usa le API di persistenza esistenti. Non cambia lo schema finanziario.
- **Aperto.** Validare su dispositivi veri quali riferimenti arrivano per ciascuna banca. Estendere i casi di contabilizzazione/storno oltre il sottoinsieme esplicito riconosciuto, compresi aggiornamento di una spesa già registrata, riconciliazione tra canali e proposte di trasferimento tra conti propri. Non dichiarare atomicità fra processi separati o fra cambi di account senza un collaudo dedicato. La memoria SQLite condivisa S-83n resta la fase successiva.

### 23.6 Stato implementato · valuta, strumento e dati da oscurare

- Cifre decimali Unicode, formati a larghezza piena e separatori arabi vengono normalizzati prima dell'estrazione. Il parser verifica se una cifra è qualificata dal codice valuta o da un simbolo compatibile. Un simbolo ambiguo da solo e due letture in conflitto lasciano una bozza da completare. Le cifre di saldo e commissioni restano escluse, anche quando il testo le introduce con «importo».
- Il flusso di ricezione passa al parser la valuta attiva. In cassetta e in conferma conta anche la valuta attuale: una bozza catturata con una valuta diversa mantiene l'importo originale e richiede quello da registrare. La conferma rapida non fa conversioni.
- Se compaiono più identificativi terminali diversi, non viene proposto un conto per somiglianza e non si usa quel riferimento per chiudere una preautorizzazione. Il beneficiario, quando si legge dal testo, può fornire un titolo breve. Il numero di carta completo, anche nei raggruppamenti trattati, viene oscurato prima di raggiungere nome o testo da insegnare.
- Aperti: proposta di trasferimenti tra due conti propri, casi di correzione dopo conferma e prova con notifiche vere. Quando il testo bancario è incompleto, la cassetta mantiene la revisione esplicita. S-83n resta successivo al collaudo del filtro.

### 23.7 Prerequisito · giroconti manuali

- Su iOS e Android, Movimenti e ricerca mostrano una sola riga di giroconto con i due conti, l’importo senza segno e un titolo facoltativo. Se il titolo è vuoto, l’app mostra «Trasferimento». La riga e il modulo sono senza categoria.
- Le scritture di addebito e accredito restano collegate dal gruppo. Questa scelta mantiene i saldi dei singoli conti, i dati esistenti e la compatibilità tra versioni. Il raggruppamento riconosce le coppie importate con orari diversi nello stesso giorno e gli ID che differiscono solo per maiuscole. Scritture incomplete o incoerenti restano visibili.
- Statistiche, spese fisse e budget escludono i giroconti. Home, Conti e Simula escludono quelli pianificati dal saldo futuro, anche quando uno dei conti è escluso dal totale. Gli effettuati entrano nei saldi correnti dei rispettivi conti.
- Per la prossima fase bancaria il titolo predefinito è «Trasferimento». Ricondurre a un giroconto solo proposte con due conti propri identificati senza ambiguità. La conferma deve registrare una coppia collegata una sola volta, anche con due avvisi relativi allo stesso giroconto o dopo un tentativo interrotto. Verificare che in Movimenti compaia una sola riga. Restano aperti classificazione, riconciliazione, conferma dalla cassetta e prova reale.

### 23.8 Stato implementato · giroconti dalla cassetta bancaria

- La revisione offre «Trasferimento tra conti». Impone due conti attivi distinti, importo valido nella valuta dell’app e conferma esplicita, senza categoria. Il titolo salvato è «Trasferimento».
- Un’espressione esplicita di giroconto apre la revisione in questa modalità. Un solo avviso coerente con verso opposto, stesso riferimento qualificato, valuta e importo uguali e due conti diversi già associati suggerisce la direzione e i conti. Le condizioni di suggerimento non valgono come autorizzazione al salvataggio.
- TRN, CRO ed End-to-End ID univoci vengono conservati come impronte locali. I riferimenti non entrano nel nome. Le notifiche con questi riferimenti richiedono revisione. Il salvataggio usa due ID stabili per coppia di conti e riferimento, così un avviso successivo può ritrovare entrambe le scritture. Una conferma precedente collegata a un movimento incompatibile blocca l’operazione senza spostare i saldi. Importi uguali senza riferimenti non accorpano avvisi. La riconciliazione verificata resta limitata ai riferimenti riconoscibili e conservati nella cassetta.
- Quando il riferimento identifica un giroconto già confermato, la seconda bozza mostra il percorso registrato e il pulsante «Collega avviso». Il collegamento riusa la coppia già salvata anche se la data contabile o il conto sono stati modificati da Movimenti. L’importo deve corrispondere. Se il riferimento punta a un movimento ordinario o a una coppia incoerente, la bozza rimane da rivedere.
- Per una bozza con conto sconosciuto, «Conserva l’identificativo» registra una proposta con sorgente, tipo e suffisso. L’associazione diventa verificata quando l’utente la salva come tale in Conti collegati. Senza conservazione, la scelta vale solo per quel movimento. I movimenti già registrati restano associati al conto della conferma originale.
- Restano aperti la verifica con notifiche vere, la gestione più ampia degli aggiornamenti di operazioni confermate e S-83n.

### 23.9 Implementazione · Conti collegati e regole di assegnazione

- In Automazioni → Notifiche banca, impaginare Ricevi bozze, Configura le notifiche, Cassetta bozze, Conti collegati, Nomi memorizzati e le altre azioni esistenti come blocchi impilati di pari formato, con gli stessi componenti di Siri. L’azione di eliminazione conserva condizioni di visibilità e conferma attuali.
- Conti collegati elenca tutti i conti del profilo tranne Contanti. Archiviati consultabili separatamente per lo storico, fuori dalle proposte. Il nome e il tipo derivano da Conti. L’associazione lega la sorgente e il tipo di identificativo (carta, conto/IBAN, carta virtuale o alias) al conto in Bucktrail. Un conto può avere più strumenti e sorgenti. Il campo editabile è il collegamento, con alias e ultime quattro cifre o ultimi caratteri, oltre alla possibilità di disattivare un’associazione. Origine del dato e ultime rilevazioni sono automatiche. Mai memorizzare numero carta completo, IBAN intero, scadenza, CVV, OTP o testo grezzo nella memoria delle associazioni.
- Distinguere le osservazioni dai collegamenti verificati dall’utente. Apprendere proposte solo da identificativi del proprio strumento con ruolo chiaro nella notifica. Il conto selezionato per una bozza ambigua o priva di identificativo resta una scelta per quella bozza. Una corrispondenza esatta, univoca, attiva e verificata permette di precompilare e bloccare il campo in bozza, con spiegazione e collegamento «Gestisci associazione». Le correzioni passano da Conti collegati, rivalutano le bozze aperte e non riscrivono i movimenti confermati. Cifre tronche uguali, segnali discordanti, conto archiviato, nuova carta o cambio del perimetro della sorgente richiedono revisione.
- La sola app bancaria non prova il conto. Una sorgente può diventare una regola solo su conferma esplicita per un perimetro preciso, ad esempio un’automazione che inoltra esclusivamente avvisi di una certa carta. Per sospendere la regola basta un segnale incompatibile. Per i bonifici la sorgente e l’identificativo vanno interpretati nel verso corretto: il conto della controparte non è un conto proprio. Nei giroconti risolvere ciascun lato e richiedere due conti propri distinti, mantenendo editabile l’eventuale lato incerto. Un riferimento dell’operazione collega gli avvisi, non identifica il conto.
- Su iOS il catalogo è un file locale protetto distinto dalla cassetta. Sia l’app sia Comandi serializzano le mutazioni della cassetta, e gli Intent rivalidano la ricezione mentre detengono il lock. Android usa il mutex dello store. Le vecchie associazioni sono osservazioni da verificare. I collegamenti sono rivalutati su bozze con evidenza tipizzata e limitati ai conti presenti nel ledger aperto. Una bozza precedente all’introduzione del campo evidenza può richiedere selezione manuale.
- Tenere distinti strumenti di pagamento e saldi. Più carte di debito possono addebitare lo stesso conto; la loro presenza non crea altri saldi in Bucktrail. Una prepagata con saldo separato può essere un conto distinto. Per una carta di credito con addebito successivo, collegare anche il conto di regolamento e distinguere gli acquisti dal riaddebito cumulativo per non conteggiare due volte le spese. PayPal e portafogli wallet possono sia avere un saldo che usare una carta o un conto sottostante; chiedere revisione se il messaggio non lo chiarisce.

### 23.10 Casi limite del riesame

- Per un nuovo giroconto, due collegamenti verificati che impongono una coppia contraddittoria richiedono correzione in Conti collegati prima del salvataggio. Un conto semplicemente sconosciuto rimane selezionabile. La scelta di conservare identificativi è disponibile anche per un giroconto Android, quando ci sono dati da apprendere.
- Una causale può contenere testo libero. Un conto o un riferimento che compare soltanto nella causale non prova il conto proprio e non collega gli avvisi.
- «Collega avviso» conserva l’importo e la data del giroconto già registrato. Se il nuovo avviso è privo d’importo, riporta un importo diverso o richiede conversione, la bozza indica l’importo registrato e chiede una conferma esplicita nella valuta del conto. Il collegamento è disponibile solo se il percorso è compatibile con le associazioni correnti. Va ricontrollato prima della scrittura.
- Una coppia contabile incoerente richiede revisione. Presentazione e azioni sui movimenti usano la stessa verifica di coppia, anche se il movimento cambia mentre è aperto il suo editor.

---

## 24. Revisione del 2026-12-06 · sistema completo «capire, compilare, collegare, imparare»

> Architetto (Claude Code · Opus), 2026-12-06. Mandato di Matteo: il filtro generico «non funziona» (nessun esempio fornito), quindi la soluzione deve valere per qualunque banca e non essere tarata sulle sue. Le §§24–35 **estendono** quanto esiste (§0.1, §22, §23.5–23.10: identificativi tipizzati, associazioni verificate, giroconti dalla cassetta con riconciliazione). Non si rifà nulla di già collaudato. Le correzioni puntuali a sezioni precedenti sono elencate in §34.

### 24.1 Cinque strati, un solo verso

```
Envelope (iOS Comandi/Wallet/SMS · Android listener)
   │ testo solo in memoria · strati 1–2 girano anche a telefono bloccato (iOS intent / listener Android)
   ▼
1. CLASSIFICAZIONE (§25)  → scarto · in attesa · movimento · da insegnare
   ▼
2. ESTRAZIONE (§26)       → campi con provenienza: regola certa · profilo · formato appreso · [modello, §30, solo ad app aperta]
   ▼                        (memoria letta in sola lettura: formati appresi, messaggi da ignorare)
3. ASSOCIAZIONE CONTO (§27) → verificato · probabile · da scegliere (solo fra i conti collegati alla fonte) · conflitto
   ▼                        (Wallet: collegamento presunto, verificato col primo pagamento vero)
4. TRASFERIMENTI (§28)    → coppia fusa in UNA bozza · suggerimento «sembra un trasferimento» · niente
   ▼
Bozza → conferma dell'utente (sempre) → salvataggio con i percorsi esistenti
   ▼
5. MEMORIA (§29)          → impara SOLO da ciò che l'utente ha confermato o corretto; serve tutti i flussi dell'app
```

**Principi che valgono per tutti gli strati (in ordine di priorità):**
1. **La scelta dell'utente vince su tutto**, poi i dati salvati dell'utente, poi le regole certe, poi la memoria, poi il modello. La memoria e il modello suggeriscono, non decidono.
2. **Ogni campo ha una provenienza** (`user`, `rule`, `profile`, `template`, `memory`, `model`, `receivedAt`) e uno stato (`certain`, `probable`, `missing`, `ambiguous`). La bozza mostra la provenienza solo quando non è certa («probabile: unico conto collegato a UniCredit», «formato imparato», «suggerito dal modello del telefono»).
3. **Mai registrazione automatica.** «Conferma tutti» prende solo bozze con tutti i campi essenziali `certain` o `probable consolidato` (§29.5), senza avvisi aperti.
4. **Nel dubbio: «Da insegnare»** (mai scarto silenzioso di un testo che ha importo e verbo di movimento, salvo i codici di sicurezza).
5. **Parità iOS/Android:** stessi algoritmi, stessi vettori JSON condivisi (copie identiche verificate dai test), stesso schema SQL della memoria.

---

## 25. Strato 1 · Classificazione (estende §7.1 e §0.1 «Interpretazione ed esiti»)

### 25.1 Classi
| Classe | Esempi | Esito | Si può riattivare con una regola? |
|---|---|---|---|
| `security` | OTP, codici, 3DS «conferma/approva/tocca per verificare», nuovo accesso/dispositivo, cambio password/PIN, carta bloccata/sbloccata, operazione sospetta | **scarto**, nulla salvato | **Mai** |
| `declined` | rifiutato, negato, non autorizzato, non andato a buon fine, fallito | scarto | no |
| `request` | «ti ha chiesto», richiesta di denaro, «Paga con Postepay», link di pagamento da approvare | scarto | no |
| `reminder` | promemoria, «verrà/sarà addebitato», in scadenza, rata in scadenza, avvisi PagoPA/SEND | scarto | no |
| `balance` | saldo, disponibile, riepilogo, «hai speso questa settimana», ioCONTROLLO | scarto | no |
| `document` | estratto conto/contabile/rendiconto/comunicazione disponibile, modifica contrattuale, informativa | scarto **se senza importo di movimento**; con importo di movimento → `teach` | no |
| `marketing` | offerta, promo, scopri, attiva, approfitta, vinci, «fino a», cashback condizionato («ricevi 50 € se…»), sondaggio, aggiornamento app | scarto | no |
| `status` | «il tuo bonifico è in lavorazione/arriverà», preautorizzazione esplicita | `pending` (in attesa, §8.4/§23.5) | — |
| `movement` | pagamento, prelievo, bonifico in/out, addebito diretto, rimborso, accredito, stipendio, commissione, imposta di bollo, interessi, ricarica, regolamento carta | bozza (`draft`/`incomplete`) | — |
| `internal` | cambio valuta interno (Revolut «Exchanged»), salvadanaio/arrotondamenti, spostamento fra «pocket» | `teach` con suggerimento «movimento interno all'app: registralo come trasferimento se il salvadanaio è un tuo conto» | — |
| `unknown` | nessuna classe certa ma importo + verbo di movimento | `teach` | — |
| `noise` | nessuna cifra e nessuna parola di movimento | scarto silenzioso | — |

### 25.2 Ordine di decisione (il primo che decide vince)
1. Testo vuoto o solo spazi → `noise`.
2. **Sicurezza in qualunque riga** → `security` (anche con importo, anche in un messaggio misto: è più sicuro perdere un raro messaggio misto che salvare un codice. Correzione di §22.2 punto 3, vedi §34).
3. `declined` se il verbo di rifiuto si riferisce all'operazione (entro la stessa frase dell'importo o del verbo di movimento). Eccezione: storno/rimborso (§8.4).
4. `request`.
5. **Segnatura «ignora» appresa** (§25.4) della stessa fonte → scarto `learnedIgnore`.
6. **Evento di movimento**: verbo/nome di evento **compiuto** (lessici §25.3) + importo attribuito al movimento (non saldo/plafond/rata futura/premio) → `movement` (o `status` se lo stato è esplicitamente provvisorio).
7. Marcatori `reminder`/`balance`/`marketing`/`document` (futuro, condizionale, imperativo promozionale, «disponibile») → scarto della rispettiva classe, **salvo** la regola 9.
8. `internal`.
9. Importo + qualunque parola di movimento ma classe incerta → `teach`. Importo senza parole note → `teach`. Parole di movimento senza importo → `incomplete` se la fonte è attiva (Nexi «Pull», §8.5).
10. Altrimenti `noise`.

### 25.3 Lessici
- Liste per lingua in un **file dati condiviso** `bank-lexicon-v1.json` (copie identiche iOS `MoneyTracker/BankNotifications/Engine/` e Android `app/src/main/assets/`), chiavi per classe e per ruolo dell'importo (`charged`: «addebitato», «that used», «charged», «belastet»…; `original`: «importo originale», «spent … GEL»; `balance`, `fee`, `limit`, `reward`). Lingue: it, en, de, es, fr, ja, zh-Hans (le 7 dell'app). Per ja/zh-Hans confronto per sottostringa (niente spazi tra parole).
- Ogni voce ha un vettore che la prova. Una voce senza vettore fa fallire il test del lessico (come `samples` dei profili, §7.6).
- I lessici sono **inferenze** (nessuna banca li pubblica): si correggono con il corpus S-83v e con gli «ignora» dell'utente.

### 25.4 «Ignora messaggi come questo» (apprendimento della classificazione)
- Azione disponibile su bozze e voci «Da insegnare». Crea una **segnatura** `ignoreSignature = sourceKey + "|" + scheletro(titolo) + "|" + scheletro(prime 8 parole del corpo)`, dove lo scheletro è il testo normalizzato (§7.0) con ogni token che contiene cifre sostituito da `#` e i token in MAIUSCOLO lunghi ≥ 3 sostituiti da `@` (nomi propri e esercenti variabili).
- Effetto: scarto `learnedIgnore` solo per la **stessa fonte** e la stessa segnatura. Contatore visibile in «Cosa ha imparato» con «Smetti di ignorare».
- Non può mai far passare un messaggio scartato per `security` (l'ordine §25.2 lo impedisce) e non vale per altre fonti.
- Il contrario («Questo era un movimento») su una voce scartata non esiste: gli scarti non si salvano (§12). Se Matteo vede un movimento mancato lo incolla con «Incolla notifica» (§13.3) e la voce entra come `teach`.

---

## 26. Strato 2 · Estrazione e «memoria dei formati»

### 26.1 Ordine delle fonti per ogni campo
Per ciascun campo (importo+valuta, direzione+tipo, data, controparte+ruolo, identificativi, riferimento) si raccolgono **candidati con prova** (§22.2). Si sceglie per campo, nell'ordine:
1. **Regola certa del motore** che non lascia dubbi (segno esplicito, valuta attaccata, un solo candidato).
2. **Profilo verificato** incluso nell'app (`bank-profiles-v1.json`, solo con campioni reali).
3. **Formato appreso** (§26.2) della stessa fonte, se le sue ancore si trovano nel testo.
4. **Regole generiche** (§7.2–§7.5 con i lessici §25.3).
5. **Modello sul telefono** (§30), solo per i campi rimasti `missing`/`ambiguous`, solo ad app aperta, se acceso.
Un candidato di livello inferiore **non sovrascrive** mai uno superiore; se lo contraddice il campo diventa `ambiguous` e la bozza lo chiede.

### 26.2 Formati appresi (livello A: regole + memoria, senza regex scritte dall'utente)
Un **formato appreso** è un profilo generato automaticamente, con la stessa struttura delle ancore della §7.6 (`after`/`until`), salvato nella memoria (§29, tabella `format_template`).
- **Quando nasce.** Alla conferma di una bozza che **non** era stata compilata da un profilo verificato, se l'utente ha confermato o corretto importo, direzione e (se c'è) controparte. Serve il testo mascherato della bozza (§26.4).
- **Come si costruisce (deterministico).**
  1. Si cerca nel testo il tratto che vale l'importo confermato (parsing §7.2 su ogni gruppo di cifre; se la valuta confermata non compare attaccata ma compare un prefisso o suffisso stabile di 1–3 lettere, es. `E25.00` di N26, si registra l'**alias di valuta** `E → EUR` per quella fonte).
  2. Ancora sinistra = le ultime 1–3 parole senza cifre prima del tratto; ancora destra = la prima parola o il segnaposto `<eol>`, `<date>`, `<time>` dopo.
  3. Stessa cosa per la controparte (tratto che contiene il nome grezzo che l'utente ha accettato o da cui è partita la rinomina), per l'identificativo (§7.4) e per la data.
  4. `titleKey` = scheletro del titolo (§25.4). Direzione e tipo confermati diventano quelli del formato.
  5. Ancore con cifre, con dati sensibili (§23.9 `containsSensitiveIdentifier`) o più lunghe di 40 caratteri → il formato non si crea.
- **Quando si applica.** Stessa fonte, stesso `titleKey` (o titolo vuoto in entrambi) e tutte le ancore dei campi presenti trovate nel testo. Ogni valore estratto passa gli stessi controlli certi del motore (importo valido, non preceduto da parole di saldo, al massimo 4 cifre di identificativo…).
- **Fiducia.** 1 conferma = `provisional`: compila i campi ma la bozza resta fuori da «Conferma tutti» e mostra «formato imparato». ≥ 2 conferme senza correzioni = `consolidated`. Una correzione di un campo compilato dal formato → `corrections+1` e il ruolo di quel campo viene ricalcolato dalla nuova conferma; 2 correzioni consecutive sullo stesso ruolo → ruolo disattivato. Se le ancore non si trovano più (la banca cambia testo) il formato semplicemente non si applica; dopo 90 giorni senza applicazioni viene proposto per la cancellazione.
- **Limiti.** ≤ 20 formati per fonte, ≤ 300 in totale; oltre si elimina quello usato meno di recente fra i `provisional`.

### 26.3 Regole certe aggiunte al motore generico (valgono senza memoria)
- **Importo addebitato vs originale**: con due importi in valute diverse e un'ancora `charged` (lessico) si propone quello addebitato; senza ancora → `ambiguous`.
- **Più identificativi dello stesso tipo** (es. Intesa «carta virtuale *5071 rif. carta *5605»): non sono più conflitto automatico se **tutti** risolvono allo stesso conto (§27.3).
- **Controparte con ruolo**: `merchant` (pagamenti), `payee` (beneficiario di bonifico in uscita), `payer` (ordinante di bonifico in entrata). Il ruolo serve allo strato 4 (§28.3).
- **Titolo breve**: dopo `MerchantNameCleaner` si tengono al massimo 3 parole significative (si tolgono forme societarie `spa srl ltd gmbh sa`, indirizzi `via viale piazza`, sigle paese finali); il nome completo resta in `rawMerchant` per la memoria.
- **Commissioni, interessi, bollo**: tipo `fee`/`interest` (nuovi valori di `BankMovementKind`, decodifica tollerante: valore sconosciuto → `unknown`).

### 26.4 Testo conservato per imparare (correzione di §6.3/§12.1)
Per imparare un formato serve il testo al momento della conferma. Si conserva quindi `maskedText` (stesse regole di mascheramento della §13.1: numeri ≥ 12 cifre, IBAN, codici dopo `cvv/otp/pin` sostituiti) **anche** per le bozze `draft`/`incomplete` **non** compilate da un profilo verificato. Si cancella alla conferma (dopo l'apprendimento), allo scarto o dopo **7 giorni**. Mai in sync, mai nei backup, mai nei log. I messaggi `security` non vengono mai conservati (sono scartati prima).

### 26.5 Livelli A, B, C: valutazione onesta
| Livello | Cosa fa | Pro | Contro | Verdetto |
|---|---|---|---|---|
| **A** regole certe + memoria dei formati + memoria delle associazioni | Deterministico, spiegabile, identico su iOS/Android, funziona su ogni telefono, impara dalla prima correzione | Nessun dato esce, test riproducibili, zero costi, nessun errore «inventato» | Il primo messaggio di un formato mai visto può richiedere una correzione | **Si fa. È il sistema.** |
| **B** modello sul telefono come ripiego (Apple Foundation Models, Gemini Nano) | Propone frammenti per i campi che A lascia vuoti, solo testi «Da insegnare»/«Da completare» | Può risparmiare la prima correzione su formati nuovi | Disponibile solo su alcuni telefoni; versioni del modello cambiano con l'OS; non deterministico; non risolve i dati assenti (Nexi «Pull», importo mancante) | **Sperimentale, dopo misura** (§30, gate) |
| **C** modello addestrato da zero | Classificatore/estrattore proprio | Nessuno reale | Servono migliaia di testi etichettati (oggi 3 reali italiani), per 7 lingue, due runtime (Core ML/TFLite), manutenzione e riaddestramento; peggio di A+memoria per un utente singolo | **Scartato** |

**Fin dove arriva A da solo: stima sui campioni della ricerca** (`ricerca-s83-banche.md`; 19 campioni di movimento, per lo più modelli in inglese di 3 neobanche: **non è una statistica**, S-83f0 la trasforma in misura vera).
| Campione | A senza memoria | A dopo 1 correzione per fonte |
|---|---|---|
| UniCredit bonifico in / out (reali) | completa (2/2) | completa + conto verificato |
| Fineco SMS «Autorizzato utilizzo Carta ***2813 Importo: 9,6 EUR…» | completa | completa + carta→conto |
| Intesa SMS carta virtuale *5071 + rif. carta *5605 | importo, verso, esercente; conto da scegliere | completa (§27.3) |
| Revolut «Paid €1.37 at … Balance: €185.03», «You sent», «You've received … from», «refund of» | completa (4/4) | completa |
| Revolut «Payment updated from 1 € to 4 €» | completa se esiste la bozza da 1 €, altrimenti da insegnare | completa |
| Revolut «You spent PLN56.74 …» | da completare (valuta ≠ app) | da completare **per scelta** (S-81) |
| N26 5 modelli con «E25.00» | da completare (importo senza valuta) | completa (alias `E → EUR` appreso una volta vale per tutti e 5) |
| Wise «45.30 GEL spent … That used 15.53 EUR» | completa con l'ancora `charged` (§26.3) | completa |
| Wise «Your transfer of … MYR is now in …» | da completare (valuta) | da completare per scelta |
| BBVA ES «Pago aceptado de … EUR en …», «Purchase of … EUR in …» | completa con lessico es/en | completa |
| **Totale** | **≈ 11/19 (≈ 58 %)** complete | **≈ 17/19 (≈ 89 %)**; i 2 restanti sono valute estere, esclusi per scelta |

Il livello B su questi campioni aggiungerebbe 0–1 casi: gli errori residui sono **dati assenti o scelte di progetto**, non incomprensione del testo. Il suo unico valore realistico è anticipare la prima correzione di un formato nuovo.

---

## 27. Strato 3 · Associazione fonte → conto → identificativo (estende §9.2 e §23.9)

### 27.1 Definizioni
- **Fonte** = `sourceKey` (§23.9): nome dell'app passato da Comandi, pacchetto Android, `wallet` (Apple Wallet), `com.google.android.apps.walletnfcrel` (Google Wallet), canale SMS col nome scelto.
- **Conti collegati alla fonte** (`scope(source)`) = conti attivi con `BankNotificationConnection.enabled` e `connection.source == source` (dato già esistente, scelto dall'utente in Conti) **più** i conti che l'utente ha scelto per quella fonte con «Collega a questa app» (§27.2 passo 5). È la lista da cui si sceglie.
- **Identificativo** = `BankOwnedIdentifier` (tipo + suffisso). Tipi esistenti `card`, `account`, `sourceOnly`; nuovi: `walletCard` (4 cifre lette da Wallet) e `alias` (nome della carta senza cifre passato dal Wallet, normalizzato, ≤ 40 caratteri).
- **Stato del collegamento** (nella memoria, §29.4): `assumed` (presunto, solo Wallet), `observed`, `verified`, `suspended`, `revoked`.

### 27.2 Regole di decisione per un movimento a un solo lato (ordinate)
1. **Prove ambigue** (`evidence.ambiguous`, §23.9) → `conflict`: si sceglie fra `scope(source)`.
2. **Identificativi nel testo con ruolo proprio** (carta, conto «dal tuo conto ••1234»): se tutti risolvono a collegamenti `verified` attivi dello stesso conto → **verificato** (campo precompilato e bloccato, «Gestisci associazione»). Se risolvono a conti diversi → `conflict`.
3. Identificativo presente ma **senza collegamento verificato**:
   - un solo collegamento `observed`/`assumed` → **probabile** (precompilato, non bloccato);
   - `scope(source)` ha **un solo conto** → **probabile** con domanda in linea «La carta ••2813 è di *Conto UniCredit*?» [Sì] → collegamento `verified`;
   - `scope(source)` ha **più conti** → scelta fra quei conti (ordinati dalla memoria, §29.5), con «Ricorda ••2813 per questo conto» acceso → `verified`;
   - `scope(source)` vuoto → scelta fra tutti i conti attivi con «Collega questo conto a <fonte>» acceso.
4. **Nessun identificativo**:
   - `sourceOnly` verificato attivo e non sospeso (regola esplicita esistente) → verificato;
   - `scope(source)` con **un solo conto** → **probabile** («unico conto collegato a <fonte>»: la banca può avere conti non presenti in Bucktrail, quindi mai bloccato);
   - più conti → scelta fra `scope(source)` senza preselezione; la memoria ordina la lista;
   - nessun conto → scelta fra tutti i conti attivi.
5. Sempre disponibile «Un altro conto…» (tutti i conti attivi, mai Contanti/Portafoglio come ripiego): la scelta, se confermata con l'interruttore acceso, aggiunge il conto a `scope(source)`.
6. Conto archiviato o cancellato: mai proposto; i collegamenti verso di esso restano ma non si applicano.
7. **Bonifici**: un identificativo nel ruolo di controparte (IBAN del beneficiario o dell'ordinante) **non** è un identificativo proprio; serve solo allo strato 4 (§28.3).
8. **Contraddizione**: se l'utente conferma un conto diverso da quello di un collegamento `verified`, il collegamento passa `suspended` e la prossima bozza con quell'identificativo chiede di nuovo (risposta → `verified` del conto scelto, l'altro `revoked`).

### 27.3 Più identificativi nella stessa notifica
Se compaiono più suffissi dello stesso tipo e **tutti** hanno un collegamento `verified` allo **stesso** conto → verificato (es. carta virtuale e carta madre). Se almeno uno è sconosciuto: «probabile» verso il conto degli altri, e alla conferma l'utente può insegnare il suffisso sconosciuto («Ricorda anche ••5071»). Se puntano a conti diversi → conflitto (regola esistente).

### 27.4 Wallet (Apple Wallet e Google Wallet)
- **Collegamento immediato.** In Conti → conto → «Pagamenti col telefono (Wallet)»: interruttore. Acceso, crea per ogni identificativo `card` verificato del conto un `walletCard` con lo stesso suffisso in stato `assumed` (Matteo ha verificato con UniCredit e Revolut che le 4 cifre mostrate dal Wallet coincidono; per altre banche il Wallet può mostrare il numero del dispositivo, diverso). Campo modificabile «Ultime 4 cifre nel Wallet» per inserirle a mano.
- **Ingresso.** iOS: l'intent Wallet passa la carta in un campo strutturato `instrumentHint` dell'envelope (nuovo, facoltativo) invece di comporla nel corpo; se `instrumentHint` termina con 4 cifre → `walletCard`, altrimenti `alias`. Android: il testo della notifica Google Wallet passa dallo strato 2; le cifre dopo `••`/`****` sono `walletCard`.
- **Risoluzione.** Come §27.2 con fonte `wallet`/Google Wallet: `assumed` vale **probabile** (mai bloccato) finché non è verificato.
- **Verifica col primo pagamento vero.** Quando una bozza Wallet e una bozza della banca formano un possibile doppione (§8.2: stesso verso, stesso importo al centesimo, ≤ 6 ore) e la bozza banca è risolta `verified` al conto X:
  - suffisso Wallet `assumed` verso X → diventa `verified` (nessuna domanda);
  - suffisso Wallet diverso da quello della carta → domanda «Nel Wallet la carta ••9876 è la carta ••1234 di *X*?» [Sì] → `walletCard 9876 → X verified`; [No] → nessun collegamento;
  - `assumed` verso Y ≠ X → conflitto mostrato su entrambe le bozze.
- **Doppioni Wallet + banca** (estende §8.2, resta N12 «mai fusione automatica»): un'unica scheda «Stesso pagamento visto da Wallet e da <banca>» con azione predefinita **«Tieni uno solo»**: resta la bozza della banca (più dati), che eredita l'esercente del Wallet se il suo è vuoto; l'altra diventa `duplicateOf`. «Sono due pagamenti» le separa. Le due bozze sono escluse da «Conferma tutti» finché la scheda è aperta. Con importi diversi (preautorizzazione carburante) solo «possibile doppione» se esercente e suffisso coincidono.
- **Wallet senza avviso della banca** (banca che non notifica): bozza normale. Wallet che scatta su pagamenti rifiutati (ricerca §4): non rilevabile; resta una bozza scartabile (scritto nella guida).
- Le bozze Wallet non partecipano mai all'abbinamento dei trasferimenti (§28).

### 27.5 Cosa si impara (passa alla memoria, §29)
| Evento confermato | Collegamento | Stato |
|---|---|---|
| Risposta «Sì» a «La carta ••X è di Y?» o scelta con «Ricorda» acceso | `(source, kind, suffix) → conto` | `verified` |
| Scelta di un conto con identificativo presente e «Ricorda» spento | — (solo quella bozza) | — |
| Conferma di un «probabile» senza cambiarlo | rinforzo (`confirmations+1`) | invariato |
| Scelta di un conto per una fonte senza identificativo | `source → conto` uso (ordina la lista) | `observed` |
| Wallet accoppiato a banca verificata | `walletCard → conto` | `verified` |

---

## 28. Strato 4 · Trasferimenti tra conti propri su app diverse (estende §23.7–23.8)

### 28.1 Principio
Le banche non scrivono «da X a Y». Un trasferimento fra app diverse si **deduce** da due avvisi di verso opposto. Risultato: **una sola bozza** «Trasferimento · UniCredit → Revolut · 100,00 €», da confermare, salvata con il percorso esistente `confirmOwnTransfer` (due scritture con lo stesso gruppo, §23.7). L'accorpamento per soli importo e orario resta **escluso come fusione** (decisione 2026-12-04): senza indizi diventa solo un **suggerimento** che decide l'utente.

### 28.2 Candidati (tutte le condizioni)
1. Lato **uscita** D1: verso `out`, tipo `transferOut`, `cardPayment` (ricariche via carta), `unknown` con controparte; lato **entrata** D2: verso `in`, tipo `transferIn`, `incomeOther`, `topUp`/ricarica, `unknown` con controparte. Nessuno dei due è Wallet, `pending` di preautorizzazione, doppione aperto, già in una coppia o con coppia rifiutata con l'altro.
2. **Fonti diverse**, oppure stessa fonte con conti risolti diversi (il giroconto nella stessa banca con parole esplicite resta il percorso §23.8).
3. **Conti**: D1 risolto (verificato o probabile) a un conto proprio A, D2 a B, A ≠ B. Un lato non risolto con `scope(source)` non vuoto resta candidato (l'utente sceglie il conto).
4. **Importo**: stessa valuta e stesso importo al centesimo → `exact`. Importi diversi solo se uno dei due testi dichiara commissione o cambio e la differenza è ≤ max(2,00, 2 %) → `approx` (mai T1). Valute diverse → nessun abbinamento (S-81). Importo mancante su un lato → nessun abbinamento (salvo stesso riferimento qualificato).
5. **Tempo**: se uno dei due testi ha un marcatore istantaneo (`istantaneo`, `instant`, `immediato`, `sofort`, `inmediata`, `instantané`, ricarica/top-up) → |t1 − t2| ≤ **30 minuti**; altrimenti D2 fra **t1 − 30 minuti** e **t1 + 96 ore** (bonifico ordinario: fino a D+1 lavorativo, più fine settimana; i festivi lunghi restano fuori: suggerimento manuale).
6. **Unicità**: per D2 esiste un solo D1 candidato e viceversa. Con più candidati → lista «Quale di questi?» senza fusione.

### 28.3 Indizi che i due lati sono lo stesso denaro (servono per T1)
Almeno uno fra:
- stesso riferimento qualificato (TRN/CRO/E2E, §23.8) → il più forte;
- la controparte di un lato è **l'utente stesso**: nome appreso come `selfName` (§29.2), o «a te stesso/to yourself/own account»;
- la controparte di un lato è l'**istituto dell'altro lato** (es. «ben. TRADE REPUBBLIC» e l'altro avviso arriva dall'app Trade Republic; «REVOLUT**TOPUP» e avviso Revolut): confronto fra controparte normalizzata e `sourceLabel`/alias della fonte dell'altro lato;
- un identificativo nel ruolo di controparte corrisponde a un collegamento `verified` del conto dell'altro lato (IBAN ••5678 del conto B nel bonifico in uscita da A);
- coppia appresa: la memoria ha un `transferPair A → B` confermato con la stessa controparte normalizzata.
**Indizi contrari** (bloccano anche T2): controparte riconosciuta come persona diversa dall'utente (alias di una persona delle spese divise, o controparte con storico di spese/entrate normali), oppure coppia rifiutata dall'utente con la stessa controparte negli ultimi 90 giorni.

### 28.4 Livelli di proposta
| Livello | Condizioni | Cosa vede l'utente | Azioni |
|---|---|---|---|
| **T1 · fusa** | candidati `exact` + ≥ 1 indizio, nessun indizio contrario | Una scheda «Trasferimento tra i tuoi conti» con i due conti, importo, data dell'uscita, motivo («stesso riferimento», «beneficiario: Trade Republic») | **Conferma** · **Separa** · modifica conti/data |
| **T2 · suggerita** | candidati senza indizi (o `approx`), nessun indizio contrario | Le due bozze restano separate e collegate da «Sembra un trasferimento tra i tuoi conti» | **Sì, è un trasferimento** (→ T1) · **No, sono due movimenti** |
| **nessuna** | condizioni non soddisfatte o indizio contrario | Due bozze normali | Il passaggio manuale a «Trasferimento tra conti» resta (§23.8) |

### 28.5 Ordine di arrivo, fusione, annullamento
- L'abbinamento si calcola **ad app aperta** (passo 7 §6.1) a ogni ricarica della cassetta, e non nel processo di ricezione. È idempotente: stessa coppia → stesso `pairId = stableID("bank-pair|" + min(id1,id2) + "|" + max(id1,id2))`.
- La coppia sta nella cassetta (`transferPairs`, §31). Fusa = una scheda; le due bozze sono nascoste dietro di essa e non confermabili da sole.
- **Separa** (prima della conferma) → coppia `rejected`, le bozze tornano normali e quella coppia non viene più proposta.
- Una delle due bozze scartata, scaduta o confermata altrove → coppia sciolta.
- **Conferma** → `confirmOwnTransfer` con `groupID` = quello del riferimento se presente (§23.8), altrimenti `stableID("bank-transfer-pair|" + pairId + "|" + debit + "|" + credit)`; le due bozze → `confirmed` con `linkedTransactionId` dei due lati. Una conferma ripetuta ritrova le stesse scritture (idempotente, come §23.5).
- **Annullamento dopo la conferma**: si cancella il trasferimento da Movimenti (percorso esistente); le bozze restano `confirmed` (nessuna nuova proposta).

### 28.6 Primo lato già confermato, movimenti già presenti
- **Primo lato già registrato come spesa/entrata E** (dalla cassetta o a mano) e arriva l'altro lato: la nuova bozza mostra «Forse è il trasferimento di *E* del 3/12». Azione **«Trasforma in trasferimento»** (solo su tocco, con «Annulla»): in un unico salvataggio si crea la coppia e si cancella E con il percorso di cancellazione esistente. **Non offerta** se E è in una spesa divisa, è un'occorrenza di ricorrenza, ha allegati o è stato modificato da un altro dispositivo dopo la conferma: lì solo «Registra come entrata/uscita» o «Collega a *E*» (nessun nuovo movimento). Da approvare da Matteo (domanda 3).
- **Trasferimento manuale già registrato** A → B con lo stesso importo entro la finestra §28.2.5: «Collega avviso» (§23.8) esteso anche senza riferimento, come possibile corrispondenza da confermare.
- **Doppioni**: il rilevamento dei doppioni (stesso verso) gira **prima** dell'abbinamento (verso opposto); una bozza con doppione aperto non entra in coppia.
- **Un solo avviso** (l'altra banca non notifica): resta spesa/entrata. Se la memoria ha un `transferPair` con la stessa controparte, la bozza mostra «L'ultima volta era un trasferimento verso *Conto TR*» con il pulsante che apre la modalità trasferimento precompilata.
- **Regolamento carta di credito** (§0.1 e §23.9): l'avviso del conto con `settlement` + conto carta esistente in Bucktrail → suggerimento T2 verso il conto carta anche con un solo avviso; mai fusione automatica.
- **Commissione** (`approx` con commissione dichiarata): la scheda propone importo accreditato per il trasferimento e la differenza come spesa separata sul conto di uscita (interruttore «Registra la differenza come commissione», predefinito da domanda 4).

---

## 29. Strato 5 · Memoria di sistema S-83n (completa §22.3, §22.6, §22.7)

### 29.1 Architettura
- **Un servizio per piattaforma**: iOS `MoneyTracker/Memory/MemoryService.swift` (+ `MemoryStore.swift` su SQLite di sistema `sqlite3`, nessuna dipendenza esterna); Android `com.bucktrail.android.memory` (`MemoryService.kt`, `MemoryStore.kt` su `SQLiteOpenHelper` del framework). **Stesso file di schema** `memory-schema-v1.sql` (copie identiche, test di uguaglianza come per i vettori).
- **Un file per account**: `memory-v1-<scope>.sqlite`, `scope` = primi 16 caratteri esadecimali di SHA-256(`"bucktrail-memory|" + id utente`), oppure `local` senza login. Modalità demo: **nessuna memoria** (letture vuote, scritture ignorate).
- **Posizione**: iOS nel container App Group accanto alla cassetta, protezione `SQLITE_OPEN_FILEPROTECTION_COMPLETEUNTILFIRSTUSERAUTHENTICATION`, `isExcludedFromBackup`; Android `noBackupFilesDir` + esclusione in `data_extraction_rules`/`backup_rules`.
- **Un solo scrittore**: l'app in primo piano. L'intent iOS e il listener Android aprono in **sola lettura logica** (solo `SELECT`, `busy_timeout` 200 ms): se il file è occupato o assente si prosegue senza memoria (lo strato 2 funziona lo stesso). WAL attivo.
- **Fonte di verità**: conti, categorie, movimenti, persone e crediti restano in SwiftData/Room. La memoria contiene solo collegamenti e indici, riferiti per **ID stabili**, risolti al momento dell'uso (rinominare non rompe nulla; archiviare/cancellare rende il collegamento inapplicabile).
- **Nessuna modifica** a SwiftData/Room/Sync/Auth/Export. Il file di memoria non entra in backup v2, CSV, PDF né in sync.

### 29.2 Inventario dei segnali (chi scrive, chi legge)
| # | Segnale (relazione) | Scritto da (solo dopo conferma/scelta esplicita) | Letto da | Tipo |
|---|---|---|---|---|
| S1 | identificativo → conto (`card`, `account`, `walletCard`, `alias`, `sourceOnly`) | cassetta, Conti collegati | strato 3, Conti collegati | grafo (stato) |
| S2 | fonte → conto (uso) | cassetta | strato 3 (ordine della lista) | grafo (contatori) |
| S3 | controparte → nome breve (alias di titolo) | cassetta (rinomina), modulo manuale (rinomina di un suggerimento) | cassetta, manuale, Siri | grafo |
| S4 | controparte + verso → categoria | cassetta (correzione), modulo manuale, Siri (scelta finale) | cassetta, manuale, Siri | grafo |
| S5 | controparte → conto abituale (uso) | cassetta, manuale | manuale (ordine conti), Siri | indice ricostruibile |
| S6 | formato appreso della fonte | cassetta (conferma) | strato 2 | tabella `format_template` |
| S7 | segnatura da ignorare | cassetta («Ignora messaggi come questo») | strato 1 | tabella `ignore_signature` |
| S8 | `selfName` (nome dell'utente come titolare) | risposta «Sì, sono io» su un trasferimento | strato 4 | grafo |
| S9 | coppia di trasferimento A → B (+ controparte) | conferma di un trasferimento dalla cassetta o manuale | strato 4, modulo trasferimento (coppia frequente) | grafo |
| S10 | controparte → persona delle spese divise (alias) | conferma di un rimborso collegato a un credito | cassetta (proposta del credito), spese divise | grafo |
| S11 | controparte → ricorrenza attesa | «È la rata di *R*» confermato | cassetta (§8.3 esteso), ricorrenze (solo consultazione) | grafo |
| S12 | storico per controparte: categoria, conto, importi tipici, frequenza | **ricostruito** dai movimenti salvati (manuali, importati, sincronizzati) | manuale (suggerimenti), Siri (`IntentCategoryMenu`), cassetta | indice ricostruibile |
| S13 | frase Siri → categoria/conto | scelta finale nel dialogo guidato Siri | Siri | grafo |

Non entrano mai: testo integrale delle notifiche, OTP, numeri completi, note libere, audio/trascrizioni, saldi, aggregati, dati dello scenario «E se», dati demo.

### 29.3 Schema SQL v1 (`memory-schema-v1.sql`)
```sql
PRAGMA user_version = 1;
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);           -- scope, created_at, legacy_import_v1
CREATE TABLE node(id INTEGER PRIMARY KEY, kind TEXT NOT NULL,            -- source|identifier|counterparty|self|ledger_account|category|person|recurring|phrase
  key TEXT NOT NULL, scope TEXT NOT NULL DEFAULT '', label TEXT,           -- key normalizzata; ledger_*: UUID; mai valori sensibili
  created_at INTEGER NOT NULL, UNIQUE(kind, key, scope));
CREATE TABLE edge(id INTEGER PRIMARY KEY, from_id INTEGER NOT NULL REFERENCES node(id) ON DELETE CASCADE,
  to_id INTEGER NOT NULL REFERENCES node(id) ON DELETE CASCADE, rel TEXT NOT NULL,  -- identifies|uses_account|titled|categorized|pays_with|self|transfer_pair|alias_of_person|expected_as|phrase_for
  context TEXT NOT NULL DEFAULT '',                                         -- es. "dir=out", "source=unicredit"
  state TEXT NOT NULL,                                                      -- assumed|observed|verified|suspended|revoked
  confirmations INTEGER NOT NULL DEFAULT 0, corrections INTEGER NOT NULL DEFAULT 0, contradictions INTEGER NOT NULL DEFAULT 0,
  first_at INTEGER NOT NULL, last_at INTEGER NOT NULL, origin TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1,
  UNIQUE(from_id, rel, context, to_id));
CREATE INDEX edge_from ON edge(from_id, rel, state);
CREATE TABLE evidence(id INTEGER PRIMARY KEY, edge_id INTEGER NOT NULL REFERENCES edge(id) ON DELETE CASCADE,
  event_id TEXT NOT NULL, kind TEXT NOT NULL,                               -- confirm|correct|contradict|revoke|legacy
  at INTEGER NOT NULL, void INTEGER NOT NULL DEFAULT 0, UNIQUE(edge_id, event_id));
CREATE TABLE format_template(id INTEGER PRIMARY KEY, source_key TEXT NOT NULL, title_key TEXT NOT NULL,
  spec TEXT NOT NULL,                                                       -- JSON: ancore per ruolo, verso, tipo, alias valuta
  state TEXT NOT NULL, confirmations INTEGER NOT NULL, corrections INTEGER NOT NULL, last_applied_at INTEGER,
  created_at INTEGER NOT NULL, UNIQUE(source_key, title_key, spec));
CREATE TABLE ignore_signature(source_key TEXT NOT NULL, signature TEXT NOT NULL, hits INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL, PRIMARY KEY(source_key, signature));
CREATE TABLE history_index(counterparty_key TEXT NOT NULL, direction TEXT NOT NULL, category_id TEXT, account_id TEXT,
  count INTEGER NOT NULL, last_at INTEGER NOT NULL, amount_mode_cents INTEGER,
  PRIMARY KEY(counterparty_key, direction, category_id, account_id));
```
- `event_id` = `"<transactionId>|<revisione>"` oppure `"<draftId>|confirm"`: la stessa conferma applicata due volte non crea doppia evidenza (vincolo `UNIQUE`).
- Contatori di `edge` ricalcolabili dalle evidenze non `void` (funzione di riparazione eseguita all'apertura se `meta.dirty = 1`).
- Migrazioni: script numerati `memory-migration-v1-to-v2.sql`, condivisi, applicati in transazione; `user_version` più alto di quello noto → memoria aperta **disattivata** (niente scritture, nessun crash).

### 29.4 Apprendimento (scrittura) — regole
1. Si impara **solo dopo** che il salvataggio del movimento è riuscito (prima SwiftData/Room, poi memoria). Se la memoria fallisce il movimento resta valido.
2. **Recupero**: la cassetta è il giornale. All'apertura, ogni bozza `confirmed` con `learnedAt == nil` viene ri-appresa (idempotente per `event_id`), poi `learnedAt` = ora. Per i flussi manuali l'apprendimento è implicito tramite l'indice S12, ricostruibile.
3. Si impara **per campo**, solo ciò che l'utente ha deciso: cambiare solo il conto non insegna il titolo (§22.3).
4. Una conferma senza cambiamenti **rinforza** (`confirmations+1`) ma non crea un collegamento `verified` nuovo.
5. Non si impara da: scarti, OTP, bozze abbandonate, salvataggi falliti, ripetizioni, dati demo, «E se», ricezioni da sync (che aggiornano solo S12), importazioni (solo S12 con provenienza `import`).
6. **Annulla** subito dopo una conferma (azione «Annulla» dell'app) → evidenze di quell'`event_id` `void` e contatori ricalcolati. Una cancellazione successiva del movimento **non** disimpara (la conoscenza «Esselunga → Spesa» resta valida). Chiarimento di §22.3, vedi §34.

### 29.5 Fiducia (nessun punteggio mostrato all'utente)
- `verified`: scelta esplicita dell'utente. Precompila; per il conto anche blocca (con «Gestisci»).
- `assumed`: solo Wallet (§27.4). Vale «probabile».
- `observed`: visto/usato, non scelto esplicitamente. Ordina le liste, non precompila campi essenziali.
- **Probabile consolidato** (ammesso in «Conferma tutti»): `verified`, oppure `observed` con ≥ 3 conferme, 0 contraddizioni e ultima conferma negli ultimi 180 giorni. Vale anche per il conto «unico conto collegato alla fonte» (§27.2.4) dopo 3 conferme senza correzioni.
- **Contraddizioni**: conto → `suspended` alla prima (si richiede); categoria e titolo → vince l'ultima correzione esplicita (il vecchio collegamento torna `observed`).
- **Ordine dei candidati**: `verified` > consolidato > `observed` per data dell'ultima conferma > numero di conferme > alfabetico.
- **Recenza**: nessun oblio automatico dei `verified` (sono configurazione dell'utente); gli `observed` non usati da 18 mesi vengono potati per primi quando si supera il limite.

### 29.6 Dimenticare, correggere, azzerare, vedere
- **Impostazioni → Automazioni → «Cosa ha imparato Bucktrail»** con sezioni: *Conti e carte* (= Conti collegati esistente, esteso con Wallet e stati), *Nomi e categorie* (= «Nomi memorizzati» esteso: esercente → nome → categoria), *Formati delle banche* (per fonte: «3 formati imparati», elimina), *Messaggi ignorati* (con conteggio, «Smetti di ignorare»), *Trasferimenti frequenti* (coppie A → B), *Persone* (alias delle spese divise), *Il tuo nome* (`selfName`). Ogni riga: cosa, perché («imparato il 3/12 da una tua correzione»), elimina. Nessun dato grezzo.
- **Elimina** un collegamento → `revoked` (lapide): le vecchie evidenze non lo ricreano; una nuova scelta esplicita sì.
- **«Dimentica tutto»** (con conferma) → chiude e cancella il file della memoria dell'account corrente e lo ricrea vuoto; la cassetta e i movimenti non si toccano; l'indice S12 si ricostruisce dallo storico.
- **Cambio account** → si apre il file dell'altro scope; nulla trapela. **Elimina account / Cancella tutti i dati** → si cancella anche il file di memoria (aggancio nello stesso punto della cassetta, §6.3).
- Mockup obbligatorio prima del codice dell'interfaccia (task S-83u0), stile Sentiero, colori adattivi.

### 29.7 Prestazioni e dimensioni
- Limiti: ≤ 20 000 nodi, ≤ 50 000 archi, ≤ 20 evidenze per arco (le più vecchie si compattano in contatori), ≤ 300 formati, ≤ 500 segnature. Obiettivo file < 10 MB. Oltre i limiti si potano prima gli `observed` meno recenti, mai `verified`/`revoked`.
- Tempi (iPhone 18 Pro / Android medio): risoluzione di una bozza < 20 ms; lettura nell'intent < 50 ms o si salta; ricostruzione di S12 con 10 000 movimenti < 2 s **fuori dal thread principale** (iOS: contesto di sola lettura in background con copie dei valori; Android: `Dispatchers.IO`), eseguita alla prima apertura, dopo import/ripristino e quando il numero di movimenti o il massimo `updatedAt` cambiano.
- Ogni scrittura è una transazione SQLite breve.

### 29.8 Migrazione dei dati veri (il telefono di Matteo ha dati reali)
- Nessuna modifica allo schema SwiftData/Room. Il nuovo file nasce vuoto.
- **Import una tantum** (flag `meta.legacy_import_v1`): `bank-account-links-v1.json` → S1 (stessi stati: `verified`/osservazioni), `merchantMemory` → S3+S4, `userRules` → S4 per fonte/parola, `accountConnections` restano dov'erano (sono la configurazione di `scope`). I file legacy restano **intatti e letti in sola lettura** per una versione (ripiego se il file nuovo è illeggibile); si eliminano in un task successivo solo con l'ok di Matteo.
- Dopo l'import, Conti collegati legge e scrive tramite il servizio; `BankAccountDirectory.resolve` resta una **funzione pura** con la stessa firma (riceve `[BankAccountLink]` prodotti dal servizio): i test esistenti restano validi.
- Prova di migrazione obbligatoria su una **copia** dei file reali (forniti da Matteo con backup esportato, §18) prima di installare la COCI; file corrotto → rinominato `.corrupt`, si riparte dall'import legacy.

### 29.9 Sincronizzazione fra dispositivi (da decidere separatamente, domanda 5)
| Opzione | Cosa | Costo/rischio | Consiglio |
|---|---|---|---|
| A · Solo locale | Ogni dispositivo impara da sé; S12 si ricostruisce dai movimenti sincronizzati, quindi categorie e nomi abituali «arrivano» già | Si perdono S1/S6/S7/S8 cambiando telefono | **Ora** |
| B · Esporta/importa memoria | File cifrato dentro il backup v2 | Tocca Export (zona protetta) | Solo se cambia telefono |
| C · Sync E2E su Supabase | Tabella archi con ultima scrittura vincente + lapidi | Tocca Sync/Auth, SQL, collaudo separazione utenti | Solo se usa due dispositivi con notifiche |

### 29.10 Parità iOS/Android e vettori condivisi
- `memory-vectors-v1.json`: sequenze di eventi (`confirm`, `correct`, `revoke`, `undo`, `switchAccount`, `forgetAll`) e domande con risposta attesa (`suggestAccount`, `suggestCategory`, `suggestTitle`, `pairTransfer`). Eseguite identiche da `MemoryServiceTests` (iOS) e `MemoryServiceTest` (Android).
- `bank-association-vectors-v1.json` (strato 3 + Wallet) e `bank-transfer-pair-vectors-v1.json` (strato 4) nello stesso formato.
- `bank-notification-vectors-v1.json` esistente: **si aggiungono** casi, non si modificano quelli esistenti.

---

## 30. Livello B · Modello sul telefono (sperimentale, con soglia di ingresso)

### 30.1 Cosa è davvero disponibile (verificato il 2026-12-06)
- **Apple Foundation Models**: `SystemLanguageModel` gira **sul dispositivo** (AFM Core 3 mld parametri, contesto 4–8K; AFM Core Advanced su iPhone 18 Pro con iOS 27). Disponibile su iPhone 15 Pro e successivi; non su modelli più vecchi (`.deviceNotEligible`); può essere temporaneamente non pronto (`.modelNotReady`). La versione del modello cambia con gli aggiornamenti di iOS (vanno ritestati i prompt). Esiste anche `PrivateCloudComputeLanguageModel`, che **gira sui server Apple**: **vietato** (il testo non deve uscire dal telefono) — nessuna capability/entitlement PCC nel progetto e test statico che il simbolo non compaia. Fonti: [Detecting available Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models).
- **Gemini Nano (ML Kit GenAI Prompt API, AICore)**: elaborazione locale («input, inference, and output data is processed locally»), solo su dispositivi Gemini Nano 2/3/4 (elenco limitato, in parte Pixel 9/10, alcuni Samsung/Honor/Motorola), quota per app, e **solo con l'app in primo piano** (`BACKGROUND_USE_BLOCKED` in background, anche con servizio in primo piano). Fonti: [ML Kit GenAI overview](https://developers.google.com/ml-kit/genai), [Prompt API alpha](https://android-developers.googleblog.com/2025/10/ml-kit-genai-prompt-api-alpha-release.html).
- Conseguenza: il modello può girare **solo ad app aperta** (passo 7 §6.1), mai nell'intent o nel listener. Su telefoni non idonei vale il livello A identico (parità garantita dal fatto che A è completo da solo).

### 30.2 Contratto
- **Ingresso**: solo il `maskedText` (§26.4, ≤ 1 000 caratteri) di voci `teach`/`incomplete`; nessun nome di conto, nessuna memoria, nessun'altra notifica. Temperatura 0/decodifica greedy. Output strutturato (Apple: tipo `@Generable`; Android: JSON con schema nel prompt): `{isMovement, amountText, currencyText, direction, counterpartyText, last4Text, dateText}`.
- **Controlli certi sull'uscita** (un campo che non li passa viene scartato):
  1. ogni `…Text` deve essere una **sottostringa esatta** del testo d'ingresso normalizzato;
  2. `amountText` deve essere letto da `AmountParser` e coincidere con uno dei candidati deterministici, non preceduto da parole di saldo/plafond/commissione; la valuta la decide il parser, non il modello;
  3. `direction` accettata solo se il testo contiene almeno una parola del lessico di quel verso o un segno esplicito;
  4. `last4Text` deve rispettare il formato degli identificativi mascherati (§7.4);
  5. `isMovement = false` non scarta mai: la voce resta «Da insegnare», raggruppata in fondo.
- I campi compilati hanno provenienza `model`: la bozza mostra «suggerito dal modello del telefono», resta fuori da «Conferma tutti», il conto non viene mai deciso dal modello. Alla conferma la memoria impara un **formato** (§26.2) come per qualunque altra conferma: il modello serve al massimo una volta per formato.
- Budget: ≤ 10 voci per apertura, ≤ 2 s ciascuna, in sequenza, annullate quando l'app va in background. Interruttore «Aiuto del modello sul telefono (sperimentale)» spento di serie.

### 30.3 Soglia di ingresso (gate) per costruirlo
Si costruisce S-83ai **solo se** dopo S-83f1 e almeno 4 settimane di S-83v: ≥ 10 % degli avvisi di movimento reali finisce «Da insegnare/Da completare» per **formato non capito** (non per dato assente o valuta), e una prova su campioni tenuti fuori mostra 0 importi sbagliati accettati dopo i controlli. Altrimenti non si fa.

---

## 31. Strutture dati (modifiche, tutte compatibili all'indietro)

| Dove | Cambiamento | Compatibilità |
|---|---|---|
| `BankNotificationEnvelope` (iOS/Android) | `instrumentHint: String?` (Wallet) | facoltativo |
| `BankMovementKind` | `fee`, `interest`, `topUp` | decodifica tollerante: sconosciuto → `unknown` |
| `BankAccountIdentifierKind` | `walletCard`, `alias` | come sopra |
| `BankDraftItem` | `fieldOrigins: [String: String]?` (campo → provenienza), `accountConfidence: String?` (`verified`/`probable`/`chosen`/`unknown`), `counterpartyRole: String?`, `maskedText: String?` (§26.4), `templateId: Int64?`, `pairId: String?`, `rejectedPairIds: [String]?`, `learnedAt: Int64?` | tutti facoltativi; bozze vecchie si leggono come prima |
| `BankInboxSnapshot` | `transferPairs: [BankTransferPair]?` con `{id, debitDraftId, creditDraftId, tier: fused|suggested, reason, state: proposed|fused|rejected|confirmed, createdAt}` | facoltativo |
| `BankAccountLink` | `state` (sostituisce `verified: Bool` nella memoria; nel tipo resta `verified` derivato per i chiamanti esistenti) | adattatore nel servizio |
| File nuovi | `memory-schema-v1.sql`, `bank-lexicon-v1.json`, `memory-vectors-v1.json`, `bank-association-vectors-v1.json`, `bank-transfer-pair-vectors-v1.json` | copie identiche iOS/Android |
Android: stessi campi in `BankInboxCodec` (decodifica tollerante già usata).

---

## 32. Casi di accettazione (vettori condivisi iOS/Android)

Formato: ingresso → uscita attesa. «Fonte X (1 conto)» = `scope(X)` contiene un solo conto. Tutti girano anche con memoria vuota salvo dove indicato.

**Classificazione**
| # | Ingresso | Uscita attesa |
|---|---|---|
| C01 | «Il tuo codice OTP è 482913. Non condividerlo» | scarto `security`, nulla salvato |
| C02 | «Conferma il pagamento di 49,90 € su AMAZON» | scarto `security` |
| C03 | «Nuovo accesso da un nuovo dispositivo» | scarto `security` |
| C04 | «Pagamento di 25,00 € rifiutato» | scarto `declined` |
| C05 | «Estratto conto di novembre disponibile» | scarto `document` |
| C06 | «È disponibile la contabile del bonifico disposto di 100,00 €» | `teach`/`incomplete` (documento con importo di movimento) |
| C07 | «Ricevi 50 € di cashback se attivi la carta entro il 31/12» | scarto `marketing` |
| C08 | «Ti ricordiamo che il 05/12 verrà addebitato 9,99 €» | scarto `reminder` |
| C09 | «Saldo disponibile: 1.250,00 €» | scarto `balance` |
| C10 | «Questa settimana hai speso 340 €» | scarto `balance` |
| C11 | «Luca ti ha chiesto 20,00 €» | scarto `request` |
| C12 | «Carta bloccata temporaneamente» | scarto `security` |
| C13 | «Aggiorna l'app per continuare» | scarto `noise` |
| C14 | «Pagamento di 12,00 € presso BAR SPORT» | bozza uscita 12,00 |
| C15 | «Commissione tenuta conto 2,00 €» | bozza uscita, tipo `fee` |
| C16 | «Accredito interessi 0,35 €» | bozza entrata, tipo `interest` |
| C17 | «Movimento 12,00 EUR» (nessuna parola di verso) | `incomplete`, verso da scegliere |
| C18 | «Zahlung von 12,00 € bei REWE» | bozza uscita 12,00 (lessico de) |
| C19 | «12,00 EURのお支払い» | bozza uscita 12,00 (lessico ja, sottostringa) |
| C20 | «Il tuo bonifico di 100 € è in lavorazione» | `pending` (in attesa) |
| C21 | «Exchanged 100 EUR to 108 USD» | `teach` con suggerimento «movimento interno» |
| C22 | Riga 1 «Pagamento 10 € a X», riga 2 «Codice 123456 per confermare» | scarto `security` (messaggio misto) |
| C23 | «Ignora messaggi come questo» su «Novità per te: 3 offerte»; poi «Novità per te: 5 offerte» stessa fonte | scarto `learnedIgnore`, contatore +1 |
| C24 | Come C23 ma il secondo arriva da un'altra fonte | non scartato dalla segnatura |
| C25 | Segnatura appresa che coincide con un OTP | scarto `security` (vince l'ordine) |
| C26 | Testo vuoto | scarto `noise` |

**Estrazione**
| # | Ingresso | Uscita attesa |
|---|---|---|
| E01 | UniCredit reale «…bonifico istantaneo di 10 EUR alle ore 14.03…» | 10,00 EUR, entrata, `transferIn`, ora 14:03 |
| E02 | UniCredit reale «c/c n.xx1234 bonifico di EUR 10.00 … ben. TRADE REPUBBLIC 30/11/26 , 14:08» | 10,00, uscita, conto ••1234 ruolo proprio, controparte `payee` «Trade Repubblic», 30/11/26 14:08 |
| E03 | Fineco SMS «Autorizzato utilizzo Carta ***2813 Importo: 9,6 EUR, per: PEPCO 220135 MONZA» | 9,60, carta ••2813, titolo «Pepco» |
| E04 | Intesa SMS «Hai pagato 5,00 EUR con la carta virtuale *5071 rif. carta *5605 … da ARGENTA…» | 5,00, identificativi ••5071 e ••5605, titolo «Argenta» |
| E05 | N26 «Your payment of E25.00 to AMAZON has been successfully processed.» (memoria vuota) | `incomplete`: importo senza valuta |
| E06 | E05 completata dall'utente con 25,00 EUR; poi «Your payment of E12.50 to LIDL…» | 12,50 EUR, provenienza `template`, «formato imparato», fuori da «Conferma tutti» |
| E07 | E06 confermata senza correzioni, poi terzo messaggio N26 | formato `consolidated`, bozza ammessa in «Conferma tutti» se il conto è certo |
| E08 | Wise «45.30 GEL spent at Glovo. That used 15.53 EUR.» | 15,53 EUR (ancora `charged`) |
| E09 | Revolut «Paid €1.37 at Pd Ramada Balance: €185.03» | 1,37 (saldo escluso) |
| E10 | Revolut «Payment updated from 1 € to 4 €» con bozza da 1 € stesso esercente | bozza aggiornata a 4,00, nota «importo aggiornato» |
| E11 | «Pagamento con carta ••1234 di 23,40 € presso SUPERMERCATO ESSELUNGA SPA VIA ROMA 12 MILANO IT» | titolo «Supermercato Esselunga» (≤ 3 parole), `rawMerchant` completo |
| E12 | Formato appreso, poi la banca cambia testo (ancore assenti) | formato non applicato; motore generico; nessun valore inventato |
| E13 | Formato `provisional` che compila 12,50 ma l'utente corregge in 15,20, due volte | ruolo importo del formato disattivato |
| E14 | «Pagamento di 12,» (troncato) | `incomplete` |
| E15 | «Addebito SDD 45,00 € ENEL ENERGIA» | `directDebit`, titolo «Enel Energia» |
| E16 | Pagamento con due importi in valute diverse senza ancora `charged` | importo `ambiguous`, gli altri campi compilati |

**Associazione e Wallet**
| # | Ingresso | Uscita attesa |
|---|---|---|
| A01 | Fonte UniCredit (1 conto), nessun identificativo | conto UniCredit **probabile**, non bloccato, fuori da «Conferma tutti» |
| A02 | A01 confermata 3 volte senza correzioni | probabile consolidato: ammesso in «Conferma tutti» |
| A03 | Fonte con 2 conti, nessun identificativo | nessuna preselezione; lista = 2 conti, ordinati dalla memoria |
| A04 | Carta ••2813 con collegamento `verified` | conto verificato, bloccato |
| A05 | Carta ••2813 sconosciuta, fonte (1 conto) | probabile + domanda «La carta ••2813 è di *X*?»; «Sì» → `verified` |
| A06 | Carta sconosciuta, fonte (2 conti), «Ricorda» acceso | scelta fra i 2; collegamento `verified` creato |
| A07 | Scelta «Un altro conto…» (conto non collegato) con interruttore acceso | conto aggiunto a `scope(fonte)` |
| A08 | Intesa ••5071 e ••5605 entrambi `verified` sullo stesso conto | verificato |
| A09 | ••5071 e ••5605 verso conti diversi | conflitto, scelta |
| A10 | Collegamento `verified` verso conto archiviato | non proposto; scelta |
| A11 | Fonte senza conti collegati | scelta fra tutti i conti attivi + «Collega a questa app» |
| A12 | Utente conferma conto Y su ••2813 `verified` verso X | collegamento `suspended`; la bozza seguente chiede |
| A13 | Bonifico in uscita con IBAN beneficiario ••5678 | ••5678 non diventa identificativo proprio |
| A14 | Portafoglio primo conto, nessuna prova | nessuna preselezione (regressione §22.8) |
| A15 | `sourceOnly` verificato esplicito (regola esistente) | verificato come oggi |
| W01 | Conto UniCredit con carta ••1234; acceso «Pagamenti col telefono» | `walletCard ••1234` `assumed` |
| W02 | Pagamento Wallet carta «UniCredit ••1234» | conto UniCredit probabile |
| W03 | W02 + avviso UniCredit ••1234 stesso importo entro 6 h | scheda «Stesso pagamento»; `walletCard` → `verified` |
| W04 | Wallet ••9876 + banca ••1234 (verificata su X), stesso importo | domanda «••9876 nel Wallet è la carta ••1234 di X?»; «Sì» → `walletCard 9876 → X verified` |
| W05 | Wallet con carta «Revolut» senza cifre | `alias` imparato alla prima scelta |
| W06 | Wallet 100,00 (carburante) + banca 100,00, poi aggiornamento 42,00 | doppione, poi importo aggiornato |
| W07 | Wallet senza avviso banca | bozza normale |
| W08 | «Tieni uno solo» con banca senza esercente | resta la bozza banca con l'esercente del Wallet; l'altra `duplicateOf` |
| W09 | Wallet importo 0 o vuoto | `incomplete` |
| W10 | Android Google Wallet «€5.00 at Bar · Visa ••1234» | bozza 5,00, `walletCard ••1234` |
| W11 | `walletCard ••1234 assumed → X`, ma la bozza banca abbinata è verificata su Y | conflitto su entrambe |

**Trasferimenti**
| # | Ingresso | Uscita attesa |
|---|---|---|
| T01 | UniCredit uscita 100 € «ben. MATTEO COCI» (`selfName` noto) + Revolut entrata 100 € 2 minuti dopo | T1: una scheda «UniCredit → Revolut 100,00»; conferma → 2 scritture, 1 gruppo |
| T02 | Come T01 senza nomi né riferimenti | T2: due bozze + «Sembra un trasferimento»; «Sì» → T1 |
| T03 | T02 «No, sono due movimenti» | coppia `rejected`, mai più proposta |
| T04 | Entrata 100 € da «LUCA ROSSI» (alias di persona) + uscita 100 € verso «MARIO» | nessuna proposta (indizio contrario) |
| T05 | Due uscite da 50 € e una entrata da 50 € | lista «Quale di questi?», nessuna fusione |
| T06 | Bonifico ordinario: uscita lunedì, entrata mercoledì | proposta (finestra 96 h) |
| T07 | Uscita lunedì, entrata martedì della settimana dopo | nessuna proposta |
| T08 | Marcatore «istantaneo», 3 ore di distanza | nessuna proposta (finestra 30 min) |
| T09 | Entrata arrivata 5 minuti prima dell'uscita | proposta |
| T10 | Uscita già confermata come spesa E; arriva l'entrata | «Trasforma in trasferimento»: E cancellata + coppia creata in un salvataggio; «Annulla» ripristina E |
| T11 | Come T10 ma E è in una spesa divisa | conversione non offerta; solo entrata o «Collega a E» |
| T12 | Trasferimento manuale A → B già registrato ieri, stesso importo | «Collega avviso», nessun nuovo movimento |
| T13 | Stesso TRN sui due avvisi | T1 col `groupID` del riferimento (§23.8) |
| T14 | 100,00 in uscita, 99,00 in entrata, «commissione 1,00» | T2 con importi distinti; opzione commissione 1,00 |
| T15 | 100 EUR in uscita, 108 USD in entrata | nessun abbinamento |
| T16 | Solo uscita UniCredit «ben. TRADE REPUBBLIC», coppia appresa verso conto TR | banner «L'ultima volta era un trasferimento verso *Conto TR*» |
| T17 | Giroconto nella stessa banca con «giroconto» | percorso §23.8 invariato |
| T18 | Coppia fusa, «Separa» | due bozze normali, coppia `rejected` |
| T19 | Coppia fusa, una bozza scaduta | coppia sciolta |
| T20 | UniCredit carta «REVOLUT**TOPUP» 50 € + Revolut «Ricarica di 50 € da carta ••1234» | T1 (indizio istituto) |
| T21 | Conferma ripetuta della stessa coppia | stesse due scritture, nessun doppione |
| T22 | Bozza Wallet di 100 € + entrata Revolut 100 € | nessun abbinamento (Wallet escluso) |

**Memoria**
| # | Ingresso | Uscita attesa |
|---|---|---|
| M01 | Correzione in cassetta «ESSELUNGA» → categoria Spesa; seconda bozza Esselunga | Spesa proposta |
| M02 | Dopo M01, modulo manuale con «Esselunga» e Siri «spesa da Esselunga» | Spesa proposta in entrambi |
| M03 | Categoria Spesa rinominata «Supermercato» | proposta «Supermercato» (stesso ID) |
| M04 | Categoria cancellata | nessuna proposta, si chiede |
| M05 | Conferma e «Annulla» subito | evidenze `void`, nessun apprendimento |
| M06 | Movimento cancellato dopo una settimana | collegamento resta |
| M07 | Cambio account | collegamenti dell'altro account invisibili (file diverso) |
| M08 | Modalità demo | nessuna lettura/scrittura di memoria |
| M09 | «Elimina» un collegamento, poi ri-apertura con la vecchia evidenza | resta `revoked`; una nuova scelta esplicita lo ricrea |
| M10 | «Dimentica tutto» | memoria vuota; cassetta e movimenti intatti; S12 ricostruito |
| M11 | Crash fra salvataggio del movimento e apprendimento | al riavvio ri-appreso una volta sola |
| M12 | Primo avvio con `bank-account-links-v1.json` e `merchantMemory` | import una volta; secondo avvio senza duplicati; file legacy intatti |
| M13 | File di memoria corrotto | `.corrupt`, nuovo file da import legacy, avviso una volta, nessun crash |
| M14 | `user_version` più alto di quello noto | memoria disattivata, app funzionante |
| M15 | 50 000 archi | potatura degli `observed` più vecchi, mai `verified` |
| M16 | Stessi `memory-vectors` su iOS e Android | stesse risposte |
| M17 | Categoria corretta due volte in modo diverso | vince l'ultima correzione |
| M18 | Movimenti ricevuti da sync | S12 aggiornato, nessuna evidenza esplicita |
| M19 | SDD Enel che coincide con l'occorrenza attesa di una ricorrenza | «È la rata di *Luce*?»; nessuna seconda spesa, nessuna regola creata |
| M20 | Bonifico in entrata da «LUCA ROSSI» alias di Luca con credito aperto di 20 € e importo 20 € | proposta «Rimborso di Luca?» su tocco; mai automatico; residuo ricontrollato al salvataggio |
| M21 | Intent iOS con file di memoria bloccato da una scrittura | ricezione prosegue senza memoria entro 200 ms |
| M22 | Scenario «E se» con spese ipotetiche | nessun effetto sui suggerimenti |

**Modello sul telefono (solo se S-83ai viene costruito)**
| # | Ingresso | Uscita attesa |
|---|---|---|
| L01 | Modello spento o non disponibile | esiti identici al livello A |
| L02 | Il modello restituisce un importo che non è nel testo | campo scartato |
| L03 | Il modello sceglie il saldo | scartato (controllo esclusioni) |
| L04 | Voce «Da insegnare», il modello trova esercente e importo validi | `incomplete` con provenienza `model`, fuori da «Conferma tutti» |
| L05 | Il modello dice «non è un movimento» | resta «Da insegnare», in fondo |
| L06 | App in background (Android) | nessuna chiamata |
| L07 | Tempo oltre 2 s | voce saltata |
| L08 | Controllo statico del codice | nessun riferimento a `PrivateCloudComputeLanguageModel` né entitlement PCC |

---

## 33. Rischi e come si misurano

| Rischio | Misura | Soglia / reazione |
|---|---|---|
| Conto sbagliato precompilato | Correzioni di conto su bozze `verified` / totale `verified` (contatore locale, mai inviato) | 0 attese; una correzione sospende il collegamento (§27.2.8) |
| Conto «probabile» sbagliato | Correzioni su `probable` | Se > 1 su 10 per una fonte, la fonte smette di preselezionare (resta l'ordine) |
| Messaggio di movimento scartato | Corpus S-83v: movimenti veri finiti in scarto | 0 nei casi critici; ogni caso diventa vettore |
| Scarto appreso troppo largo | Conteggio `learnedIgnore` per segnatura visibile all'utente | L'utente vede e annulla |
| Formato appreso sbagliato | Correzioni su campi `template` | 2 correzioni consecutive → ruolo disattivato |
| Fusione di trasferimento sbagliata | «Separa» su T1 / T1 proposti | Se > 0 su un indizio, quell'indizio passa a T2 (vettore nuovo) |
| Doppione Wallet/banca non visto | Corpus S-83v con pagamenti Apple Pay | Nuovi vettori |
| Memoria che cresce | Dimensione del file nel pannello «Cosa ha imparato» | Limiti §29.7 |
| Migrazione su dati veri | Prova su copia dei file reali prima della COCI | Bloccante |
| Divergenza iOS/Android | Vettori condivisi e test di uguaglianza dei file | Bloccante in CI notturna |
| Modello che inventa | Controlli §30.2 | Campo scartato; gate §30.3 |
| Privacy | Grep nei log e nei test: nessun testo di notifica in `print/Logger/Log` | Bloccante (collaudo sicurezza) |

---

## 34. Correzioni a sezioni precedenti (annotate qui, testo originale lasciato)

1. **§6.3 e §12.1** «testo solo per `teach`»: ora anche `maskedText` per bozze non compilate da un profilo verificato, cancellato alla conferma o dopo 7 giorni (§26.4).
2. **§0.1 «Conti»** «Nessun ripiego sul primo conto»: resta. Il conto **probabile** perché unico collegato alla fonte (§27.2.4) non è un ripiego: è dentro `scope(fonte)` scelto dall'utente, mai bloccato, fuori da «Conferma tutti» finché non consolidato.
3. **§22.2 punto 3** (messaggi misti recuperabili): un codice di sicurezza in qualunque riga scarta tutto il messaggio (§25.2.2).
4. **§22.3 «Un annullamento invalida l'evidenza»**: vale per «Annulla» subito dopo la conferma; una cancellazione successiva non disimpara (§29.4.6).
5. **§22.6** store SQLite: un solo scrittore (l'app), letture dall'intent/listener senza scritture; i collegamenti di Conti collegati migrano nello store (§29.8).
6. **§23.9** «due suffissi diversi = conflitto»: non più se tutti risolvono allo stesso conto (§27.3).
7. **§8.2** doppioni: resta «mai fusione automatica»; aggiunta l'azione predefinita «Tieni uno solo» per Wallet + banca (§27.4).
8. **DECISIONI 2026-12-04 «si scarta l'accorpamento per importo e orario soli»**: confermata; senza indizi c'è solo il suggerimento T2 (§28.4).

---

## 35. Task proposti (testo per PIANO.md, lo inserisce il capocantiere)

Regole comuni: ramo `redesign-sentiero` → worktree per task (`../MoneyTracker-<task>`); un commit per task; intera suite `MoneyTrackerTests` verde e Android `./gradlew testDebugUnitTest assembleDebug` da `03_CODICE/bucktrail-android`; test UI iOS solo con `.cantiere/strumenti/test-ui-ios.sh`; nessun test esistente modificato (si aggiungono); nessuna modifica a SwiftData/Room/Sync/Auth/Export; `Decimal`/centesimi; colori adattivi; testi nuovi con chiavi `bank_notif_*`/`memory_*` in 7 lingue (bozza it/en, il resto in S-83i2); niente testo di notifica nei log. Vettori: copie identiche iOS (`MoneyTrackerTests/Fixtures/`) e Android (`app/src/test/resources/`) con test di uguaglianza.

| Ordine | ID · titolo | Esecutore | File principali | Fatto quando | Dipende da |
|---|---|---|---|---|---|
| 1 (parallelo) | **S-83f0 · Corpus di misura e baseline** | Copilot · 2 h | vettori esistenti (+casi), `.cantiere/tmp/s83/baseline.md` | I 19 campioni di §26.5 e i negativi della ricerca sono vettori (origine indicata, non «reali» se di terzi); report con esito attuale per campione su iOS e Android | — |
| 1 (parallelo) | **S-83u0 · Mockup** «Cosa ha imparato», bozza con provenienza/probabile, scheda coppia trasferimento, scheda Wallet+banca | Antigravity · 3 h | `.cantiere/tmp/s83/mockup-memoria/` | Matteo approva in APPROVAZIONI | — |
| 2 | **S-83n1 · Memoria base iOS** | Antigravity · 8 h | nuovo `MoneyTracker/Memory/` (`MemoryStore`, `MemoryService`), `memory-schema-v1.sql`, `memory-vectors-v1.json`, adattatore in `BankInboxStore` per i collegamenti, import legacy, «Dimentica tutto» (solo funzione), recupero §29.4.2, S12 ricostruibile | M05–M18, M21, M22 verdi; import legacy provato su copia; `BankAccountDirectoryTests` invariati e verdi; intent senza scritture | — |
| 3 | **S-83n2 · Memoria base Android** | Codex · 7 h | `com.bucktrail.android.memory`, stesso SQL e vettori | Stessi casi e vettori di n1 verdi; file identici | schema e vettori di n1 congelati (primo commit di n1) |
| 4 | **S-83w1 · Associazioni fonte→conto→identificativo + Wallet, iOS** | Antigravity · 8 h | `BankAccountDirectory`, `BankDraftAccounts`, `BankInboxStore`, `RegisterWalletTransactionIntent` (`instrumentHint`), `BankInboxViews` (domande in linea), Conti (interruttore Wallet), `bank-association-vectors-v1.json` | A01–A15, W01–W09, W11 verdi; nessuna preselezione fuori dalle regole §27.2 | n1 |
| 5 | **S-83w2 · Stesso, Android** | Codex · 7 h | `BankAccountIdentity.kt`, `BankInboxStore.kt`, `BankNotifUi.kt`, `BankLinkedAccountsUi.kt` | A01–A15, W01–W11 verdi; vettori identici | n2, w1 |
| 4 (parallelo a w1) | **S-83f1 · Classificazione estesa + formati appresi + «Ignora»** (iOS e Android, motori) | Codex · 10 h | `Engine/BankNotificationEngine|Parsers`, `banknotif/engine/*`, `bank-lexicon-v1.json`, scrittura formati/segnature via servizio memoria | C01–C26, E01–E16 verdi su entrambe; baseline f0 rieseguita e confrontata; profili spenti e accesi | n1, n2, f0 |
| 6 | **S-83g1 · Abbinamento trasferimenti, iOS** | Antigravity · 8 h | `BankTransferDraft`, `BankInboxStore` (`transferPairs`), `BankDraftConfirmationService`, `BankExistingTransactionMatcher`, `BankInboxViews` | T01–T22 verdi; conversione T10 solo se domanda 3 = sì | w1 |
| 7 | **S-83g2 · Stesso, Android** | Codex · 7 h | `BankTransferDraft.kt`, `BankInboxStore.kt`, `BankNotifUi.kt`, `AppViewModel.kt` | T01–T22 verdi; vettori identici | w2, g1 |
| 8 | **S-83u1 · Interfaccia «Cosa ha imparato» iOS + Android** | Antigravity · 8 h | Impostazioni → Automazioni; schermate nuove | Come mockup approvato; elimina/ripristina/«Dimentica tutto»; test UI con app disinstallata | u0 approvato, w1/w2, f1 |
| 9 | **S-83n3 · Riuso della memoria** in manuale, Siri, spese divise/crediti, ricorrenze (solo consultazione) | Antigravity · 8 h | modulo di aggiunta (suggerimenti), `IntentCategoryMenu`/azioni guidate Siri, proposta rimborso, §8.3 esteso | M01–M04, M19, M20 verdi su entrambe | n1, n2, autorizzazione zone (domanda 7) |
| 10 | **S-83i2 · Testi 7 lingue** | redattore · 2 h | cataloghi iOS/Android | Nessuna chiave mancante; stessa terminologia | u1, n3 |
| 11 | **S-83x2 · Collaudo + stress test** (persistenza, concorrenza intent/app, migrazione su copia reale, privacy log) | collaudatore · 4 h | — | Skill `stress-test`; casi §32 rieseguiti; Commissione | 1–10 |
| 12 | **S-83r2 · Prova sul telefono** | Matteo · 30 min | `installa-coci.sh` dopo backup esportato | Bozze reali corrette per una settimana | x2 |
| — (gate §30.3) | **S-83ai · Modello sul telefono (sperimentale)** | Antigravity (iOS) + Codex (Android) · 10 h | adattatore `ModelAssist` dietro protocollo | L01–L08 verdi; misura su campioni tenuti fuori | f1 + 4 settimane di S-83v |

