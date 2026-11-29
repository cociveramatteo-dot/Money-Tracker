# Progetto S-71 — Importare i dati esportati (iOS + Android)

> Architetto (Claude Code · Opus), 2026-11-29. **Proposta: va approvata da Matteo (S-71q) prima del codice.**
> **Per chi esegue:** file autosufficiente. Leggi §1–§4 e la sezione del tuo task. Non serve la chat.
> Decisione registrata in `.cantiere/DECISIONI.md` «2026-11-29 · Proposte S-71/S-81/S-82».
> **Nessun cambio di schema** (né SwiftData, né Room, né Supabase): per questo è consigliata come PRIMA delle quattro funzioni.

---

## 0. Indice
1. Obiettivo · 2. Cosa c'è oggi (falle trovate) · 3. Decisioni · 4. Formato «backup v2» · 5. Motore di import ·
6. UX · 7. Sync ed E2E · 8. Casi limite · 9. Sicurezza · 10. Impatti per modulo · 11. Test · 12. Task · 13. Rischi ·
14. Domande per Matteo

---

## 1. Obiettivo
Chi ha esportato i propri dati (cambio telefono, reinstallazione, passaggio iPhone ↔ Android senza account, prova di un
backup) deve poterli rimettere nell'app in modo **sicuro, prevedibile e annullabile**:
- scelta «Aggiungi ai dati esistenti» o «Sostituisci tutto» (la domanda compare solo se l'app non è vuota);
- **anteprima** prima di toccare qualsiasi dato (cosa entra, cosa si salta, cosa si crea);
- **Annulla** dopo l'import;
- nessun doppione, nessun conto perso, nessuna cancellazione sul cloud non voluta.

Chi non importa mai non vede nulla di nuovo, salvo una riga «Importa dati» in Impostazioni › Dati accanto all'export.

---

## 2. Cosa c'è oggi (falle trovate leggendo il codice)

| # | Falla | Dove | Conseguenza per l'import |
|---|---|---|---|
| F1 | Il JSON attuale (`GDPRExport`) **non contiene** `transferGroupId`, `categoryIcon`, `recurringFrequency`, `templateId`, l'`id` del conto del movimento (solo `accountName`), `colorHex` dei conti, le **regole ricorrenti** (`RecurringRule`) e le **categorie**. | iOS `Views/SettingsView.swift` righe 33–66 e 780–815; Android `data/JsonExport.kt` | Da un file di oggi **non si ricostruisce tutto**: i trasferimenti perdono il collegamento tra le due gambe, le serie ricorrenti diventano movimenti sciolti, i colori dei conti spariscono. |
| F2 | Nessun numero di versione del formato nel file. | stesso | Impossibile distinguere file futuri da file vecchi. |
| F3 | Conti identificati per **nome** nei movimenti: due conti con lo stesso nome sono ambigui. | stesso | Associazione possibile solo per nome nel formato vecchio. |
| F4 | Il CSV ha intestazioni **tradotte nella lingua dell'app** e contiene solo i movimenti; i campi che iniziano con `= + - @` ricevono un apostrofo davanti (difesa SEC-05). | `SettingsView.generateCSV`, `csvEscape` | L'import CSV deve riconoscere le intestazioni nelle 7 lingue e togliere l'apostrofo aggiunto. |
| F5 | Nessuna valuta nel file. | stesso | Non si può avvisare se il file è in un'altra valuta. |
| F6 | Le categorie non si sincronizzano (non c'è `mt_categories`, `SyncTable` ha 5 tabelle). | `Sync/E2E/SyncRemote.swift` | Le categorie create dall'import esistono solo sul dispositivo che importa (come oggi per quelle create a mano): accettato. |

**Conclusione:** l'import serve, ma prima va reso **completo l'export**. Si introduce il formato «backup v2» (§4), senza
togliere nessun campo del formato attuale (resta valido per GDPR art. 20 e per chi lo legge con altri strumenti).

---

## 3. Decisioni

### 3.1 Dell'architetto (con motivo e alternative scartate)

| # | Decisione | Perché | Scartato |
|---|---|---|---|
| I1 | **Export v2 = export attuale + campi mancanti + `formatVersion: 2`.** Stesso nome file, stesso tipo `.json`, campi nuovi aggiunti, nessuno tolto. | Un solo export da mantenere; chi ha script sul formato vecchio non si rompe. | Secondo file «backup» separato (due export da capire per l'utente); estensione proprietaria `.bucktrail` (vedi Q3). |
| I2 | **Formati accettati in v1:** backup v2 (completo), JSON attuale = «v1» (al meglio, con avvisi), CSV di Bucktrail (solo «Aggiungi»). | Copre tutti i file che gli utenti hanno già in mano. | CSV generici di banche/altre app in v1 (vedi Q2: proposta come fase successiva; i conti bancari arriveranno con S-60). |
| I3 | **Identità per `id`.** Stesso `id` nel file e nell'app = stesso oggetto. | Ripristinare il proprio backup non crea doppioni e non fa «rumore» di sync. | Confronto solo per contenuto (fragile). |
| I4 | **Doppioni per contenuto** (solo per `id` sconosciuti): stessa data di calendario, stesso tipo, stesso importo, stesso nome normalizzato, stesso conto di destinazione → «possibile doppione», **saltato di serie**, interruttore «Importa comunque» nell'anteprima. | Caso tipico: file esportato da un altro account o da Android senza id comuni. | Importare tutto (doppioni certi); chiedere riga per riga (lento). |
| I5 | **Conflitto stesso `id`, contenuto diverso:** di serie «Tieni quello dell'app»; un'unica scelta nell'anteprima «Usa quelli del file». | L'app è la versione più recente nella maggior parte dei casi. | Scelta per ogni riga. |
| I6 | **Sostituisci = allinea per id**: aggiorna gli oggetti presenti nel file, crea i mancanti, elimina dall'app quelli assenti dal file. **Mai** «cancella tutto e reinserisci». | Se il file è il backup dell'app stessa, la sync manda al cloud solo le differenze vere; nessuna tempesta di cancellazioni + inserimenti. | Svuota e reinserisci (migliaia di cancellazioni sul cloud, rischio a metà strada). |
| I7 | **Backup automatico prima di ogni import** (export v2 nella cartella privata dell'app), tenuti gli ultimi 3, cancellati dopo 30 giorni. | È il meccanismo di Annulla per «Sostituisci» e la rete di sicurezza per tutto il resto. | Nessun backup (un errore = dati persi). |
| I8 | **Annulla** = «Aggiungi»: elimina gli oggetti creati dall'import (diario locale degli id creati e delle versioni precedenti di quelli aggiornati); «Sostituisci»: reimporta in modalità Sostituisci il backup automatico. Disponibile fino al prossimo import o per 7 giorni, da banner a fine import e da Impostazioni › Dati. | Un solo motore fa sia l'import sia l'annullamento: meno codice, meno bug. | Annulla con transazione aperta (impossibile dopo il salvataggio); nessun annulla. |
| I9 | **Atomicità:** tutto il piano si applica in un unico salvataggio (iOS: `ModelContext` dedicato in un `@ModelActor`, un solo `save()`; Android: una transazione Room). Se qualcosa fallisce non cambia nulla. | Mai mezzo import. | Salvataggi a blocchi (stato intermedio visibile alla sync). |
| I10 | **Sync in pausa durante l'applicazione** (lucchetto già usato dalla sync), ripresa subito dopo. Import **vietato** con Protezione avanzata bloccata, durante attivazione/disattivazione della Protezione e in modalità demo. | Evita che la sync legga uno stato a metà o che l'import corra con la migrazione E2E. | Nessun coordinamento. |
| I11 | **Il motore è logica pura** (`ImportPlanner`): ingresso = istantanee del file e dell'app, uscita = piano (crea / aggiorna / salta / elimina + avvisi). L'applicazione è un passo separato. | Testabile senza SwiftData, identico iOS/Android con vettori condivisi; l'anteprima è il piano stesso. | Logica dentro la View. |
| I12 | **Regole ricorrenti (v2):** si importano regola e occorrenze già materializzate con i loro `id` e `materializedThrough` del file; il materializzatore poi continua da lì. | Nessuna occorrenza doppia; nessuna modifica a `Domain/` ricorrenze. | Importare solo le regole e rimaterializzare (doppioni con le occorrenze nel file). |
| I13 | **Trasferimenti dal formato v1:** si ricompongono le coppie (stessa data e importo, tipi opposti, entrambe `isTransfer`, conti diversi, `createdAt` entro 5 s); le gambe senza coppia entrano come movimenti singoli con avviso. | Il saldo resta giusto (ogni gamba è sul suo conto); si recupera il collegamento quando è certo. | Scartare i trasferimenti (saldi sbagliati). |

### 3.2 Da far decidere a Matteo → §14

---

## 4. Formato «backup v2» (iOS e Android identici, chiavi in camelCase come oggi)

```json
{
  "formatVersion": 2,
  "app": "Bucktrail",
  "platform": "ios",            // "ios" | "android" — solo informativo
  "exportedAt": "2026-11-29T10:00:00Z",
  "userEmail": "…",             // come oggi (GDPR)
  "currencyCode": "EUR",        // NUOVO (F5)
  "accounts":     [ { …campi di oggi…, "colorHex": "#…", "sortOrder": 0 } ],
  "categories":   [ { "id", "name", "icon", "isDefault", "sortOrder", "createdAt" } ],
  "transactions": [ { …campi di oggi…, "accountId": "UUID|null", "categoryIcon", "transferGroupId",
                      "recurringFrequency", "templateId" } ],
  "recurringRules": [ { tutti i campi di RecurringRule, "exceptionsJSON" come stringa, importi come stringa decimale } ],
  "budgets":      [ { …campi di oggi…, "accountId": "UUID|null" } ],
  "goals":        [ …come oggi… ]
  // Riservati, aggiunti dalle funzioni future (ognuna estende export e import nel proprio task):
  // "splits", "splitPayments" (S-80) · "transactionFx" (S-81) · "archiveFolders", "archiveItems", "attachments" (S-82, solo metadati)
}
```
Regole del formato:
- `accountName` resta nei movimenti e nei budget (compatibilità); in import vince `accountId` se presente.
- **Importi:** oggi iOS li scrive come numero JSON (`Decimal` → numero), Android come numero con `toPlainString`. In lettura
  si accettano **numero o stringa** e si convertono **senza passare da `Double`** (iOS: `Decimal(string:)` sul testo grezzo
  del numero, letto con un decoder che conserva il testo; Android: `BigDecimal(testo)`). In scrittura v2 resta il numero (compatibilità).
- **Id:** maiuscole su entrambe le piattaforme (Android già fa `uppercase()`); in lettura si accetta qualunque caso.
- **Date:** ISO 8601 UTC al secondo (come oggi). L'istante si conserva (stesso comportamento della sync tra fusi diversi).
- **Compatibilità in avanti:** campi sconosciuti ignorati; `formatVersion > 2` → rifiuto con «Questo file viene da una versione
  più nuova di Bucktrail: aggiorna l'app».
- **Fixture canonica:** `MoneyTrackerTests/Fixtures/import/backup-v2-full.json` (+ copia identica in
  `03_CODICE/bucktrail-android/app/src/test/resources/import/`); il guardiano confronta gli SHA delle copie (come per S-80).

---

## 5. Motore di import

```
file ─► Riconosci ─► Leggi (fuori dal main thread) ─► Valida ─► Pianifica (puro) ─► Anteprima ─► Applica (atomico) ─► Diario + Annulla
```
- **Riconosci:** JSON con `formatVersion: 2` → v2; JSON con `exportedAt` + `transactions` senza `formatVersion` → v1; testo con
  intestazione riconosciuta in una delle 7 lingue (tabella delle traduzioni di «Data, Descrizione, Importo, Tipo, Categoria,
  Conto, Fatto, Ricorrenza» presa dai `.strings`) → CSV Bucktrail; altro → «File non riconosciuto».
- **Leggi:** iOS `Task.detached` su tipi valore (`ImportFile` struct); Android `Dispatchers.Default`. Limite file 50 MB, 200.000 righe totali.
- **Valida (riga per riga, mai tutto o niente):** tipi enum noti (`Uscita/Entrata`, tipi conto), importi > 0 e ≤ 1.000.000.000,
  date tra 1970 e 2100, stringhe tagliate (nome 200, note 2.000), id validi. Righe non valide → **scartate e contate** con motivo
  (mostrate in «Dettagli» dell'anteprima). CSV: si toglie l'apostrofo iniziale se seguito da `= + - @` (F4); importo con punto
  o virgola decimale; «Tipo»/«Fatto» riconosciuti nelle 7 lingue.
- **Pianifica (`ImportPlanner`, puro):**
  1. **Conti:** per `id`, poi per nome (senza maiuscole/accenti), altrimenti «crea». In anteprima ogni conto del file ha un
     menu «→ Conto esistente / Crea nuovo». Movimenti senza conto (v1 con `accountName` nullo o conto sconosciuto) → conto
     scelto nell'anteprima (predefinito: il primo conto non archiviato; se l'app è vuota, un conto «Importato» creato).
  2. **Categorie:** per nome; mancanti → create (icona del file in v2, `categoryIcon` del primo movimento in v1, altrimenti icona predefinita).
  3. **Movimenti, regole, budget, obiettivi:** I3 → I4 → I5. Budget doppione = stessa categoria + mese + anno + conto.
  4. **Trasferimenti v1:** I13. **Occorrenze v2:** I12.
  5. **Sostituisci:** elenco eliminazioni = oggetti dell'app assenti dal file (per tipo). Le categorie predefinite non si eliminano mai.
- **Applica:** sync in pausa (I10) → backup automatico (I7) → un solo salvataggio (I9) → diario (`Application Support/import/journal.json`:
  id creati, versioni precedenti degli aggiornati, nome del backup) → ricalcolo cache (`AccountBalanceCache` si invalida come dopo
  ogni salvataggio) → sync ripresa.

---

## 6. UX (stile «Sentiero», token `DS`, colori adattivi, mai `preferredColorScheme`)

### 6.1 Ingresso
Impostazioni › Dati: sotto «Esporta» una riga **«Importa dati…»** → selettore file di sistema (`fileImporter` per `.json`, `.commaSeparatedText`;
Android `ACTION_OPEN_DOCUMENT`). Nessun altro punto dell'app cambia.

### 6.2 Anteprima (foglio a tutta altezza)
```
 Importa dati                                      [Annulla]
 ─────────────────────────────────────────────────────────
 i-miei-dati-moneytracker.json · Backup completo · 29/11/2026
 ⚠️ Il file viene da un altro account (m…@…)          (se diverso)
 ⚠️ File in USD, l'app usa EUR: nessuna conversione     (se diverso)

 Cosa vuoi fare?                     (solo se l'app non è vuota)
  ( ) Aggiungi ai dati esistenti      ← predefinito
  ( ) Sostituisci tutto  — anche sul cloud e sugli altri dispositivi

 Entreranno
   1.204 movimenti · 3 conti (1 nuovo) · 12 budget · 2 obiettivi · 4 ricorrenze
 Saltati
   37 già presenti · 5 possibili doppioni [Importa comunque ○] · 2 non validi [Dettagli]
 Conti   Conto Fineco → [Fineco ▾]   Carta → [Crea nuovo ▾]
 (solo Sostituisci) Verranno eliminati: 18 movimenti, 1 conto  [Vedi]

                     [ Importa 1.204 movimenti ]
```
- Testo del pulsante sempre con il numero: niente sorprese.
- «Sostituisci tutto» chiede una **seconda conferma** con il numero di eliminazioni e la frase «Prima facciamo una copia di sicurezza».
- File v1 o CSV: riquadro informativo «File di una versione precedente: ricorrenze, colori dei conti e collegamenti dei trasferimenti
  potrebbero non essere completi.» CSV: «Sostituisci» non disponibile (I2).
- Accessibilità: ogni riga è un elemento VoiceOver con frase completa; AX-XL: righe in colonna, nessun testo troncato su importi.

### 6.3 Avanzamento ed esito
- Lettura/pianificazione: indicatore nel foglio (annullabile). Applicazione: non annullabile, di solito < 2 s.
- Esito: toast/banner «Importati 1.204 movimenti · **Annulla**» (8 s) e riga «Annulla ultima importazione (29/11)» in Impostazioni › Dati.
- Errori: messaggio umano + «Dettagli» copiabile senza dati personali (solo conteggi e codici).

---

## 7. Sync ed E2E
- L'import scrive solo nel database locale; la sync esistente fa il resto (chiaro o cifrato) **senza modifiche a `Sync/`**.
- «Aggiungi»: la sync carica solo il nuovo. «Sostituisci»: le eliminazioni si propagano al cloud e agli altri dispositivi
  (merge a tre vie S-51d: riga assente = cancellata). È il comportamento voluto e dichiarato nell'anteprima.
- Primo upload grande (es. 20.000 movimenti) con Protezione avanzata: stesso percorso di oggi, va **misurato nello stress test** (§11.4).
- Import da account diverso: i dati diventano dell'account attuale (sono dell'utente che li porta).

---

## 8. Casi limite (caso → comportamento)

| # | Caso | Comportamento |
|---|---|---|
| 1 | App vuota | Niente domanda Aggiungi/Sostituisci; si aggiunge. |
| 2 | Ripristino del proprio backup | I3: tutto «già presente», 0 nuovi; nessun traffico di sync. |
| 3 | Stesso file importato due volte | Seconda volta: 0 nuovi (I3). |
| 4 | File da un altro account | Avviso, non blocco. I4 elimina i doppioni per contenuto. |
| 5 | File iOS su Android e viceversa | Stesso formato, fixture condivisa; deve passare in entrambe le direzioni. |
| 6 | File v1 (export di oggi) | §5 + I13; avviso «versione precedente». |
| 7 | CSV Bucktrail in un'altra lingua | Intestazioni riconosciute nelle 7 lingue; formato data `FormatterCache.csvDate`; se la data non si legge → riga non valida. |
| 8 | CSV modificato a mano in Excel (separatore `;`, virgola decimale) | Separatore riconosciuto dalla prima riga (`,` `;` tab); importi con `,` o `.`. |
| 9 | `formatVersion` futuro | Rifiuto con «aggiorna l'app». |
| 10 | JSON rotto / file vuoto / non UTF-8 | «File non leggibile», nulla cambia. |
| 11 | File enorme (> 50 MB o > 200.000 righe) | Rifiuto prima di leggere tutto. |
| 12 | Righe con importi assurdi, date fuori range, tipi sconosciuti | Scartate e contate (§5). |
| 13 | Stesso id due volte nel file | Vale la prima; la seconda è «non valida». |
| 14 | Due conti con lo stesso nome (v1) | Associazione al primo + avviso; in v2 vale `accountId`. |
| 15 | Movimento senza conto | Conto scelto in anteprima (§5.1). |
| 16 | Conto archiviato nell'app con stesso id | Si aggiorna/usa, resta archiviato salvo «Usa quelli del file». |
| 17 | Categoria assente | Creata (solo su questo dispositivo, F6); il movimento porta comunque nome e icona. |
| 18 | Regola ricorrente + occorrenze (v2) | I12. In «Aggiungi» con stessa regola già presente: saltata con le sue occorrenze. |
| 19 | Trasferimento con una gamba sola | Importata come movimento singolo con avviso. |
| 20 | Valuta del file diversa | Avviso, nessuna conversione (resta così anche con S-81: convertire importi storici non è richiesto). |
| 21 | Protezione avanzata bloccata / in attivazione | Import non disponibile con spiegazione (I10). |
| 22 | Modalità demo | Import non disponibile. |
| 23 | Offline | Import possibile; la sync manda tutto quando torna la rete. |
| 24 | Sync in corso al momento dell'Applica | Attende la fine (max 30 s), poi pausa; se scade → «Riprova tra poco». |
| 25 | Annulla dopo aver modificato un movimento importato | Avviso «3 movimenti importati sono stati modificati: verranno eliminati comunque»; conferma. |
| 26 | Annulla di «Sostituisci» | Reimport del backup automatico in Sostituisci (I8). |
| 27 | Spazio disco insufficiente per il backup automatico | Import bloccato: «Serve spazio per la copia di sicurezza». |
| 28 | App chiusa durante l'Applica | Salvataggio unico: o tutto o niente (I9). Diario scritto solo dopo il salvataggio. |
| 29 | File con funzioni future (`splits`, `transactionFx`, archivio) importato da una versione che non le conosce | Campi ignorati con avviso «Alcuni dati di funzioni più nuove non sono stati importati». |
| 30 | Allegati (S-82) | Non stanno nel JSON (solo metadati): avviso «Gli allegati non sono nel file». Un backup con allegati è una funzione futura (ZIP). |
| 31 | Budget doppione per mese/categoria | Saltato (§5.3). |
| 32 | Importo in valuta senza decimali (JPY) | Nessun arrotondamento: si conserva il `Decimal`. Android: `Amounts` → centesimi come oggi. |

---

## 9. Sicurezza (OWASP mobile, il file è input non fidato)
- Limiti di dimensione/righe/lunghezze (§5), nessuna esecuzione di contenuti, nessun URL seguito.
- Parser JSON standard (no `NSKeyedUnarchiver`); profondità e dimensioni limitate dal limite file.
- Nessun dato del file nei log (solo conteggi). Il diario e i backup stanno in `Application Support` con protezione file
  `completeUntilFirstUserAuthentication` (iOS) / memoria interna dell'app (Android), esclusi dalla condivisione.
- Importo sempre via `Decimal`/`BigDecimal` da testo, mai `Double`.

---

## 10. Impatti per modulo
> Zone delicate toccate (da autorizzare con S-71q): `Views/SettingsView.swift` (export v2: il codice dell'export va **estratto**
> in `Export/BackupExport.swift`, la View resta sottile), `Export/` (file nuovi). **Non si toccano** `Models/`, `Persistence/`,
> `Sync/`, `Auth/`, `Domain/`, ricorrenze, Intents.

| Modulo | iOS | Android |
|---|---|---|
| Export v2 | nuovo `Export/BackupExport.swift` (struct + builder), `SettingsView` lo usa | `data/JsonExport.kt` esteso |
| Lettura file | nuovo `Export/Import/ImportReader.swift` (v1, v2, CSV) | `data/import/ImportReader.kt` |
| Pianificazione | nuovo `Export/Import/ImportPlanner.swift` (puro) | `domain/ImportPlanner.kt` |
| Applicazione + diario + backup | nuovo `Export/Import/ImportApplier.swift` (`@ModelActor`) | `data/import/ImportApplier.kt` (transazione Room) |
| UI | nuova `Views/Import/ImportPreviewView.swift`, riga in `SettingsView` | `ui/screens/ImportScreen.kt`, riga in `SettingsSheets.kt` |
| Pausa sync | API esistente del lucchetto di `SyncService` (solo chiamata, nessuna modifica interna) | `SyncService.kt` idem |
| Documento master | sezione «Importare i dati» al checkpoint | — |

---

## 11. Test

### 11.1 Unitari (iOS `ImportPlannerTests`, `ImportReaderTests`, `BackupExportTests`; Android equivalenti)
- Vettori condivisi in `Fixtures/import/` (≥ 20 file): v2 completo, v1 di iOS e di Android reali (generati dall'export di oggi),
  CSV in 7 lingue, CSV con `;` e virgola decimale, file rotti, `formatVersion: 3`, doppioni, conflitti, trasferimenti v1 da ricomporre,
  gambe orfane, regole con occorrenze, budget doppione, righe non valide.
- **Andata e ritorno:** dati demo → export v2 → import in app vuota → export v2 → i due file sono identici (salvo `exportedAt`). Su entrambe
  le piattaforme e **incrociato** (export iOS → import Android → export Android = stesso contenuto).
- Invarianti: dopo «Aggiungi» del proprio backup nessun oggetto cambia; dopo «Sostituisci» l'app = file; dopo Annulla l'app = prima
  (confronto di istantanee); saldi di ogni conto identici prima/dopo il ripristino.
- Importi: nessuna perdita di precisione (`123456789.12`, `0.1`, JPY `1500`).

### 11.2 UI (XCUITest / Compose)
Import del backup demo in app vuota; Aggiungi con doppioni; Sostituisci con doppia conferma; Annulla dal banner; file non valido; AX-XL tedesco;
chiaro/scuro; screenshot in `.cantiere/tmp/s71/`.

### 11.3 Sync
Con `SyncRemote` finto: «Aggiungi» → upload solo dei nuovi; «Sostituisci» → cancellazioni propagate; secondo dispositivo allineato.

### 11.4 Stress test (skill `stress-test`: dati e sync)
20.000 movimenti: lettura + piano < 3 s, applicazione < 5 s su simulatore, memoria < 300 MB; primo upload con Protezione avanzata sul server finto.

---

## 12. Task (ramo `feature-import` da `main`)
Ordine: S-71q → S-71a → S-71b → (S-71c, S-71d) → S-71e → S-71f → S-71g → S-71s → S-71r. Regole come S-80: un commit per task,
intero target `MoneyTrackerTests` verde (mai `-only-testing` su singole `@Suite`), Android `./gradlew assembleDebug lintDebug testDebugUnitTest`.

| Task | Cosa | A chi | Ore |
|---|---|---|---|
| S-71q | Approvare il progetto e rispondere a Q1–Q4 | Matteo | 0,2 |
| S-71a | Export v2 iOS + Android (§4), estratto in `Export/BackupExport.swift`, fixture canonica e test andata/ritorno dell'export | Copilot (descritto, medio) | 4 |
| S-71b | iOS `ImportReader` + `ImportPlanner` puri + vettori (§5, §8) | Antigravity | 8 |
| S-71c | iOS `ImportApplier` (atomico, pausa sync, backup automatico, diario, Annulla) | Antigravity | 5 |
| S-71d | iOS UI anteprima/esito/Annulla (§6) | Antigravity | 5 |
| S-71e | Android lettore + pianificatore + applicatore (traduzione 1:1, stessi vettori) | Antigravity | 9 |
| S-71f | Android UI (parità S-71d) + `android-parita.md` | Antigravity | 5 |
| S-71g | Testi 7 lingue (§6) | redattore | 1 |
| S-71s | Stress test + collaudo + Commissione | collaudatore (skill `stress-test`) | 3 |
| S-71r | Prova reale: export iPhone → import Android e ritorno; Sostituisci + Annulla | Matteo | 0,3 |
| **Totale** | | | **≈ 40 h impresa** + 0,5 h Matteo |

Fase successiva facoltativa (solo se Matteo dice sì a Q2): **S-71h · CSV di altre app con abbinamento colonne** (data, descrizione, importo,
eventuale tipo/categoria; anteprima delle prime 5 righe) ≈ 10 h.

---

## 13. Rischi
- **R1 Sostituisci cancella anche il cloud** → doppia conferma, backup automatico, Annulla (I6–I8).
- **R2 Precisione importi** nel JSON (numeri letti come `Double`) → lettura dal testo (§4), test dedicati.
- **R3 Differenze iOS/Android nel formato** → fixture unica e test incrociati.
- **R4 Upload massivo cifrato lento** → misurato in S-71s; se serve, task separato su `Sync/` (non in questo progetto).
- **R5 Ogni funzione futura dimentica l'import** → regola nel PIANO: chi aggiunge dati estende export v2 **e** import nello stesso task (S-80o, S-81, S-82 già lo prevedono).

---

## 14. Domande per Matteo (con raccomandazione)
- **Q1 Annulla:** disponibile 7 giorni o fino al prossimo import? **Consigliato: 7 giorni** (poi il backup automatico resta altri 23 giorni, recuperabile su richiesta).
- **Q2 File di altre app** (CSV di banche, Excel di altre app di spese): in v1 **no**, consigliato come fase successiva S-71h (≈ 10 h) dopo aver visto se qualcuno lo chiede; i conti bancari arriveranno con S-60. Vuoi S-71h in coda?
- **Q3 «Apri con Bucktrail» da File/Mail** (tocco sul file e si apre l'app): richiede di registrare l'app per tutti i `.json` (comparirebbe ovunque) oppure un'estensione propria `.bucktrail` (il file non sarebbe più un `.json` leggibile da tutti). **Consigliato: no in v1**, solo «Importa dati…» in Impostazioni.
- **Q4 Dove salvare il backup automatico:** solo nella memoria privata dell'app (consigliato, invisibile) oppure anche visibile in File › Bucktrail (utile ma è un file con tutti i dati in chiaro sul telefono). **Consigliato: solo privato.**
