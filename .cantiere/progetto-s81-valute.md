# Progetto S-81 — Valute estere con cambio automatico (iOS + Android)

> Architetto (Claude Code · Opus), 2026-11-29. Idea di Matteo concordata col capocantiere. **Proposta: va approvata (S-81q) prima del codice.**
> **Per chi esegue:** file autosufficiente. Leggi §1–§5 e la sezione del tuo task. Non serve la chat.
> Decisione registrata in `.cantiere/DECISIONI.md` «2026-11-29 · Proposte S-71/S-81/S-82».
> **Schema:** aggiunge UN modello (`TransactionFx`). Versione di schema assegnata all'avvio del task secondo la regola in DECISIONI (SchemaV5 / Room 5 se S-80 è già unito).

---

## 0. Indice
1. Obiettivo · 2. Vincoli e decisioni · 3. Fonte dei tassi · 4. Modello dati · 5. Regole di calcolo · 6. Stati del cambio ·
7. UX · 8. Sync/E2E · 9. Casi limite · 10. Impatti per modulo · 11. Privacy e sicurezza · 12. Test · 13. Task · 14. Rischi · 15. Domande per Matteo

---

## 1. Obiettivo
In viaggio pago 24 £: scrivo «24» con la valuta £ e l'app salva **28,74 €** (cambio BCE del giorno della spesa), ricordando 24 £ e il
tasso usato. Saldi, statistiche, budget, previsioni, Siri, What-If continuano a ragionare **solo nella valuta principale**: nessun calcolo
esistente cambia, perché `Transaction.amount` resta l'importo in valuta principale come oggi.

Chi non usa valute estere vede **esattamente l'app di oggi**: il simbolo «€» accanto all'importo diventa un cerchiolino «€» (stessa
posizione, stessa dimensione), nient'altro.

Fuori dalla v1: conti tenuti in valuta estera (saldo in $), trasferimenti in valuta, ricorrenze in valuta (vedi Q3), conversione di tutto
lo storico quando si cambia valuta principale.

---

## 2. Vincoli e decisioni

### 2.1 Vincolanti (di Matteo)
- Cerchiolino col simbolo al posto dell'etichetta valuta; tap → scelta valuta con recenti in cima; predefinita = valuta delle Impostazioni.
- Sotto l'importo «≈ 28,10 €». Il movimento conserva importo originale, valuta originale, tasso; la riga mostra entrambi.
- Tasso giornaliero BCE gratuito, del **giorno della spesa**. Importo in valuta principale modificabile a mano.

### 2.2 Dell'architetto

| # | Decisione | Perché | Scartato |
|---|---|---|---|
| V1 | **Nessun campo nuovo su `Transaction`.** Modello nuovo `TransactionFx` 1:1, con **`id` = `Transaction.id`**. | Stessa ragione di S-80 A1: un client vecchio (o il payload E2E riscritto per intero) cancellerebbe campi che non conosce; con `id` uguale, due dispositivi che convertono lo stesso movimento scrivono la stessa riga (niente doppioni). Chi non usa valute non ha righe. | 4 campi opzionali su `Transaction` (migrazione sulla tabella più grande, perdita dati con client vecchi). |
| V2 | **`Transaction.amount` vince sempre.** `TransactionFx.convertedAmount` è una copia: se differisce da `amount` (modifica da client vecchio o da altro percorso) la riga si considera **«a mano»**: si mostra l'originale e il tasso effettivo `amount / originalAmount`. | Una sola verità per i soldi; nessun codice di riparazione. | Riallineare `amount` al tasso (cambierebbe soldi senza che l'utente lo chieda). |
| V3 | **Offline: si salva subito con «cambio provvisorio»** usando il tasso più recente disponibile (cache locale; in mancanza, tabella dei tassi inclusa nell'app). Appena c'è rete, il tasso del giorno della spesa sostituisce il provvisorio e `amount` si aggiorna, **solo se l'utente non l'ha modificato a mano**. | Saldi e statistiche hanno subito un numero sensato (mai 0, mai «buchi»); l'errore tipico tra un tasso di ieri e quello di oggi è < 1 %. La riga mostra «≈» finché è provvisorio. | Salvare con importo 0 «in attesa» (saldi sbagliati, budget falsati); bloccare il salvataggio offline (inutilizzabile in viaggio, il caso d'uso principale). |
| V4 | **Fonte: Frankfurter API v1** (dati BCE, gratis, senza chiave, nessun log dichiarato), **riserva: feed ufficiale BCE** (§3). | Verificata il 2026-11-29: `GET /v1/AAAA-MM-GG` risponde con i 29 cambi BCE in ~1 KB; weekend/festivi → ultimo giorno pubblicato. | Servizi con chiave (exchangerate.host, Open Exchange Rates: chiave nel binario, quote); solo BCE diretto (XML, nessuno storico puntuale oltre 90 giorni senza scaricare 600 KB). |
| V5 | **La richiesta contiene solo la data.** Si scarica la tabella completa del giorno (base EUR) e il cambio incrociato si calcola sul telefono. | Il server non sa quale valuta, quale importo, chi. | `?from=GBP&to=EUR&amount=24` (rivela valuta e importo). |
| V6 | **Tassi in cache per giorno, per sempre** (i tassi storici BCE non cambiano). File locale `Application Support/fx/ecb-rates.json`, non sincronizzato, non in SwiftData. | Zero schema, zero traffico ripetuto; ~200 byte per giorno usato. | Sincronizzare la cache (inutile: è un dato pubblico). |
| V7 | **Valute selezionabili = le 30 della BCE** (EUR + 29). Se la valuta principale non è tra queste (oggi l'app offre **HRK**, abolita nel 2023) la scelta di valute estere è disattivata con spiegazione. | Nessun tasso inventato. | Fonti multiple per le valute esotiche (v2 se richiesto). |
| V8 | **Modifica a mano** = l'utente scrive l'importo addebitato in valuta principale (commissioni della carta): stato «manuale», mai più toccato dal risolutore; il tasso mostrato è quello effettivo. «Ripristina cambio BCE» torna all'automatico. | Il movimento deve coincidere con l'estratto conto. | Campo «commissione %» separato (più campi, più confusione). |
| V9 | **Una sola funzione pura `FxMath`** (iOS `MoneyTracker/Fx/FxMath.swift`, Android `domain/FxMath.kt`) con vettori condivisi `fx-vectors.json`. | Stessi centesimi su iOS e Android. | Calcolo nelle View. |
| V10 | **Valuta principale cambiata nelle Impostazioni:** come oggi non si converte niente. Ogni `TransactionFx` ricorda la `mainCurrency` del momento; se è diversa da quella attuale la riga mostra solo l'originale («24,00 £») senza il controvalore, e il risolutore converte sempre verso la `mainCurrency` della riga. | Nessun calcolo esistente cambia; nessuna conversione silenziosa dello storico. | Riconvertire tutto lo storico (funzione a sé, vedi Q5). |

---

## 3. Fonte dei tassi (verificata 2026-11-29)
- **Principale:** `https://api.frankfurter.dev/v1/{AAAA-MM-GG}` → `{"amount":1.0,"base":"EUR","date":"2026-11-27","rates":{"GBP":0.83504,…}}`.
  Il campo `date` è il giorno BCE effettivo (per sabato 28/11 risponde 27/11). Il progetto dichiara: nessun log di IP o URL; open source,
  ospitabile in proprio (piano C: istanza nostra su Cloudflare se il servizio pubblico sparisse).
- **Più date in sospeso** (es. rientro da un viaggio offline): se > 3 date, una sola richiesta serie `GET /v1/{da}..{a}`.
- **Riserva:** `https://www.ecb.europa.eu/stats/eurofxref/eurofxref-hist-90d.xml` (70 KB, ultimi 90 giorni, ufficiale BCE). Oltre 90 giorni
  senza Frankfurter → resta provvisorio.
- **Tabella inclusa nell'app** (`ecb-bundled.json`, aggiornata a ogni rilascio da uno script del guardiano): solo per il primissimo uso offline.
- **Pubblicazione BCE ~16:00 CET nei giorni lavorativi:** una spesa di oggi registrata la mattina usa il tasso di ieri come **provvisorio** e
  diventa definitiva quando esce quello di oggi (§6).
- **Lettura numeri senza `Double`:** i tassi arrivano come numeri JSON; si convertono dal **testo grezzo** (iOS `Decimal(string:)` sul token,
  Android `BigDecimal(token)`). Validazione: base `EUR`, `date` ≤ data richiesta, ogni tasso > 0 e < 1.000.000, almeno USD/GBP presenti.
- Timeout 8 s, `URLSession` effimera senza cookie né cache di sistema, nessuna intestazione con dati utente.

---

## 4. Modello dati

### 4.1 iOS — SwiftData (file nuovo `MoneyTracker/Models/TransactionFx.swift`, nessun modello esistente cambia)
```swift
@Model final class TransactionFx {
    var id: UUID                    // = Transaction.id (1:1, V1)
    var schemaVersion: Int          // 1
    var originalAmount: Decimal     // 24.00 (sempre > 0)
    var originalCurrency: String    // "GBP" (ISO 4217)
    var mainCurrency: String        // "EUR" al momento della conversione (V10)
    var rate: Decimal               // unità di mainCurrency per 1 originalCurrency, 10 decimali
    var rateDate: Date?             // giorno BCE del tasso (può precedere la spesa); nil se manuale puro
    var status: String              // "final" | "provisional" | "manual"
    var source: String              // "ecb" | "ecb-cache" | "bundled" | "manual"
    var convertedAmount: Decimal    // copia di Transaction.amount quando l'abbiamo scritto (V2)
    var createdAt: Date
}
```
Nessuna `@Relationship`. Schema: versione successiva all'ultima unita (vedi DECISIONI), stadio `lightweight`, test di migrazione con store popolato.

### 4.2 Android — Room
`TransactionFxEntity` (`transaction_fx`): stessi campi; importi e tasso come **`String` decimale** (non centesimi: l'originale può avere 0 o 3
decimali, il tasso 10). Versione Room +1, migrazione `CREATE TABLE IF NOT EXISTS` additiva.

### 4.3 Supabase e vault
Tabella `mt_transaction_fx` (snake_case dei campi, `user_id`, RLS identica a `mt_transactions`, guardia `bt_e2e_active`), `kind` vault
`transaction_fx`. Nessuna foreign key. Script SQL idempotente + ritorno (task S-81d, istruzioni in PER-MATTEO).

### 4.4 Preferenze locali (non sincronizzate)
`fx.recentCurrencies` (max 5), cache tassi (V6). Impostazione globale: nessuna nuova (Q4).

---

## 5. Regole di calcolo (`FxMath`, pura)
- `cross(main, orig, tabella)`: se `orig == "EUR"` → `r_main`; se `main == "EUR"` → `1 / r_orig`; altrimenti `r_main / r_orig`.
  Arrotondamento del tasso a **10 decimali** (`.plain`).
- `converted = round(originalAmount × rate, cifre(main), .plain)` (EUR 2 cifre, JPY 0; cifre da `NumberFormatter` con `currencyCode`).
- Tasso mostrato: 4 cifre significative dopo la virgola («1 £ = 1,1976 €»), sempre anche in senso inverso nel dettaglio.
- Manuale: `rate_effettivo = amount / originalAmount` (solo per mostrarlo; si salva comunque in `rate`).
- Limiti: `originalAmount` 0 < x ≤ 1.000.000.000; `converted` ≤ 1.000.000.000 (altrimenti blocco «Importo troppo grande»).
- **Vettori minimi:** GBP→EUR 24 al 27/11/2026 (0,83504) = 28,74 € *(valore da ricalcolare nel test, non a mano)*; JPY→EUR senza decimali in
  origine; EUR→JPY con 0 decimali in destinazione; USD→GBP incrociato; HUF grandi numeri; arrotondamento al mezzo centesimo.

---

## 6. Stati del cambio e risolutore

```
 nuovo (online, giorno pubblicato) ─────────────────────────► FINAL
 nuovo (offline / oggi prima delle 16 / data futura) ──► PROVISIONAL ──(tasso del giorno disponibile)──► FINAL
 qualunque stato ──(utente scrive l'importo in €)──► MANUAL ──(«Ripristina cambio BCE»)──► FINAL o PROVISIONAL
```
- **Definitivo** se: la data della spesa è passata (< oggi) e abbiamo la risposta per quella data, oppure è oggi e la risposta ha `date == oggi`.
- **Risolutore** (`FxResolver`, iOS `Fx/FxResolver.swift`, Android `domain/FxResolver.kt`): gira all'avvio, al ritorno in primo piano e dopo
  ogni sync riuscita, solo se ci sono righe `provisional`; max 200 righe per giro; per ciascuna scarica (o legge in cache) il tasso, ricalcola,
  e **se `transaction.amount == convertedAmount`** aggiorna `amount` e `convertedAmount` (salvataggio normale → la sync fa il resto). Se diversi →
  la riga diventa `manual` (V2).
- Idempotente: due dispositivi che risolvono la stessa riga ottengono lo stesso numero (stessa fonte, stessa data).
- Spesa con data futura (pianificata): provvisoria col tasso più recente, definitiva quando la data è passata.

---

## 7. UX (stile «Sentiero», token `DS`, colori adattivi, mai `preferredColorScheme`, importi `.monospacedDigit()`)

### 7.1 Form movimento (`Views/AddTransactionView.swift` riga ~97 dove oggi c'è il testo «−€»; Android `ui/forms/AddTransactionForm.kt`)
```
   ┌────┐
   │ £  │   24,00                    ← cerchiolino 36 pt (44 pt area tocco), segno −/+ resta come oggi
   └────┘   ≈ 28,74 €  · BCE 27/11  ✎    ← compare SOLO se valuta ≠ principale
```
- Cerchiolino: simbolo della valuta (o codice a 3 lettere se il simbolo è ambiguo, es. «kr» → «SEK»); bordo `DS` sottile; in valuta principale
  è identico all'etichetta di oggi.
- Tap → **foglio «Valuta»**: in cima la valuta principale, poi «Recenti» (max 5), poi «Tutte» (30 BCE) con ricerca per nome/codice nella
  lingua corrente; ogni riga: simbolo, nome, codice (niente bandierine, Q6).
- Riga sotto l'importo: «≈ 28,74 € · BCE 27/11»; offline «≈ 28,70 € · cambio provvisorio»; manuale «28,90 € addebitati · ✎».
  Tap su ✎ → campo «Importo addebitato in €» + «Ripristina cambio BCE». Accessibilità: «Circa 28 euro e 74, cambio BCE del 27 novembre».
- Cambio della data della spesa → nuovo tasso (se non manuale). Cambio della valuta → ricalcolo. Torno alla valuta principale → la riga fx si elimina al salvataggio.
- Trasferimento e Ricorrente: cerchiolino **non toccabile** (solo valuta principale) con nota al tocco «Le valute estere valgono per spese ed entrate singole».
- Spesa divisa (S-80): ammessa; le quote si calcolano sull'importo in valuta principale (nessuna modifica a S-80).

### 7.2 Righe (Movimenti, Ultimi movimenti, ricerca)
- Importo principale **nella colonna di sempre** (allineamento dei totali), sotto in piccolo grigio «24,00 £» (Q2: oppure su una riga «24,00 £ · 28,74 €»).
  Provvisorio: «≈» davanti all'importo principale. Manuale: nessun segno speciale.
- Con «oscura importi» acceso anche l'importo originale è oscurato.

### 7.3 Dettaglio/modifica
Riquadro «Cambio»: 24,00 £ → 28,74 € · 1 £ = 1,1975 € · fonte BCE del 27/11/2026 · stato (definitivo/provvisorio/inserito a mano).

### 7.4 Impostazioni
Nessuna voce nuova. Al cambio di valuta principale, il messaggio di conferma (se esiste; altrimenti nuovo) aggiunge: «I movimenti già
registrati non vengono convertiti.»

---

## 8. Sync ed E2E
- `mt_transaction_fx` / `kind = transaction_fx`: stesso protocollo delle altre tabelle (merge a tre vie S-51d, upsert completo, pull = istantanea,
  cancellazione = riga assente, ordine dopo `transactions`), baseline persistita con la chiave nuova, migratore E2E esteso al `kind` nuovo,
  cancellazione account e `clearLocalStore` estesi.
- **Tolleranza** (come S-80 A15): tabella assente sul server → si salta solo questa tabella, le altre si sincronizzano.
- Conflitti: stessa riga modificata su due dispositivi → vince l'ultimo (riga intera); movimento cancellato altrove → riga fx orfana ignorata
  (mai cancellata in automatico se non nel percorso di eliminazione del movimento); riga fx che arriva prima del movimento → ignorata finché non arriva.
- Client vecchio: vede solo l'importo in valuta principale (degradazione accettata); se lo modifica → V2 (diventa manuale).

---

## 9. Casi limite

| # | Caso | Comportamento |
|---|---|---|
| 1 | Primo uso offline, nessuna cache | Tabella inclusa nell'app (V3), provvisorio. |
| 2 | Spesa di sabato | Tasso del venerdì (`rateDate` = venerdì), definitivo. |
| 3 | Spesa di oggi alle 9:00 | Tasso di ieri, provvisorio; definitivo dopo le 16 se si apre l'app. |
| 4 | Spesa futura (pianificata) | Provvisorio fino alla data; poi definitivo. |
| 5 | Spesa vecchia di 3 anni | Frankfurter per data; se non raggiungibile e > 90 giorni → provvisorio con avviso. |
| 6 | Viaggio di 10 giorni offline, 40 spese | Tutte provvisorie; al rientro una richiesta serie, tutte definitive. |
| 7 | Importo modificato a mano, poi cambio data | Resta manuale (l'importo addebitato non dipende dalla data). |
| 8 | Modifico l'importo originale di una riga definitiva | Ricalcolo con lo stesso tasso (stessa data). |
| 9 | Modifico l'importo in € di una riga automatica | Diventa manuale. |
| 10 | Client vecchio modifica `amount` | V2: manuale. |
| 11 | Cambio valuta principale EUR → GBP | V10: nulla si converte; le righe mostrano solo l'originale; righe con `originalCurrency == ` nuova principale → si mostra solo l'importo (nessuna doppia scritta). |
| 12 | Valuta principale HRK (non BCE) | Valute estere disattivate con spiegazione (V7) + task S-81z. |
| 13 | Valuta estera = valuta principale | Nessuna riga fx. |
| 14 | Entrata in valuta (stipendio in CHF) | Ammessa, stesse regole. |
| 15 | Trasferimento | Non ammesso in v1. |
| 16 | Ricorrente (Netflix in USD) | Non ammesso in v1 (Q3). |
| 17 | Siri / Comandi / doppio tap / What-If | Solo valuta principale, invariati. |
| 18 | Spesa divisa (S-80) | Funziona sull'importo in valuta principale. |
| 19 | Eliminazione movimento | Elimina anche la riga fx (stesso salvataggio); da altri percorsi → orfana ignorata. |
| 20 | Eliminazione conto | Cascade esistente elimina i movimenti; righe fx orfane ignorate, pulite in `clearLocalStore`. |
| 21 | Logout / elimina account | `clearLocalStore` + cancellazione server includono la tabella nuova. |
| 22 | Protezione avanzata on/off | Migratore copia/ripristina il `kind` nuovo. |
| 23 | Export | JSON v2 `transactionFx` (S-71 §4); CSV colonne **in coda**: importo originale, valuta originale, tasso, data tasso, stato; PDF invariato nei totali, riga movimento con l'originale tra parentesi. |
| 24 | Import (S-71) | Importa `transactionFx` per id; senza movimento corrispondente → scartata. |
| 25 | Demo | Seeder con 3 spese in £/$ (una provvisoria) per schermate social. |
| 26 | Risposta del server alterata/assurda | Scartata dalla validazione (§3); resta provvisorio. |
| 27 | Frankfurter non più disponibile | Riserva BCE 90 giorni; piano C istanza propria (task a parte, non in v1). |
| 28 | Fusi orari (spesa a Tokyo) | «Giorno della spesa» = giorno di calendario della data salvata nel fuso del dispositivo (come Movimenti, S-54). |
| 29 | Budget/notifiche su importi provvisori | Usano l'importo corrente (può variare di pochi centesimi quando diventa definitivo): accettato. |
| 30 | Importi con più decimali della valuta (24,005 £) | Il campo accetta le cifre della valuta originale (0 per JPY, 2 per GBP). |

---

## 10. Impatti per modulo
> Zone delicate (da autorizzare con S-81q): `Models/` (solo file nuovo), `Persistence/SchemaMigration.swift` (solo versione nuova), `Sync/` (tabella
> nuova), Export (colonne in coda). **Non si toccano** `Transaction`, `Account`, `AccountBalanceCache`, `BalanceTrail`, ricorrenze, Auth, Intents,
> Statistiche, Budget, Previsioni (non serve: leggono `amount`).

| Modulo | iOS | Android |
|---|---|---|
| Logica | nuova cartella `MoneyTracker/Fx/`: `FxMath`, `FxRateClient`, `FxRateCache`, `FxResolver`, `CurrencyCatalog` (30 BCE) | `domain/FxMath.kt`, `data/fx/*` |
| Modello | `Models/TransactionFx.swift`, schema nuovo | `TransactionFxEntity`, DAO, migrazione |
| Form | `AddTransactionView` (cerchiolino, riga ≈, foglio valuta `Views/Fx/CurrencyPickerSheet.swift`) | `AddTransactionForm.kt`, `ui/forms/CurrencyPicker.kt` |
| Righe | `Views/Components/MovementRow.swift` (riga secondaria) | `TransactionRow.kt` |
| Sync | `SyncService` (`SBTransactionFx`), `SyncRemote` (`SyncTable` +1), migratore E2E | `SyncMapper.kt`, `SyncEngine.kt` |
| Export | `Export/BackupExport.swift` (S-71), CSV in coda, PDF riga | `JsonExport.kt`, `Exports.kt`, `PdfReport.kt` |
| Demo | `Debug/DemoDataSeeder.swift` | `data/DemoData.kt` |

---

## 11. Privacy e sicurezza
- Richiesta = solo data (V5). Nessun identificativo, nessun importo, nessuna valuta. HTTPS. Risposta validata (§3).
- La cache dei tassi è un dato pubblico: nessuna protezione speciale.
- Importo originale e valuta sono dati dell'utente: cifrati in E2E come gli altri.
- Informativa privacy: una frase «Per i cambi l'app scarica i tassi pubblici BCE da frankfurter.dev indicando solo la data» (redattore + Matteo).

---

## 12. Test
- **Unitari** `FxMathTests` / `FxMathTest` sui vettori condivisi `fx-vectors.json` (≥ 20: incroci, JPY, HUF, arrotondamenti, limiti, manuale).
- `FxRateClientTests` con risposte registrate (weekend, festivo, risposta rotta, base sbagliata, numeri come testo), riserva BCE XML.
- `FxResolverTests`: provvisorio → definitivo; manuale intoccato; `amount` cambiato altrove → manuale; idempotenza; limite 200.
- **Golden I5-like:** dataset demo senza righe fx → tutti i totali identici a prima (nessun calcolo cambia).
- Migrazione schema con store popolato; sync con `SyncRemote` finto (tabella mancante, E2E, conflitto).
- **UI:** spesa 24 £ online/offline (rete simulata spenta), modifica manuale, ritorno a €, riga in Movimenti, AX-XL tedesco, chiaro/scuro, oscura importi; screenshot `.cantiere/tmp/s81/`.
- **Stress:** 2.000 righe provvisorie → risolutore a blocchi senza bloccare l'interfaccia.

---

## 13. Task (ramo `feature-valute` da `main`, dopo S-80 unito)
Regole come S-80 (un commit per task, intero `MoneyTrackerTests` verde, Android `assembleDebug lintDebug testDebugUnitTest`).

| Task | Cosa | A chi | Ore |
|---|---|---|---|
| S-81q | Approvare il progetto, rispondere a Q1–Q6 | Matteo | 0,2 |
| S-81m | Mockup chiaro/scuro: cerchiolino, riga ≈ (online/provvisorio/manuale), foglio valuta, riga Movimenti nelle due varianti di Q2 | Antigravity | 2 |
| S-81a | iOS `Fx/` logica pura + client + cache + vettori + tabella inclusa | Antigravity | 6 |
| S-81b | iOS modello + schema + adattatori + `clearLocalStore` | Antigravity | 2 |
| S-81c | Android logica + Room + vettori | Antigravity | 6 |
| S-81d | SQL Supabase + server finto | architetto scrive lo script, Antigravity il server finto | 1,5 |
| S-81d2 | Eseguire lo SQL (istruzioni in PER-MATTEO) — non blocca il codice | Matteo | 0,1 |
| S-81e | Sync iOS + Android (tabella, E2E, baseline, tolleranza) | Antigravity | 6 |
| S-81f | iOS form, foglio valuta, righe, dettaglio, risolutore | Antigravity | 8 |
| S-81g | Android UI + risolutore (parità) + `android-parita.md` | Antigravity | 7 |
| S-81h | Export/import (S-71) + demo | Copilot | 2 |
| S-81i | Testi 7 lingue + nomi valute dal sistema + frase privacy | redattore | 1,5 |
| S-81s | Stress test + collaudo + Commissione | collaudatore | 3 |
| S-81r | Prova reale: spesa in £ in modalità aereo, poi rete; modifica manuale; sync tra telefoni | Matteo | 0,3 |
| S-81z | (piccolo, indipendente) Elenco valute principali: togliere HRK (abolita nel 2023) dall'elenco per chi sceglie ora (chi l'ha già impostata la tiene, nessun importo cambia) e correggere il simbolo CHF «₣» → «CHF». **Serve la scelta di Matteo (Q5b).** | Copilot | 1 |
| **Totale** | | | **≈ 45 h impresa** + 0,6 h Matteo |

---

## 14. Rischi
- **R1 Servizio esterno gratuito senza SLA** → riserva BCE + tabella inclusa + istanza propria come piano C.
- **R2 Importi che cambiano da soli** (provvisorio → definitivo) → solo righe mai toccate a mano, segno «≈», differenze di centesimi.
- **R3 Precisione** (tassi letti come `Double`) → lettura dal testo, vettori condivisi.
- **R4 Confusione col cambio di valuta principale** → V10 e frase in conferma.
- **R5 Conti in valuta richiesti dopo** → fuori v1 di proposito (Q1).

---

## 15. Domande per Matteo (con raccomandazione)
- **Q1 Conti in valuta** (un conto Revolut in $ con saldo in $): **consigliato no in v1** — tutti i saldi restano nella valuta principale come hai chiesto. Se un giorno servirà, è una funzione a sé.
- **Q2 Riga in Movimenti:** (a) importo in € nella colonna di sempre e sotto, piccolo, «24,00 £» — **consigliato** (gli importi restano allineati e si sommano a colpo d'occhio); (b) una riga «24,00 £ · 28,74 €» come avevi scritto.
- **Q3 Ricorrenze in valuta** (Netflix in $): **consigliato no in v1**; richiede di toccare le ricorrenze (zona intoccabile) e un tasso per ogni occorrenza. Da valutare dopo come S-81v2.
- **Q4 Offline:** salvare subito con cambio provvisorio e correggere da solo quando torna la rete — **consigliato** (V3). Alternativa: provvisorio che resta tale finché non lo confermi tu (più tocchi, più controllo).
- **Q5 Cambio della valuta principale:** nessuna conversione dello storico (come oggi) — **consigliato**. **Q5b** a parte: vuoi togliere HRK dall'elenco (la Croazia usa l'euro dal 2023) e correggere il simbolo del franco svizzero (oggi «₣», giusto «CHF»)? Consigliato sì (S-81z, 1 h).
- **Q6 Bandierine** nel foglio valute: **consigliato no** (pulizia; alcune valute sono di più Paesi, es. EUR) — simbolo + nome + codice bastano.
