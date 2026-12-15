# MoneyTracker — Documento Completo

*App iOS finanza personale per il mercato italiano · Aggiornato: dicembre 2026 · Versione 3.57 (app 2.0 COCI)*

> **Nome visualizzato:** l'app compare sotto l'icona come **"Bucktrail"** (`INFOPLIST_KEY_CFBundleDisplayName`). La cartella e il target Xcode si chiamano `MoneyTracker`. Il bundle identifier iOS è `com.bucktrail.app`.

---

## 1. Visione e Posizionamento

### L'idea centrale

Una singola app, pagamento una tantum, che sostituisce carta e penna, fogli Excel, quattro app diverse, il commercialista per le cose semplici, e la testa piena di conti da fare. Apri l'app e sai esattamente dove sei, dove stai andando, e cosa puoi permetterti adesso.

### Posizionamento in una frase

*"L'unica app italiana che conosce le tue banche, capisce le tue abitudini, e ti dice esattamente cosa puoi permetterti — adesso."*

### Differenziatori chiave

- **Italiana di design e cultura**: non una traduzione di un'app americana. Pensata per conti italiani, banche italiane, fisco italiano.
- **Completamente offline**: zero dipendenza da server, zero rischio di shutdown.
- **Una tantum**: in un mercato dominato da abbonamenti, il pagamento unico è un messaggio di fiducia.
- **Privacy radicale**: nessun dato condiviso, nessuna pubblicità, nessun tracking.
- **Design minimale**: funziona anche per chi non ha mai usato un'app di finanza.

### Modello di business

**Attuale:** build iOS 2.0 COCI per uso personale di Matteo. Lancio rimandato a data indefinita.

**Al lancio App Store:** acquisto una tantum **€4,99** — accesso completo, nessun abbonamento, nessuna pubblicità.

**Futuro (monetizzazione aggiuntiva):** Piano Premium opzionale €1,99/mese per connessione bancaria automatica, AI Financial Coach, sync Supabase cross-device, Modalità Coppia/Famiglia.

---

## 2. Stack Tecnico e Architettura

| Componente | Tecnologia |
|---|---|
| Linguaggio | Swift 6.0 (strict concurrency) |
| UI Framework | SwiftUI |
| Persistenza | SwiftData (`@Model`, `ModelContext`, `FetchDescriptor`) |
| Concorrenza | Swift 6 `@MainActor`, structured concurrency con `Task` |
| Notifiche | UserNotifications (`UNCalendarNotificationTrigger`, `UNTimeIntervalNotificationTrigger`) |
| Shortcuts/Siri | AppIntents framework (`AppIntent`, `AppShortcutsProvider`) |
| Logging | OSLog (`Logger.persistence`, `.recurring`, `.classifier`) |
| Sicurezza DB | `NSFileProtectionComplete` su SQLite WAL/SHM |
| Cloud Sync | Supabase (SDK integrato, in sviluppo) |
| iOS target | iOS 17+ |
| Android | Kotlin, Jetpack Compose, Room v3 (`03_CODICE/bucktrail-android`). Parità con iOS sulle schermate B0–B11 |
| Localizzazione | 7 lingue (IT, EN, ES, FR, DE, ZH-Hans, JA) |
| Architettura | MVVM implicita, computed properties SwiftUI-native |
| Xcode project | `PBXFileSystemSynchronizedRootGroup` (auto-scan cartelle) |

### Pattern architetturali

- **Singleton:** `NotificationManager.shared`, `FormatterCache` (entrambi `@MainActor`)
- **NSCache:** `CategoryClassifier.resultCache` per risultati di classificazione
- **Transferable:** `CSVFile` con `DataRepresentation` (nessun file temp su disco)
- **AppStorage:** persistenza preferenze UI (`hideBalance`, `monthlyReportEnabled`, filtri)
- **UserDefaults:** soglie saldo (keyed by account UUID, evita migration SwiftData)

---

## 3. Struttura del Progetto

```
MoneyTracker/                    ← Source principale
├── MoneyTrackerApp.swift        ← Entry point, container SwiftData, seed categorie
├── Auth/
│   ├── AppLockGate.swift        ← Blocco biometrico app
│   ├── BiometricAuthenticating.swift
│   ├── LoginView.swift          ← Login Supabase
│   ├── SignUpView.swift
│   └── SupabaseManager.swift    ← Client Supabase, auth, sync
├── Debug/
│   └── DemoDataSeeder.swift     ← Dati demo per testing
├── Domain/
│   ├── AccountBalanceCache.swift ← Cache saldi calcolati
│   ├── AuditLogger.swift
│   ├── CategoryClassifying.swift ← Protocollo classificazione
│   ├── KeywordCategoryClassifier.swift ← Classificatore keyword on-device
│   ├── NotificationManager.swift ← Notifiche locali budget/saldo
│   ├── NotificationScheduling.swift
│   ├── RecurrenceCalculator.swift ← Occorrenze virtuali deterministiche (UUIDv5)
│   ├── RecurringMaterializer.swift ← Materializza le occorrenze dovute
│   ├── RecurringSeriesEditor.swift ← Modifica/salta/termina/elimina serie
│   └── RecurringSeriesDetector.swift ← Rilevamento passivo serie
├── Export/
│   └── PDFReportGenerator.swift ← Generazione PDF mensile
├── Formatting/
│   ├── CurrencyFormatting.swift  ← Estensioni Double/Date
│   └── FormatterCache.swift      ← Singleton formatter costosi
├── Intents/
│   └── AddExpenseIntent.swift    ← Apple Shortcuts integration
├── Models/
│   ├── Account.swift
│   ├── Budget.swift
│   ├── Category.swift
│   ├── Goal.swift
│   └── Transaction.swift
├── Persistence/
│   ├── Logging.swift
│   ├── ModelContextSaving.swift
│   └── SchemaMigration.swift
├── Resources/
│   └── CategoryKeywords.json    ← Keywords per classificazione automatica
├── Sync/
│   └── SyncService.swift        ← Sync Supabase (in sviluppo)
├── Views/
│   ├── AccountsView.swift
│   ├── AddTransactionView.swift
│   ├── AddTransferView.swift
│   ├── AuditLogView.swift
│   ├── BudgetView.swift
│   ├── CategoryManagementView.swift
│   ├── Components/              ← Componenti «Sentiero» (HeroCard, MovementRow, TrailView, FloatingTabBar, ...)
│   ├── ContentView.swift        ← Tab bar flottante + FAB
│   ├── DashboardView.swift      ← Home
│   ├── GoalsView.swift
│   ├── PianificaView.swift
│   ├── SettingsView.swift
│   ├── StatisticsView.swift
│   ├── Theme.swift              ← Design system completo
│   └── TransactionsView.swift
├── [*.lproj]                    ← Localizzazioni (it/en/de/fr/es/ja/zh-Hans)
└── Assets.xcassets/
MoneyTrackerTests/               ← Unit test (XCTest)
MoneyTrackerUITests/             ← UI test (XCUITest, simula uso reale)
├── UITestSupport.swift          ← Classe base, helper navigazione/FAB
├── TransactionFlowUITests.swift ← Aggiungi/modifica/elimina movimento
├── AccountFlowUITests.swift     ← Aggiungi/modifica/elimina conto
├── CategoryFlowUITests.swift    ← Aggiungi/modifica/elimina categoria
└── NavigationStressUITests.swift ← Uso intensivo: tab switching, sheet ripetuti
docs/
└── MoneyTracker.pdf             ← Questo documento (unico riferimento)
graphify-out/                    ← Knowledge graph del progetto
```

**Automazione notturna** (fuori dal repo, in `~/Desktop/NightTestApp/`):
uno script (`run_nightly_tests.sh`) lanciato ogni notte alle 4:00 da un
LaunchAgent (`~/Library/LaunchAgents/com.moneytracker.nightlytests.plist`)
esegue gli XCUITest su simulatore; se falliscono, invoca Claude Code headless
per analizzare e correggere il codice, riprova fino a 5 volte, scrive
`report_notturno.md` nella root del progetto e apre una Pull Request con le
correzioni. Vedi sezione 10 per i dettagli del funzionamento.

---

## 4. Modelli Dati

### Account

Rappresenta un conto bancario, carta, portafoglio o investimento.

| Campo | Tipo | Descrizione |
|---|---|---|
| `id` | UUID | Identificatore univoco |
| `name` | String | Nome del conto (es. "Carta Unicredit") |
| `type` | String | Tipo: conto corrente, carta, contanti, investimento |
| `initialBalance` | Double | Saldo iniziale inserito dall'utente |
| `isArchived` | Bool | Se archiviato, non appare nelle liste attive |
| `isExcludedFromTotal` | Bool | Se escluso, non concorre al saldo totale in home |
| `colorHex` | String | Colore personalizzato |

**Computed:** `currentBalance` (solo tx `isDone == true`), `futureBalance` (tutte le tx), `plannedDelta` (differenza futuro–attuale).

**Relazioni:** `transactions: [Transaction]` (cascade delete), `budgets: [Budget]` (cascade delete).

### Transaction

| Campo | Tipo | Descrizione |
|---|---|---|
| `id` | UUID | Identificatore univoco |
| `name` | String | Descrizione (es. "Affitto", "Stipendio") |
| `amount` | Double | Importo |
| `date` | Date | Data della transazione |
| `type` | String | "expense" o "income" |
| `isFixed` | Bool | Spesa/entrata fissa ricorrente |
| `isDone` | Bool | true = già effettuata, false = pianificata |
| `isTransfer` | Bool | Fa parte di un trasferimento tra conti |
| `transferGroupId` | String | UUID condiviso tra le due gambe di un trasferimento |
| `category` | String | Categoria assegnata |
| `recurringFrequency` | String | Frequenza: vuoto / daily / weekly / monthly / yearly |
| `account` | Account? | Relazione con il conto |

### Budget

| Campo | Tipo | Descrizione |
|---|---|---|
| `id` | UUID | Identificatore univoco |
| `category` | String | Categoria a cui si applica |
| `limit` | Double | Limite mensile in valuta |
| `account` | Account? | Opzionale: limita il budget a un conto specifico |

### Goal (Obiettivo di risparmio)

| Campo | Tipo | Descrizione |
|---|---|---|
| `id` | UUID | Identificatore univoco |
| `name` | String | Nome obiettivo |
| `emoji` | String | Emoji selezionata dall'utente |
| `targetAmount` | Double | Importo target |
| `currentAmount` | Double | Importo risparmiato finora |
| `hasDeadline` | Bool | Se ha una scadenza |
| `deadline` | Date? | Data scadenza opzionale |

### Category

| Campo | Tipo | Descrizione |
|---|---|---|
| `id` | UUID | Identificatore univoco |
| `name` | String | Nome categoria |
| `iconName` | String | Nome SF Symbol |
| `isDefault` | Bool | Le categorie default non sono eliminabili |

### FormatterCache (performance)

Singleton centralizzato per formatter costosi. Ricrea i formatter solo quando cambia la valuta o la locale — elimina N allocazioni `NumberFormatter`/`DateFormatter` per ogni render di ogni row.

- `currencyFormatter()` — `NumberFormatter` currency riutilizzato
- `monthYear` — `DateFormatter("MMMM yyyy")` singleton
- `dayMonth` — `DateFormatter("d MMM")` singleton
- `shortMonth` — `DateFormatter("MMM")` singleton per grafici

---

## 5. Design System (Theme.swift)

### Palette colori — «Sentiero»

Concetto: **verde, linea piena = già successo; ambra, tratteggiato = pianificato/atteso**. Tutti i colori sono adattivi (`Color(lightHex:darkHex:)`), nessun `preferredColorScheme`.

| Token | Light | Dark | Uso |
|---|---|---|---|
| `DS.ink` | `#121614` | `#F1F3EF` | Testo primario |
| `DS.paper` | `#F3F4EF` | `#0E1210` | Sfondo schermata (bg) |
| `DS.surface` | `#FFFFFF` | `#171C19` | Card, liste, tab bar |
| `DS.smoke` | `#5B635E` | `#9AA39D` | Testo secondario (inkSecondary) |
| `DS.fog` | `#DCDFD8` | `#2A332E` | Bordi, riempimenti neutri |
| `DS.divider` | `#ECEEE9` | `#232A26` | Separatori di riga, track barre |
| `DS.accent` (`positive`) | `#1F7A4D` | `#5FD19B` | Entrate, FAB, progress OK |
| `DS.planned` / `plannedText` | `#B45309` / `#8A4A0C` | `#F2A65A` | Pianificato, soglia 80% (testo < 18 pt: `plannedText`) |
| `DS.danger` (`negative`) | `#B42318` | `#F26B5E` | Budget sforato |
| `DS.transfer` | `#2F6FB0` | `#6FA8E0` | Trasferimenti |
| `DS.hero`, `heroText`, `heroSecondary`, `heroDivider`, `heroAccent`, `heroPlanned` | — | — | Card scura (superficie scura in entrambi i temi) |

Le varianti `*Soft` (`accentSoft`, `plannedSoft`, `dangerSoft`) sono gli sfondi dei badge. Valori dark e scarti dall'handoff: `DECISIONI.md` D-005.

**Tinte categoria** (`CategoryTint`): 4 tinte (verde, ambra, blu, viola) assegnate per nome — mappa fissa per le 14 predefinite, hash FNV-1a del nome per le personalizzate (nessuna modifica al modello). **Tipografia** (`DS.Typo`): Space Grotesk (titoli, importi) e Inter (testo) nel bundle, Dynamic Type via `relativeTo:`, fallback SF Pro, importi con cifre tabulari.

### Spacing

`DS.Space.xs / s / m / l / xl / xxl` — sistema a scala fissa per coerenza visiva.

### Componenti riutilizzabili

Componenti «Sentiero» (`Views/Components/`, ciascuno con `#Preview` light/dark):

| Componente | Descrizione |
|---|---|
| `Card` | Contenitore standard su `DS.surface` con raggio `cardRadius` |
| `HeroCard` | Card scura (token `hero*`, raggio 24): titolo, importo grande, divisore e riga secondaria (es. «Atteso») |
| `HomeHeroCard` | Hero della Home: «Saldo attuale», `TrailView`, «Saldo atteso» e riepilogo pianificati |
| `TrailView` | Il «sentiero»: curva del saldo del mese, tratto pieno verde = reale, tratteggiato ambra = proiezione (nascosta a VoiceOver); i dati arrivano da `Domain/BalanceTrail` |
| `MovementRow` | Riga movimento: icona con tinta categoria, nome (una riga), metadati, importo sempre intero |
| `FilterChip` | Chip di filtro, stile primario o secondario, stato attivo |
| `SegmentedPill` | Selettore a pillola generico |
| `ProgressBar` | Barra di avanzamento; annuncia a VoiceOver il valore reale anche oltre il 100% |
| `BudgetStatus` | Badge testuale di stato budget («Soglia 80%», «Sforato») |
| `PlanningBudgetCard` / `PlanningGoalCard` / `PlanningProgressRing` | Card e anello di Pianifica (budget e obiettivi) |
| `FloatingTabBar` | Tab bar flottante a 5 voci (id `tab_*`); la `TabView` nativa resta sotto con barra nascosta. Il **FAB** (58×58, `DS.accent`) sta in `ContentView` (`fabButton`, `fabMenu_*`) e cambia azione per tab |

Componenti di base in `Theme.swift`, ancora in uso:

| Componente | Descrizione |
|---|---|
| `SectionLabel(text:)` | Intestazione sezione in uppercase con letterspacing |
| `PrimaryButton(title:action:)` | Bottone principale (sheet di inserimento, export CSV) |
| `GhostButton(title:action:)` | Bottone secondario testo-only |
| `ThinDivider()` | Separatore sottile in `DS.fog` |
| `MonthBar` | Selettore mese (Statistiche, Pianifica) con label via `FormatterCache` |
| `UnderlineSegment` | Selettore entrata/uscita nello sheet di inserimento |
| `EmptyStateView(icon:title:subtitle:cta:)` | Empty state coerente con CTA opzionale |
| `FixedTotalTile` | Mini-card «Spese fisse»/«Entrate fisse» della Home |

`HeroAmount` e `DSTransactionRow` sono ancora definiti in `Theme.swift` ma non più usati da nessuna vista (sostituiti da `HeroCard` e `MovementRow`).

### Modalità chiara e scura

Full support Light/Dark mode nativo SwiftUI, senza override manuali.

### App Icon (Assets.xcassets/AppIcon.appiconset)

Grafico a barre crescenti in stile minimale (`DS.ink` su light, `DS.paper`-inverso su dark), con l'ultima barra colorata in oro/ambra come accento — il verde/rosso di `DS.positive`/`DS.negative` resta riservato ai saldi in-app, quindi l'icona usa un colore distinto. Tre varianti richieste da iOS 18+: `AppIcon_light_1024.png`, `AppIcon_dark_1024.png`, `AppIcon_tinted_1024.png` (quest'ultima in scala di grigi, colorata dal sistema quando l'utente sceglie un tema icone personalizzato). Tutti e tre i PNG sono 1024×1024 senza canale alpha (richiesto da Apple).

---

## 6. Funzionalità Implementate

### Home (DashboardView)

- **Header** — data del giorno, wordmark «Bucktrail», pulsanti occhio (nascondi importi) e ingranaggio (Impostazioni)
- **Hero con sentiero** — `HomeHeroCard`: «Saldo attuale» (totale dei conti inclusi) con sotto la `TrailView`, la curva del mese (verde pieno = reale, ambra tratteggiato = proiezione, serie da `Domain/BalanceTrail`, ricalcolata solo al cambio dei dati)
- **Saldo atteso** — la card Sentiero mostra il saldo di fine mese quando la previsione varia per effetto dei movimenti pianificati o dei crediti inclusi. «Da recuperare» ha un badge su due righe con etichetta e importo. Il riepilogo numerico dei pianificati non appare più nella card.
- **Conti** — carte in scroll orizzontale (nome, saldo, saldo futuro se diverso). Link «Gestisci» porta al tab Conti; il pulsante a cursori apre selezione/ordinamento (`HomeAccountOrderSheet`), ordine persistito via `@AppStorage`
- **Nascondi saldo** — pulsante occhio: hero, carte conti e tile mostrano gli importi oscurati (`•••• ` + simbolo della valuta). Stato persistito via `@AppStorage("hideBalance")`
- **Fissi del mese** — mini-card affiancate "Spese fisse"/"Entrate fisse": somma di tutte le transazioni `isFixed` del mese corrente (pagate o da pagare, `isDone` ignorato). Ciascuna mostrabile/nascondibile indipendentemente da Impostazioni → Home (`@AppStorage("showFixedExpensesTotal")`/`("showFixedIncomeTotal")`); rispetta "Nascondi saldo" (`hideBalance`)
- **Ultimi movimenti** — collassabile, con link «Vedi tutti» verso il tab Movimenti. Ultime 4 transazioni non fisse (`MovementRow`). Swipe sinistra = Elimina, tap o menu contestuale = Modifica
- **Cache della proiezione** — la curva del saldo e la proiezione Home sono in cache e si ricalcolano solo quando cambiano i dati (correzione della Commissione del 2026-11-24)
- **Da confermare** (S-73f/g) — sezione ambra per i movimenti pianificati con data già passata e non confermati. Solo segnalazione: conferma con un tocco (✓) o swipe, il saldo scala nel giorno della data originale. I movimenti di conti archiviati non compaiono. Sezione nascosta se vuota; i calcoli non cambiano
- **Regola della previsione** (S-41, S-73c) — un movimento singolo non ricorrente, se ancora da effettuare, pesa sulla previsione solo nel mese della sua data. I giroconti pianificati restano fuori dalla previsione. I movimenti effettuati fanno parte del saldo registrato. Le serie ricorrenti conservano la propria regola (`ProjectionRules.swift`)
- Il tema non si sceglie: l'app segue il sistema (chiaro/scuro)

### Movimenti (TransactionsView)

- **Pagina unica** (S-12): titolo, pulsante filtri avanzati (con badge del numero di filtri attivi), impostazioni, ricerca per nome e chip restano fermi; cambia solo la lista sotto
- **Chip tipo:** Tutti · Fisse · Trasf. · Uscite · Entrate (stessa pagina) + **Ricorrenti**, che apre una pagina a sé
- **Zona sotto i chip:** menu **Mese ▾** (questo mese, precedente, successivo, ±6 mesi), menu **Categoria ▾** e, se attivi, chip verde dei filtri avanzati con ✕ per rimuoverli. Filtri combinabili
- **Filtri avanzati** persistiti via `@AppStorage` (importo min/max, periodo personalizzato con le sue date, che sostituisce il filtro mese). Valgono anche per le occorrenze virtuali «Serie programmate» dei mesi futuri (S-38)
- **Da confermare** (S-73f/g): stessa sezione ambra della Home, in cima alla lista, solo nel mese corrente senza ricerca né date personalizzate
- **Lista:** movimenti pianificati in cima nella sezione «In arrivo · pianificati», poi card giornaliere (più recenti in cima) con subtotale del giorno solo visivo (trasferimenti esclusi), righe `MovementRow`
- **Swipe destra:** "Conferma"/"Pianificato" per i movimenti fissi o non ancora effettuati (trasferimenti inclusi); la modifica si apre dal tap sulla riga
- **Swipe sinistra:** Elimina (singola o entrambe le gambe del trasferimento via `transferGroupId`, con conferma)

### Aggiunta Transazione (AddTransactionView)

- Campi: nome (con categorizzazione automatica on-device), importo, tipo (uscita/entrata), categoria, conto, data
- Toggle "Già effettuato" (isDone), Toggle "Spesa fissa" (isFixed)
- Attivando "Spesa fissa" disattiva automaticamente "Già effettuato"
- Data futura ⇒ movimento pianificato in automatico, su iOS e Android (S-73c/d). In modifica, una fissa «già effettuata» resta fatta (S-73e)
- Un movimento pianificato con data passata mostra «Già effettuato» in modifica, per confermarlo dal form (S-73i). Non cambia i calcoli
- Categorizzazione automatica: prima la categoria dell’ultimo movimento effettuato con nome esattamente uguale (ignorando maiuscole, accenti e spazi in eccesso), poi keyword matching on-device senza rete. La cronologia esclude pianificati e trasferimenti; l’ordine usa `createdAt` (inserimento, anche per movimenti retrodatati). Se la categoria dell’ultimo movimento è stata eliminata si passa alle parole chiave, senza recuperare scelte precedenti. Nessuna nuova tabella o sync.
- La categoria dalla cronologia è preselezionata e indicata da «Ultima usata»; l’utente può sovrascriverla manualmente e il nuovo movimento salvato guiderà il prossimo inserimento. In modifica il movimento stesso è escluso dalla ricerca.
- Keyboard navigation: importo → nome → `.done` (auto-save)
- Reset form corretto al riutilizzo (load() resetta tutto quando editing == nil)

### Trasferimenti (AddTransferView)

- Seleziona i conti «Da» e «A», inserisci l’importo e aggiungi un titolo facoltativo. Con il campo vuoto appare «Trasferimento».
- In Movimenti il giroconto compare una volta, con il percorso tra i conti e l’importo senza segno. Il modulo e la riga non mostrano una categoria.
- Le due scritture collegate dal `transferGroupId` alimentano i rispettivi saldi correnti quando il giroconto è effettuato. Statistiche, spese fisse, budget e previsione escludono i giroconti come voci di entrata o spesa.
- «Già effettuato» è attivo all’apertura. Il pulsante passa fra «Trasferisci» e «Pianifica».

### Conti (AccountsView)

- **Saldi futuri** (S-73a/b): la «→» sotto ogni conto e «A conti fatti» usano la stessa regola della Home (vedi Home, «Regola della previsione»). Cambia solo il numero; conti esclusi e archiviati restano come prima
- Lista: prima conti inclusi nel totale, poi esclusi (badge "escluso")
- **Swipe:** destra = Modifica, sinistra = Elimina (con haptic)
- **Context menu** (long press): Modifica / Escludi-Includi / Archivia / Elimina
- **Conti archiviati:** riga tratteggiata «Archiviati» con conteggio, che si apre sulla sezione separata (testi in `DS.smoke` opaco, leggibili: contrasto 5,60:1 chiaro / 7,28:1 scuro). Context menu: Ripristina / Elimina definitivamente
- Hero patrimonio: saldo attuale + futuro dei conti inclusi; conti raggruppati per tipo (raggruppamento solo visivo, totali di gruppo senza gli esclusi)
- Nuovo conto non escluso → aggiunto automaticamente in home
- **Modifica saldo attuale:** il campo mostra e accetta sempre il saldo *reale* (`currentBalance`), non il saldo iniziale interno. Su un conto con transazioni già registrate, digitare un nuovo valore non sovrascrive lo storico: viene creata una transazione di rettifica ("Rettifica saldo", categoria dedicata) per la sola differenza, datata oggi — così il conto riparte esattamente dal numero inserito senza dover registrare le spese/entrate mancanti una per una. Su un conto senza transazioni il valore aggiorna direttamente il saldo iniziale, come prima.

### Pianifica: Budget e Obiettivi (PianificaView)

Il tab Pianifica ha un selettore a pillola Budget / Obiettivi, con hero ad anello e card dedicate (`PlanningBudgetCard`, `PlanningGoalCard`); il pulsante + (44×44) apre gli editor esistenti.

### Budget (BudgetView)

- Budget per categoria con limite mensile in valuta
- Barra di avanzamento con badge testuale di stato (`BudgetStatus`: «Soglia 80%» in ambra, «Sforato» in rosso; soglie lette dalla logica esistente)
- Filtro opzionale per conto specifico
- Storico budget (ultimi mesi) via `BudgetHistorySheet`
- Notifiche locali quando ci si avvicina o supera il limite

### Obiettivi (GoalsView)

- Nome + emoji, importo target, importo attuale, deadline opzionale
- Barra di avanzamento e percentuale completamento
- VoiceOver completo: nome, %, importi, deadline, stato completato

### Statistiche (StatisticsView)

- Header con titolo, pulsante PDF e impostazioni; selettore mese (`MonthBar`)
- Tre tile del mese: Uscite · Entrate · Netto
- **Andamento:** grafico a barre affiancate entrate/uscite per mese (Swift Charts, `BarMark` con `position(by:)`), con scelta **6M / 12M** e «Uscite medie»
- **Per categoria:** elenco delle uscite del mese con percentuale, importo e barra con la tinta della categoria (non c'è più il grafico a torta)
- Confronto con il mese scorso (frecce ▲/▼ e importo), se esiste un mese precedente con spese
- Media mensile degli ultimi 12 mesi (uscite ed entrate)
- Confronto annuale: anno corrente vs anno precedente (uscite ed entrate)
- Esportazione PDF mensile (via `PDFReportGenerator`)
- Esportazione CSV (via `Transferable`, nessun file temp su disco)
- Loading indicator animato durante generazione PDF/CSV

### Impostazioni (SettingsView)

- Cambio valuta (€, $, £, ¥, ecc.) — si aggiorna dinamicamente ovunque via `Double.currencySymbol`
- Lingua: l'app segue la lingua di sistema (7 lingue supportate); una scorciatoia apre le impostazioni iOS dell'app
- Nessuna selezione del tema: l'app segue il sistema chiaro/scuro (mai `preferredColorScheme`)
- Toggle "Report mensile PDF" — notifica locale il 1° di ogni mese alle 10:00
- Avviso saldo basso per conto (persistito in UserDefaults)
- **Automazioni (iOS):** «Siri» apre «Automazioni Siri», con le frasi per aggiungere una spesa, aggiungere un’entrata e chiedere il saldo. «Pagamenti con il telefono» raccoglie la configurazione Apple Wallet, la cassetta delle bozze, i conti collegati (per nome della carta su iOS, ultime 4 cifre su Android) e gli esercenti memorizzati. «Comando rapido» importa «Aggiungi movimento» e guida al tocco posteriore doppio o triplo. Le guide usano schermate ingrandibili.
- Sezione "Home": toggle indipendenti per mostrare/nascondere le mini-card "Spese fisse mensili"/"Entrate fisse mensili"
- Sezione "Cache" (tra "Info" e "Account", S-93b, identica su iOS e Android): pulsante primario Sentiero (`Libera X,X MB`, calcolato in tempo reale fuori dal main thread; se 0 byte diventa `Niente da pulire` disabilitato) senza alert di conferma, con due righe di spiegazione in `inkSecondary` (`DS.smoke`) e feedback aptico + toast leggero non bloccante dopo la pulizia. Elimina solo dati temporanei rigenerabili (`URLCache`, `Library/Caches` escluse cartelle di sistema/SQLite gestite da iOS, `tmp/`, `Documents/Inbox` su iOS; `cacheDir` e `externalCacheDir` su Android, inclusi file PDF/CSV/JSON residui) senza mai toccare database SwiftData/Room, Keychain/AndroidKeyStore, chiavi/backup E2E, preferenze, backup automatici di import, `AuditLogger`, cassetta bozze Wallet o memoria SQLite.
- Sezione "Dati": «Importa dati…» (backup JSON o CSV esportato dall'app, con anteprima) e «Annulla ultima importazione» per 7 giorni. Limiti noti di import/export:
  - **File oltre 50 MB:** l'import rifiuta i file sopra 50 MB, anche quando il sistema non ne dichiara la dimensione (lettura a blocchi). Il backup JSON esportato supera i 50 MB oltre circa 90.000 movimenti: sopra questa soglia l'export non si può reimportare.
  - **Importi con più di 2 decimali:** Android salva gli importi in centesimi, mentre l'export iOS passa da `Double`. Con più di 2 decimali i due export possono differire nelle ultime cifre (Android arrotonda al centesimo). Con importi reali a 2 decimali coincidono.
  - **CSV non in UTF-8** (Latin-1, UTF-16): non si legge. Il messaggio suggerisce di salvarlo in UTF-8.
  - Il diario per l'Annulla si scrive e si legge fuori dal main thread. La riga «Annulla ultima importazione» legge solo una piccola intestazione (`journal-header.json`, accanto a `journal.json`), che per i diari più vecchi viene ricreata alla prima lettura.

### Biometria (Auth/)

- `AppLockGate` protegge Bucktrail con Face ID, Touch ID o codice su iOS e con autenticazione di sistema su Android. Se il blocco è attivo e disponibile, la copertura appare appena l’app perde il primo piano e resta fino allo sblocco. Su iOS copre anche le finestre modali. Su Android la finestra protetta usa `FLAG_SECURE`.
- Login/SignUp Supabase (in sviluppo per sync cloud)

### Shortcuts Apple (Intents/)

- «Aggiungi spesa su Bucktrail» e «Aggiungi entrata su Bucktrail» chiedono i dati mancanti, inclusi descrizione, importo, conto e categoria. «Bilancio Sentiero» restituisce i saldi dei conti su righe separate e si può importare da Automazioni Siri.
- «Aggiungi movimento» è il comando rapido da associare al doppio o triplo tocco posteriore.

### Pagamenti con il telefono (Wallet), giroconti e memoria (S-93a / S-83 archiviato)

- **Ambito lancio 1.0 (S-93a, 9 dicembre 2026):** le notifiche bancarie generiche (app banca, SMS, Nexi, profili banca, catalogo bancario e giroconti fusi da banca) sono **archiviate** dietro `BankFeatureFlags.genericNotificationsEnabled = false` su iOS e Android (codice e test conservati per `S-83-post`). Per la 1.0 resta attivo solo il collegamento con **Wallet** (iOS: Comandi → Automazione → Transazione/Wallet → «Registra pagamento Wallet»; Android: `NotificationListenerService` limitato al solo pacchetto ufficiale Google Wallet `com.google.android.apps.walletnfcrel`).
- **Conti collegati al Wallet:** nella modifica del conto e in Impostazioni → Automazioni → «Pagamenti con il telefono» → «Conti collegati» ogni conto digitale ha l’interruttore «Pagamenti con il telefono (Wallet)» e «Gestisci associazioni». **iOS:** l’elenco contiene i nomi delle carte come compaiono nel titolo della notifica di Wallet (es. «buddy»); il nome si aggiunge a mano oppure si associa da solo confermando la prima bozza; un nome appartiene a un solo conto e l’interruttore resta acceso solo se c’è almeno un nome. Il comando rapido già pronto passa titolo, testo e data della notifica. **Android:** elenco delle ultime 4 cifre (validazione e controllo conflitti), come prima. Le associazioni salvate non vengono perse.
- **Giroconti manuali:** un giroconto tra conti propri appare come una sola riga, con importo senza segno, senza categoria e con titolo facoltativo. I giroconti restano fuori da spese, entrate, statistiche, budget e previsione.
- **Memoria interna (senza pannello UI):** la memoria personale SQLite per account (`MemoryService`, esclusa da backup e sync) resta attiva in background su iOS e Android per assistere inserimento manuale, bozze Wallet, Siri e rimborsi; il pannello utente «Cosa ha imparato Bucktrail» è stato rimosso dalla UI per la 1.0 (`BankFeatureFlags.memoryPanelEnabled = false`). Con S-93a la memoria si aggiorna in tempo reale al salvataggio dei movimenti manuali e propone categoria, conto abituale («Ultimo usato») e chip cliccabile per importo ricorrente («Solitamente …»).

### Tour archiviato

Fino al tag `tour-v1` l'app aveva un **onboarding tour a due livelli**: una panoramica lineare (`TourStep`/`OverviewStep`, uno step per tab con spotlight) e mini-tour contestuali (`ContextualHint`, spotlight + card «Ho capito»), pilotati da `TourManager` e disegnati da `TourOverlayView` tramite gli ancoraggi `.tourAnchor(...)`. Con il redesign «Sentiero» è stato **rimosso dal codice** (cartella `MoneyTracker/OnboardingTour/`, `TourFlowUITests`, ancoraggi nelle viste, voce «Rivedi tour» e banner hint in Impostazioni, stringhe `tour.*`/`hint.*` nelle 7 lingue). La **modalità demo** resta invariata.

- **Tag:** `tour-v1` (annotato, su GitHub), commit `1853496`.
- **Ripristino:** `git checkout tour-v1 -- MoneyTracker/OnboardingTour MoneyTrackerUITests/TourFlowUITests.swift`, poi ricablare overlay (`.overlayPreferenceValue(TourAnchorKey…)` in `MoneyTrackerApp`), ancoraggi `.tourAnchor` nelle viste e stringhe `tour.*`/`hint.*` sulla nuova grafica.
- Le chiavi `UserDefaults` del tour rimaste sui dispositivi sono innocue.

### Spese divise e crediti da recuperare (S-80, iOS e Android)
- **Divisione:** nel form di un nuovo movimento il tipo «Diviso con altri» permette di scegliere le persone e le quote (parti uguali o diverse); la «tua quota» è quella che pesa sul budget e sulle statistiche. Si può anche segnare una spesa esistente «da rimborsare» e rimuovere o modificare la divisione.
- **Crediti:** ciò che gli altri ti devono compare come «Da recuperare» nella card Sentiero della Home e in Conti; il saldo atteso a fine mese include i crediti aperti. Gli incassi si registrano su un conto a scelta e possono essere parziali.
- **Filtro «Da rimborsare» (Movimenti):** segmenti Aperti, Saldati e Archiviati, totale del filtro e riepilogo «Per persona». Una spesa saldata può essere archiviata o riaperta; se si elimina un rimborso il credito si riapre.
- Dati e traduzioni nelle 7 lingue; l'oscura importi vale anche qui. Non ci sono ancora promemoria né integrazione con i contatti dell'iPhone.

### Ricorrenze Automatiche (serie virtuali, D-008/D-009)

- Ogni serie è una `RecurringRule` (sincronizzata, schema V3); le occorrenze hanno ID deterministico (UUIDv5 da regola + data originale), così più dispositivi non creano duplicati. `Transaction.templateId` punta alla regola. I template legacy (`recurringFrequency`) non generano più copie.
- Creazione: in `AddTransactionView` (solo nuova transazione) il picker "Ricorrenza" crea regola e prima occorrenza in un unico salvataggio.
- `RecurringMaterializer` crea come pianificate (`isDone = false`) le occorrenze dovute, mai storico retroattivo oltre il mese corrente. Avvii: login (dopo il sync), foreground (`scenePhase == .active`, anche offline/demo) e cambio giorno (`significantTimeChange`). Gli errori compaiono in un alert localizzato (`RecurrenceOperationStatus`).
- `RecurrenceEditorView`: ambiti *solo questa* (nome, importo, note, data nello stesso mese), *questa e successive* (split della serie), *tutte*; azioni *salta mese*, *termina da qui*, *termina dopo questa*, *elimina* con conferma. Le copie già fatte (`isDone`) restano invariate.
- Movimenti: tab "Ricorrenti" mostra le serie programmate (importo, frequenza, prossima, stato) accanto alle serie rilevate; nei mesi futuri le occorrenze **virtuali** compaiono in una sezione separata, etichettate «esclusa dai totali», e non entrano mai in totali, saldi o filtri importo.
- Sync: le regole viaggiano su Supabase; una regola locale non viene persa se il remoto è vuoto. La prova reale a due dispositivi è ancora da fare.

### Localizzazione

7 lingue (IT, EN, ES, FR, DE, ZH-Hans, JA). Le stringhe stanno in file `Localizable.strings` per lingua (non uno String Catalog): 395 chiavi in en/de/es/fr/ja/zh-Hans; il file italiano ne ha 89 perché l'italiano è la lingua di sviluppo e fa da testo di ripiego (la differenza è preesistente, da confermare che sia voluta). Accessibility labels localizzate con `String(localized:)` (non string interpolation italiana).

### Haptic Feedback

- Swipe "Modifica": haptic soft
- Swipe "Elimina": haptic medium
- Tutti i bottoni distruttivi: haptic medium

---

### Android (`03_CODICE/bucktrail-android`)

- Prima app Android in Kotlin, Jetpack Compose e Room (v3, con migrazione dalla prima build). Parità con iOS sulle schermate B0–B11: Home, Conti, Movimenti (filtri, trasferimenti, swipe, annulla), Pianifica, Statistiche, ricorrenze e impostazioni.
- Export PDF, CSV e JSON; notifiche; blocco app; cronologia; modalità demo; widget e scorciatoie.
- Login e sync Supabase: provati solo con un server finto. La build debug usa un URL finto e non tocca il cloud. La build release usa il Supabase reale (scelta voluta). La prova reale a due dispositivi è ancora da fare.
- Guardia anti-cancellazione del cloud: se il database locale è vuoto o cala in modo anomalo, la sync chiede conferma esplicita. Le righe remote non valide vengono ignorate senza bloccare il pull.
- Verifica: 247 test JVM verdi; collaudo 🟢 del 2026-11-23 (verbale in `.cantiere/`); stress test con 10 bug corretti.

### Protezione avanzata (cifratura end-to-end) — interruttore ACCESO in release (S-50p)

Cifratura end-to-end facoltativa della sync, costruita su iOS e Android (S-50). Progetto completo: `.cantiere/progetto-e2e-sync.md`.

- **Interruttore:** acceso in release dal 2026-11-26 (S-50p): `E2EFeature.isEnabled = true` (iOS) e `BuildConfig.E2E_ENABLED = true` (Android). Nelle build di debug resta spento salvo l'argomento `-E2EEnabled YES` (iOS) o `-Pe2e=true` (Android), così i test del caso «spento» continuano a girare. Una volta pubblicato acceso non si torna indietro: per fermare nuove attivazioni c'è `allowNewActivations`.
- **Dove si trova:** Impostazioni → sezione «Sicurezza», riga «Protezione avanzata» (nascosta in modalità demo, senza accesso o se il server non supporta la funzione). Testi con chiavi `e2e_*` identiche sulle due piattaforme, nelle 7 lingue.
- **Crittografia (solo primitive di sistema, nessuna dipendenza nuova):** AES-256-GCM per ogni riga; una chiave dati casuale (DEK) avvolta due volte: con la **frase di sicurezza** (PBKDF2-HMAC-SHA256, 600 000 iterazioni, almeno 10 caratteri, distinta dalla password dell'account) e con la **chiave di recupero** (160 bit casuali, 32 caratteri in 8 gruppi da 4, HKDF-SHA256). Ogni riga cifrata è legata a tipo, id e utente: se il server la sposta o la altera, viene rifiutata.
- **Chiave solo sul dispositivo:** la DEK sta nel Keychain iOS (`ThisDeviceOnly`, niente iCloud Keychain) o in Android Keystore. Frase e DEK non lasciano mai il telefono in chiaro; reset della password Supabase senza effetti sui dati.
- **Sul server (Supabase):** tabella `mt_vault` (una riga per record: `id`, `user_id`, `kind`, `key_id`, `payload` cifrato) e `mt_e2e` (stato e chiavi avvolte). Il server conserva solo dati illeggibili. Un trigger sulle 5 tabelle `mt_*` rifiuta le scritture in chiaro quando la protezione è attiva: una versione vecchia dell'app smette di sincronizzare, ma non può sovrascrivere né rimettere in chiaro i dati.
- **Attivazione verificata e reversibile:** sync completa e backup locale, poi copia cifrata nel vault. Prima di cancellare la copia in chiaro (che nel frattempo resta congelata), il vault si rilegge e si confronta riga per riga col dispositivo: contatori, id, campi, ricevuta SHA-256. Se la verifica fallisce due volte c'è il rollback automatico; finché lo stato è `migrating` c'è anche il pulsante «Annulla attivazione». Ogni passo riprende da dove si era interrotto.
- **Altri dispositivi:** dopo l'accesso compare «Sblocca la sincronizzazione». Si inserisce la frase o la chiave di recupero e la DEK viene salvata sul dispositivo. Finché non si sblocca, la sync è in pausa e le modifiche locali restano in attesa senza perdersi.
- **Gestione (con Face ID / codice del dispositivo):** cambio della frase, nuova chiave di recupero (la precedente smette di funzionare), disattivazione. La disattivazione rimette i dati in chiaro sul server, li verifica e solo dopo cancella il vault.
- **Frase e chiave perse:** i dati sul cloud non si possono recuperare (l'avviso compare prima dell'attivazione). «Ho perso frase e chiave» → «Ricomincia da questo dispositivo» cancella i dati cifrati sul server e riparte in chiaro con i dati del telefono. È irreversibile; se il telefono è vuoto, anche il cloud resta vuoto.
- **«Protezione avanzata disattivata»:** se la protezione sparisce dal server mentre il dispositivo ha ancora la chiave, l'app non torna in chiaro da sola. Si blocca e chiede: «Continua senza protezione» (se l'utente l'ha disattivata da un altro dispositivo) oppure «Esci dall'account» (se non è stato lui). Così chi ruba il token o amministra il database non può farsi ricaricare i dati in chiaro.
- **Eliminazione account:** la cancellazione di `mt_vault` e `mt_e2e` è garantita dal server (`on delete cascade` da `auth.users`). Al logout la chiave locale si cancella.
- **Limiti dichiarati:** il server vede l'account (id ed email), l'id e il tipo di ogni record (quindi **quanti** conti, movimenti, budget, obiettivi e ricorrenze ci sono), la dimensione approssimativa di ogni riga, quando si sincronizza e da quale IP. Può cancellare righe o rimettere una versione precedente della stessa riga, ma non creare dati falsi leggibili. Non protegge un telefono sbloccato in mano ad altri. Una frase debole resta un rischio.
- **Stato (26 novembre 2026):** completata e collaudata (S-50a…y). Accesa nelle build di rilascio iOS e Android (in debug resta spenta, salvo `-E2EEnabled YES` / `-Pe2e=true`); provata anche su APK release R8. FAQ e informativa privacy del sito aggiornate in italiano e inglese. Resta la prova reale di Matteo con un account di prova su due dispositivi.

### Tour e guida (S-91i / S-91a, iOS e Android)

Sistema completo di orientamento in-app in stile Sentiero (`MoneyTracker/Guide/` su iOS e `03_CODICE/bucktrail-android/.../ui/guide/` su Android), fedele ai mockup approvati e interamente adattivo (tema chiaro/scuro, Dynamic Type fino ad AX-XL / `fontScale` fino a 1.5–2.0, schermi da 360dp, 7 lingue):

- **Benvenuto (`WelcomeView.swift` / `WelcomeScreen.kt`):** 4 schermate iniziali con anteprime native adattive (SwiftUI su iOS, Compose `HorizontalPager` su Android; zero immagini statiche con testo fisso), «Salta», puntini di avanzamento, «Avanti» / «Inizia». Compare una sola volta al primo avvio (`UserDefaults` su iOS, DataStore `bucktrail_guide_prefs` su Android) ed è rivedibile in qualsiasi momento da Impostazioni → Guida → «Rivedi il benvenuto». Su Android le anteprime e i testi rispecchiano la piattaforma (Widget Saldo, Riquadro Impostazioni rapide, Blocco con biometria o PIN).
- **Giro guidato interattivo (`GuideStore.swift` / `GuideController.kt`, `SpotlightOverlay.*`, `GuideCatalog.*`, `GuideAnchor.*`):** lavora esclusivamente in modalità demo (la attiva in automatico all'avvio e ripristina i dati reali dell'utente alla chiusura senza toccarli). Scelta capitolo con 5 capitoli (Capitolo 1 «Le basi» consigliato, 18 tappe totali: 17 senza Wallet), modale «Fatto» a fine capitolo con «Prossimo capitolo» / «Torna ai tuoi dati». L'overlay unificato usa un registro live delle geometrie reali (`onGeometryChange` su iOS; `onGloballyPositioned` con `positionInRoot() + size` e `GuideAutoScrollEffect` su Android, montato sia sul root sia su ogni `Dialog`/`SheetPage` incl. `SplitDetailScreen`), velo edge-to-edge con ritaglio pari-dispari e anello `#5FD19B`, buco pass-through per i gesti reali, `BackHandler` su Android, posizionamento intelligente della bolla e salto automatico in sicurezza se un'ancora manca. Sul Capitolo 5 Android presenta il riquadro Impostazioni rapide (`QuickAddTileService`), il widget Saldo (`BalanceWidget`) / pressione lunga sull'icona e Google Wallet.
- **Mappe a pallini numerati (`GuideMapOverlayLayer`):** 10 mappe su 8 aree (Home×2, Movimenti, Nuovo movimento×2, Pianifica, Statistiche, Conti, Impostazioni×2 — quest'ultima aggiornata con Wallet S-93a e Cache S-93b, senza «Cosa ha imparato»; su Android Home 1/2 include anche il pallino 7 sul FAB `+`), accessibili da Guida → Mappe e dal pulsante `?` in Impostazioni. Pallini 24 pt/dp ancorati alla geometria reale + legenda compatta collassabile.
- **12 suggerimenti contestuali (`GuideTipEngine.*`, `GuideTipCard.*`):** motore deterministico persistito localmente (`UserDefaults` / DataStore, mai sincronizzato) con regole identiche su entrambe le piattaforme (max 1 visibile sull'intera app, max 1 nuovo all'ora, max 2 comparse o 1 per T05/T06/T12, sparizione definitiva su ✕ o al primo uso della funzione, silenzio in demo/benvenuto/giro/mappe/paywall/fogli, riattivabili da Guida → «Rivedi i suggerimenti»).
- **6 stati vuoti (`GuideEmptyStateView`):** Home (con «Aggiungi» + «Guarda la demo»), Movimenti, Budget, Obiettivi, Conti, Abitudini (+ testo vuoto Da rimborsare).
- **Centro Guida e «Primi passi» (`GuideHubView.swift` / `GuideHubSheets.kt`, `GuideGettingStartedCard.*`):** accessibile da Impostazioni → Guida (Giro guidato, Primi passi, Mappe, Registrare senza aprire l'app, Pagamenti con il telefono, Gesti utili allineati a `SwipeRules`, Protezione avanzata, Prova e acquisto dietro `StoreConfig.isPaywallEnabled`, Rivedi il benvenuto, Rivedi i suggerimenti) + scheda «Primi passi» in Home con barra progresso e spunte automatiche (sparisce a 5/5 o su ✕).

---

## 7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)

> **Aggiornamento 2026-11-24:** Commissione Suprema, giro 2: 10/10 su tutti i giudici dopo 4 correzioni (debug Android con URL finto, stringa demo, cache della proiezione Home, separatore dell'ultima riga). Verbale in `.cantiere/commissione-suprema-2026-11-24.md`.

> **Stato attuale (checkpoint del 2026-11-17):** build verde, **90 test unitari** e **45 UI test** verdi (run completo). Dopo il redesign la Commissione Suprema (6 giudici, 2026-11-17, su `main` @ dd473ca) ha dato **7,0 / 10** di media: Sicurezza 6 · Architettura 7 · Logica 8 · Performance 8 · Robustezza 7 · Lingua/UX 6. Rilievi principali: push di sync con `try?` che può svuotare il cloud, ~40 stringhe non tradotte, `parseAmount` permissivo (correzioni in coda nel piano). Il voto e i bug sotto restano come storico dell'audit originale.

| Area | Voto |
|---|---|
| Architettura | 7/10 |
| Qualità codice / Bug | 7.5/10 |
| Performance | 7/10 |
| Standards / Manutenibilità | 7.5/10 |
| Sicurezza | 8/10 |
| **Totale** | **7.2/10** |

### Cosa funziona bene

- Swift 6 strict concurrency rispettata ovunque — zero data races
- OSLog strutturato con subsystem/category separati
- `NSFileProtectionComplete` sul database SwiftData
- Formula injection prevention nel CSV export
- Design system coerente (`DS` namespace, `EmptyStateView`, componenti «Sentiero» in `Views/Components/`)
- `LazyVStack` per liste lunghe (no List con altezza fissa)
- Notifiche con ID idempotenti (remove-then-add)
- VoiceOver completo su tutti i componenti principali

### Bug risolti (sessioni precedenti)

| ID | Problema | Stato |
|---|---|---|
| BUG-01 | `DashboardView` List + frame fisso → testo troncato con Dynamic Type | ✅ Fixato → LazyVStack |
| BUG-02 | `GoalsView.load()` → "1000.0" invece di "1000" | ✅ Fixato → `truncatingRemainder` |
| BUG-03 | `CategoryStat.id` UUID instabile → rompeva diffing SwiftUI | ✅ Fixato → computed var stabile su `name` |
| BUG-04 | `print()` di debug in `TabBarFrameCapture` → console noise su layout hot-path | ✅ Fixato → rimossi 7 print |
| PERF-01 | Allocazione `NumberFormatter`/`DateFormatter` per ogni render | ✅ Fixato → `FormatterCache` singleton |
| SEC-01 | `try!` su `ModelContainer` in Shortcuts → crash dell'estensione | ✅ Fixato → `try?` + guard con errore user-visible |
| i18n-01 | Sezione Siri non tradotta in nessuna lingua | ✅ Fixato → 10 chiavi aggiunte a tutti i 6 file |
| i18n-02 | Accessibility labels in italiano hard-coded | ✅ Fixato → `String(localized:)` ovunque |
| PERF-02 | `€` hardcoded in `AddAccountView` e `AddTransferView` | ✅ Fixato → `Double.currencySymbol` |

### Issue residue (non critiche)

| ID | Problema | Priorità |
|---|---|---|
| PERF-R01 | `Account.currentBalance` O(n_tx) — scala male con >5000 tx | Alta — v2 |
| PERF-R02 | `@Query` senza fetchLimit in DashboardView | Media |
| SMELL-01 | `CategoryManagementView` sezione vuota → bare Text | Bassa |
| SMELL-02 | `AddGoalView`, `AddBudgetView` senza `@FocusState` | Media |
| SEC-02 | `NotificationManager.isEnabled` non verifica autorizzazione OS effettiva | Media |
| SEC-04 | `CheckBalanceIntent` biometric policy rimossa (API iOS 26 cambiata) | Bassa |

---

## 8. Roadmap

### Livello 2 — Necessario per essere competitivi

| Feature | Stato |
|---|---|
| Tour onboarding / discoverability | 🗄️ Archiviato (tag `tour-v1`, vedi «Tour archiviato») |
| Widget schermata Home e Lock Screen (WidgetKit + AppGroup) | ☐ |
| Ricorrenze automatiche | ✅ Implementato |
| Apple Watch App (watchOS target + WatchConnectivity) | ☐ |
| Face ID / Touch ID blocco app | ✅ Implementato (AppLockGate) |
| Spese divise e crediti da recuperare (S-80) | ✅ Implementato su iOS e Android (vedi «Spese divise e crediti da recuperare» in §6 e v3.32+); progetto in `.cantiere/progetto-split-rimborsi.md` |

### Livello 3 — Feature WOW (differenziazione totale)

| Feature | Descrizione |
|---|---|
| **Connessione bancaria automatica** | GoCardless/Nordigen API (gratuito EU) — Intesa, UniCredit, Fineco, BancoBPM, Poste |
| **"Me lo posso permettere?"** | Shortcut conversazionale on-device: "scarpe 150€" → risposta immediata con contesto budget |
| **AI Financial Coach** | Report mensile automatico il 1° del mese, on-device. Opzionale: sintesi via Claude Haiku API |
| **Tracker abbonamenti** | Rilevamento automatico pagamenti ricorrenti, alert per abbonamenti non usati |
| **Punteggio Salute Finanziaria** | Score 0–100 settimanale su 5 dimensioni (budget, obiettivi, fondo emergenza, spese fisse, risparmio) |
| **Sync cross-device (Supabase)** | iPhone + iPad, offline-first, TLS + AES-256, last-write-wins |
| **Modalità Coppia/Famiglia** | Database condiviso via CloudKit o Supabase |
| **Split spese** | La divisione con crediti e rimborsi è già nell'app (S-80); resta da fare l'integrazione con i contatti dell'iPhone e l'invio automatico via iMessage/WhatsApp |
| **Calendario flusso di cassa** | Vista calendario con proiezione saldo giorno per giorno |
| **Tracciatore Patrimonio Netto** | Attivi – Passivi (banca + investimenti + immobili – mutuo + debiti) |
| **Feature fiscali italiane** | Bollette tracker, F24 tracker, Detrazioni fiscali 19%, 730 helper, TFR tracker |
| **Modalità "Stipendio → Zero"** | Zero-based budgeting guidato (metodologia YNAB) |

### Livello 4 — Futuro

Investimenti automatici (Directa/Fineco API), Crypto wallet tracker, FIRE Calculator, "Boomerang" confronto periodo anno scorso, Spesa emotiva, Marketplace partner opt-in, API pubblica.

---

## 9. Setup e Installazione

### Requisiti

- Mac con Xcode e SDK iOS compatibili con il progetto
- iPhone con iOS 26.5 o successivo. Le automazioni Apple Wallet usano l’app Comandi di iOS con l’azione «Registra pagamento Wallet».
- Cavo USB (prima volta)

### Build personale 2.0 COCI

La versione personale è una Release compilata con `-D COCI`. Sull’iPhone di Matteo si aggiorna sopra Bucktrail con `.cantiere/strumenti/installa-coci.sh`, dopo il suo via. Se cambia lo schema dati, prima si prova la migrazione e Matteo esporta un backup. Lo stesso script rinnova la firma personale.

### Installazione da sorgente su dispositivi di sviluppo

1. Apri `MoneyTracker.xcodeproj` in Xcode
2. Signing & Capabilities → seleziona il tuo Team (Apple ID)
3. Collega iPhone al Mac con cavo → "Autorizza" sul telefono
4. Seleziona il tuo iPhone come dispositivo target
5. Premi ▶ (Play)
6. Prima volta: Impostazioni iPhone → Privacy e sicurezza → App per sviluppatori → Autorizza il tuo Apple ID

### Configurare il banner Shortcuts

1. App Comandi sul iPhone → "+" → "Aggiungi azione" → cerca "Money Tracker"
2. Seleziona "Aggiungi spesa"
3. `···` → "Aggiungi a schermata Home" o "Aggiungi a schermata di blocco"
4. Tocca l'icona → banner in cima → inserisci nome e importo → salvato senza aprire l'app

### Note

- **Firma personale:** con Apple ID gratuito dura fino a 7 giorni. Per la versione COCI si rinnova con `installa-coci.sh`.
- **Dati al sicuro:** SwiftData non cancella i dati durante gli aggiornamenti.
- **Trasferimento:** richiede almeno 2 conti non archiviati.

### Errori comuni

| Problema | Soluzione |
|---|---|
| "Signing failed" | Xcode → Signing & Capabilities → Team → seleziona Apple ID |
| App non si apre | Impostazioni → Privacy → App per sviluppatori → Autorizza |
| Firma personale COCI scaduta | Ricollega l’iPhone e rinnova con `installa-coci.sh` |
| "Personal teams do not support iCloud" | Non aggiungere iCloud/Push con Apple ID gratuito |

---

## 10. Changelog

> Nota: le versioni 3.1 e successive sono state assegnate retroattivamente il 2026-11-17, una per blocco di lavoro coerente, in ordine crescente nel tempo.

### v3.57 (15 dicembre 2026) — Accesso con Apple e Google ovunque, Android allineato, archivio schermate

- **Accesso con Apple e Google acceso** su iPhone (`SocialLogin.isEnabledInRelease = true`) e su Android (`SOCIAL_LOGIN_ENABLED = true` in release), anche se ancora non funzionanti: Google aspetta l'ID client (S-89q), Apple l'account a pagamento e l'abilitazione su Supabase (S-89r). Nessun identificativo inventato: i segnaposto restano «[DA COMPLETARE]» e i pulsanti mostrano un avviso chiaro. La build COCI firmata gratis non ha l'entitlement «Accedi con Apple»: il pulsante Apple darà errore finché non c'è l'account a pagamento.
- **Android**: nuovo pulsante «Continua con Apple» (apre l'accesso web di Supabase nel browser, ritorno su `bucktrail://auth-callback`, scambio del refresh token), accanto a «Continua con Google»; stringhe in 7 lingue; test unitari del ritorno e dell'indirizzo.
- **Android, avvisi del sentiero**: porting di `TrailRisk` (giorni in cui i pianificati portano un conto o il totale sotto zero, con proposta di trasferimento) e riquadro rosso sotto il sentiero della Home, che apre il trasferimento; testi in 7 lingue presi da iOS; 5 test.
- **Sito**: Apple e Google tornano in privacy, termini, FAQ «Serve un account?» e scheda «Nell'app» (IT/EN).
- **Archivio «screen app 100%»**: cartella `SOCIAL/screen-app-100/` con le catture di ogni schermata (schede, moduli, impostazioni e pagine collegate) in chiaro IT, scuro IT, chiaro EN, rifacibili con `.cantiere/strumenti/screen-app-100.sh` (test `AppScreenSweepUITests`).

### v3.56 (15 dicembre 2026) — Rifinitura di tutta l'app (iOS) e sito sulla 2.0 COCI
- **Tocco fuori chiude:** mese scelto in Statistiche e nuvoletta del sentiero si chiudono toccando qualsiasi punto dello schermo.
- **Veli a tutto schermo:** tenendo premuta un'icona lo sfondo si scurisce anche sopra e sotto, senza fasce chiare.
- **Riservatezza:** passando da un'app all'altra la schermata si sfoca.
- **Fogli:** barra in alto piena (il testo non scorre più sotto «Annulla») e tastiera che si abbassa trascinando.
- **Doppio tocco su Salva:** non può creare movimenti, trasferimenti, budget, obiettivi o categorie doppie. Se il salvataggio di un movimento o di un trasferimento fallisce, l'inserimento viene annullato: riprovando non nasce un doppione.
- **Budget:** «Giroconto» e «Rettifica saldo» non sono più proponibili; «Rettifica saldo» è tradotta in tutte le lingue.
- **Testi:** niente più titoli o scelte troncati in tedesco; in giapponese e cinese date nell'ordine anno, mese, giorno.
- **Avvisi di rosso:** il conto che presta viene controllato su tutto il mese; quattro frasi italiane rese più chiare.
- **Barra in basso:** il riquadro della barra arriva fino al bordo dello schermo e la barra sta al centro con lo stesso spazio sopra e sotto (14 punti, uguale al margine laterale); vale per tutte le schermate. Schermate del sito rifatte intere, senza lo spazio vuoto lasciato in alto dalla capsula «Modalità demo».
- **Sito:** tutte le schermate IT/EN rifatte dalla 2.0 COCI; testi allineati all'app (account, sincronizzazione, Protezione avanzata); tolte funzioni che non esistono (confronto con l'anno precedente, medie mensili).

### v3.55 (14 dicembre 2026) — Sentiero interattivo, avvisi di conto in rosso, importi che girano (iOS)
- **Sentiero:** parte quando la Home è visibile (non più coperto dall'apertura). Tocco o dito in orizzontale: nuvoletta con data e saldo atteso su oggi, sui giorni con movimenti in arrivo e a fine mese. Non cambia nessun dato; in verticale la pagina scorre come prima.
- **Quando compare:** solo finché resta una spesa fissa da confermare (anche scaduta dai mesi prima) o c'è un rosso in arrivo. Sostituisce la regola precedente (pianificati o crediti bastavano).
- **Avvisi:** se i pianificati portano sotto zero un conto o il totale, i punti diventano rossi, la nuvoletta spiega (quale conto, di quanto, quando si torna in positivo) e sotto il sentiero una riga apre il trasferimento già compilato da un conto che può coprire tutto il mese. I crediti da recuperare non contano; i conti esclusi dal totale non generano avvisi.
- **Statistiche:** tocco o scorrimento su un mese del grafico; «Per categoria» mostra quel mese con le barre animate. I riquadri in alto restano sul mese scelto con le frecce.
- **Importi:** nascondendo o mostrando, le cifre girano come un contatore e si fermano; tenendo premuto il patrimonio in Conti, come il saldo in Home. Segnaposto unico «•••• €».
- **Sincronizzazione:** silenziosa; messaggio di pochi secondi solo per assenza di rete o errore, una volta, e quando si risolve.
- **Aggiorna trascinando:** anello col sentiero al posto della rotellina, solo mentre il dito tira.
- **Animazioni delle firme** (giroconto che viaggia, importi digitati, categoria che vola, riordino conti, apertura righe) e vibrazione durante l'apertura, con domanda «Vibrazioni» al primo avvio.
- **Demo:** «Acconto vacanze» sulla carta mostra l'avviso.
- **Guida:** testi delle tappe, del suggerimento e dei punti «?» aggiornati, stessa lunghezza.
- **Android:** non ancora allineato a questa versione.

### v3.54 (14 dicembre 2026) — Barra a icone e scorciatoie, animazioni, vibrazioni, Wallet col nome carta
- **Barra in basso e scorciatoie (iOS + Android):** solo icone; tenendo premuta una scheda si apre il suo pannello senza cambiare schermata (l'icona scorre a sinistra). Calendario delle aperture tra le scorciatoie di Statistiche; «E se?» passa nelle scorciatoie della Home. In Statistiche, dove non c'è il «+», la barra si allunga; il «+» è più piccolo.
- **Animazioni:** sentiero della Home che si traccia, barre che si riempiono, mesi del grafico che salgono uno dopo l'altro, carte di Pianifica e calendario in sequenza, mese che scorre nel verso del tempo, spunta che si disegna al salvataggio (il giroconto viaggia tra due punti), riga appena creata evidenziata, modifica che si apre dalla riga (iOS), sentiero tratteggiato negli schermi vuoti. Spente con «Riduci movimento» (iOS) e «Rimuovi animazioni» (Android).
- **Gesti:** tieni premuto il saldo per nascondere o mostrare gli importi, il nome del mese per tornare a oggi, il grafico per leggere i mesi.
- **Vibrazioni:** interruttore in Impostazioni che le spegne tutte; tocchi brevi su segmenti, mese, salvataggio, eliminazione.
- **Wallet (iOS):** il conto si collega al nome della carta scritto nella notifica (non più alle 4 cifre), anche da solo alla prima conferma; comando rapido già pronto. Su Android restano le 4 cifre.
- **Guida più veloce:** i punti del «?» compaiono appena le posizioni sono stabili; il riflettore del giro guidato scivola fra le tappe della stessa schermata.
- **Correzione:** gli importi nei campi di modifica usano il separatore della lingua («12,50», non «12.5»).
- **Rifiniture dopo i test:** il «?» mostra i punti senza aspettare uno scorrimento inutile; il grafico non resta sbiadito se il gesto viene interrotto; la spunta compare solo a salvataggio riuscito.
- **Sito:** nuova scheda «Scorciatoie e gesti», testo dei pagamenti dal telefono aggiornato, schermate rifatte.

### v3.53 (11 dicembre 2026) — Animazione di apertura «Bucktrail» (iOS + Android)
- **Apertura animata:** all'avvio da app chiusa, prima di qualsiasi altra schermata (anche prima di Face ID/biometria e del login), il logo senza sfondo si costruisce in circa 3,4 secondi: salgono le tre barre, si disegna la linea, la freccia fa un piccolo rimbalzo e dalla terza barra parte l'onda di verde e ambra; poi compare la scritta «Bucktrail» (Space Grotesk Bold). Un tocco la porta subito alla fine; poi si dissolve. Non riparte se l'app torna dallo stand-by. Con «Riduci movimento» attivo mostra subito il fotogramma finale.
- **Logo finale al posto del cerchio a torta:** schermata di blocco (Face ID/biometria), caricamento, benvenuto e accesso, su iOS e Android. Dopo l'animazione parte la richiesta di sblocco.
- **Tecnica:** disegno nativo (SwiftUI `Canvas` / Compose `Canvas`), un solo orologio condiviso tra l'apertura a tutto schermo e il velo del blocco; spenta nei test automatici. La Launch Screen di iOS usa lo stesso fondo del tema (chiaro/scuro).

### v3.52 (11 dicembre 2026) — Sito pronto alla pubblicazione, termini completati, roadmap corretta
- **Sito (landing IT/EN):** pagella 100/100 (guardiano verde, Lighthouse 100 su tutte le voci, giudice Claude 100/100/100). Menu a tendina fino a 66rem con cambio lingua, barra su una riga, screenshot dell'app in inglese nella home inglese, pagine legali ridisegnate con link lingua e pulsante «Avvisami al lancio» (nome unico dell'azione). Sezioni IT/EN allineate.
- **Termini di utilizzo:** completati (legge applicabile, foro, modifiche), senza segnaposti; data 11 dicembre 2026.
- **Funzioni al lancio:** account con accesso Apple e Google e sincronizzazione tra i telefoni passano da «Dopo il lancio» ad «Al lancio» (decisione di Matteo, 11/12). Il codice di login resta spento finché non decide l'accensione (S-89/S-92).
- **Master:** la roadmap indica le spese divise come implementate.
- **Guardiano:** gira anche sul Mac e salva gli screenshot a menu aperto.

### v3.51 (11 dicembre 2026) — Gratis al lancio, sito allineato, Statistiche senza «Rettifica saldo» (iOS + Android + sito)
- **Modello:** al lancio l'app è gratuita per tutti (Wallet incluso); in futuro, quando deciderà Matteo, abbonamento per tutti con la banca diretta come livello alto. Paywall, prova di 7 giorni e login restano spenti. Niente più promesse «senza abbonamento» o «4,99 € una volta» in sito e social (decisione in `.cantiere/DECISIONI.md`).
- **Statistiche:** nel blocco «Per categoria» non compare più «Rettifica saldo» (non è una spesa); le percentuali sono sul totale delle categorie mostrate. Totali Uscite/Entrate/Netto invariati. Test su iOS e Android.
- **Comandi rapidi:** il link del comando «Aggiungi movimento» punta al nuovo comando di Matteo (domande aggiornate per le entrate). L'intent non cambia.
- **Sito (non pubblicato, da caricare a mano):** landing IT/EN, termini, privacy riscritti: «Gratis al lancio», funzioni di oggi (spese divise e rimborsi, pagamenti dal telefono, importa/esporta, Comandi, guida), sezione «Dopo il lancio» (banca diretta, valute, allegati, account e sincronizzazione, versione web, eventuali piani a pagamento). Screenshot nuovi dalla build di oggi.
- **Qualità:** Release iOS senza warning; suite UI completa 183 su 184 (1 instabile, verde da solo); Android 735 unitari verdi; scimmia 3/3; matrice iPad completa; il «nascondi importi» non si trascina più tra i test.

### v3.50 (11 dicembre 2026) — Missione QA «app impeccabile» (iOS + Android)
- **Privacy App Store (QA-001):** aggiunto `PrivacyInfo.xcprivacy` con i motivi richiesti per le API usate (preferenze, date dei file, spazio disco, uptime); test che ne controlla la presenza.
- **Importazione CSV (QA-002):** un CSV salvato da Excel su Windows (Windows-1252) con lettere accentate ora si legge, invece di essere rifiutato come «file illeggibile».
- **Arrotondamento unico (QA-004):** importi dettati a Siri e importi digitati usano la stessa regola (mezzo centesimo verso l'alto) su iOS e Android; prima 1.000 casi su 20.000 differivano di un centesimo, ora 0.
- **Testo gigante (QA-007/008):** intestazioni di Statistiche, Pianifica e Conti corrette a Dynamic Type massimo («PDF» non va più a capo, icone dentro lo schermo); test `HeaderLayoutUITests`.
- **Nuovi test, nessuna funzione cambiata:** simulazione nel tempo (7 profili, da 1 giorno a 5 anni, oltre 30.000 movimenti, 6 invarianti, guasti iniettati rilevati); misure di scala e velocità (Home 140 ms con 10.000 movimenti, 660 ms con 50.000); scimmia 3/3 (1.250 azioni, 0 crash); matrice di screenshot su iPhone Pro, SE, Pro Max e iPad (chiaro/scuro, testo piccolo/normale/gigante); tre «persone» (studente con tre spese di fila, utente di fretta che annulla, testo gigante in scuro).
- **Esito:** iOS 744 test unitari (743 verdi, 1 KO ambientale StoreKit), Android 735 unitari verdi. Rischi residui e bug minori (QA-003/005/006) in `QA/BUGS.md`.

### v3.49 (10 dicembre 2026) — Cambio password, pagine di conferma, testi delle mail (iOS + Android + sito)
- **Impostazioni → Cambia password** (iPhone e Android): password attuale (con «Password dimenticata?» sotto, stesso flusso del login), nuova password due volte con occhio, cinque regole in tempo reale (✕ rossa → ✓ verde: 8 caratteri, minuscola, maiuscola, numero, carattere speciale), «Conferma» grigio che diventa nero solo quando tutto è a posto; errore se la password attuale è sbagliata o la nuova è uguale; esito «Fatto» con spunta che si disegna. Per chi è entrato solo con Apple/Google: «Imposta una password» via email.
- **Pagine sul sito** (`account-confermato`, `reset-password`): conferma dell'account e scelta della nuova password con lo stesso modulo; «Fatto» con spunta verde e pulsante «Apri Bucktrail», oppure x rossa con «Riprova» e ciao@bucktrailapp.com; italiano e inglese.
- **Mail** (conferma account e reset, italiano + inglese) in `.cantiere/mail/`. I link non finiscono più su una pagina bianca.
- Nuove stringhe `pwd_*` in tutte e 7 le lingue; schema `bucktrail://` registrato anche su iPhone.

### v3.48 (10 dicembre 2026) — Animazioni e abbellimento grafico (iOS + Android)
- **Tab bar viva:** l'icona attiva rimbalza con una pillola che compare a molla, vibrazione leggera al tocco.
- **«+» che si apre:** ruota di 45° (tutto il quadrato, ombra compresa) e diventa «×»; le due voci escono a cascata su uno sfondo scuro che copre tutto lo schermo; toccando fuori si richiude.
- **Cifre che scorrono** nei saldi (Home, Conti, Statistiche) quando il valore cambia; **tick verde** con vibrazione dopo ogni movimento salvato; **Home a cascata** alla prima apertura dopo l'avvio; **grafico di Statistiche** che si disegna dal basso (entrando e cambiando 6/12 mesi).
- Con «Riduci movimento» (iOS) o animazioni di sistema spente (Android) tutto compare subito.
- **Mappa «?» di Impostazioni:** si apre dentro le Impostazioni già aperte (prima le chiudeva e le riapriva).
- Sfondo scuro del «+»: ottenuto scurendo lo sfondo dell'intera app, senza misurare lo schermo (una prima versione con misura continua rallentava l'app e bloccava i test UI: tolta).
- Non fatti (valutati troppo invasivi): tab bar che si riduce allo scroll, swipe colorato custom sulle righe, zoom del foglio «Nuovo movimento» dal «+».
- Provato prima in una copia separata («2.0 COPIA», ramo `copia-2-0`), poi portato in COCI con l'ok di Matteo. Test: Guida iOS e UI principali ok, Android 72 test ok, release R8 ok.

### v3.47 (10 dicembre 2026) — Tendina del «?» come «Primi passi» (iOS + Android)
- **Stessa logica e misure di «Primi passi»:** la mappa del «?» aperta sta sopra la tab bar a 12 pt dai bordi; chiusa diventa una pillola alta 58 a sinistra del «+» (in Statistiche, senza «+», da bordo a bordo). In Impostazioni sempre da bordo a bordo. Angoli a 20, stessa ombra.
- **Chiusura automatica:** se cambi scheda con una mappa aperta, o chiudi Impostazioni con la sua mappa aperta, la mappa si chiude come premendo «Chiudi» (demo compresa).
- Test: nuovo UI test iOS e Android; Guida iOS 11/11, Guida Android 5/5.

### v3.46 (10 dicembre 2026) — Stress test totale 360° iOS + Android
- **Tolto il «?» da Movimenti** (iOS e Android); la mappa di Movimenti resta nel Centro Guida.
- **Import, «Annulla» di un Sostituisci enorme:** con ~50.000 movimenti il backup automatico supera il tetto di 50.000 righe e l'Annulla falliva con «backup mancante». Ora il backup automatico, scritto dall'app stessa, non ha tetto righe (iOS `ImportReader`, Android `ImportReader`/`ImportApplier`).
- **Conti a testo accessibile (iOS):** il nome del conto non si spezza più a metà parola; icona, nome e importi si impilano.
- **Ordine dei conti stabile (iOS):** l'elenco dei conti ora ha un ordine deterministico (creazione, poi nome) in Conti e Home; prima dipendeva dall'ordine non garantito di SwiftData.
- **PDF Android:** scritto su file temporaneo e sostituito in un solo passaggio (mai un PDF a metà).
- **Test:** S-93f risolto (suite BankTransferDraftTests seriale); nuovi test «avanti nel tempo» (ricorrenze 4 anni, pause, 29 febbraio, ora legale; iOS e Android), volume 3 anni / 8 conti, giro visivo chiaro/scuro/tedesco+testo grande. Esito: iOS unitari 735 · UI 160 · Android JVM 725 · strumentati 72 · release R8 e lint ok · monkey 35.000 eventi senza crash.

### v3.45 (9 dicembre 2026) — S-91r3: tendina «Primi passi» a pillola, più fluidità (iOS + Android)
- **Primi passi chiusa:** pillola a sinistra del «+», stessa altezza (58) e stessi angoli, margine dal bordo e distanza dal «+» uguali (22). Mostra titolo, avanzamento, freccia e X.
- **Primi passi aperta:** stessa dimensione di prima, sopra la tab bar, copre il «+» in tutte le schermate.
- **Conti:** spazio sotto la card Patrimonio uguale a quello tra la card Budget e i budget (10); tolta la riga vuota del suggerimento che lo allargava.
- **Statistiche:** senza «+», la pillola Primi passi chiusa arriva fino al margine destro (22).
- **Fluidità:** «?» ora aspetta lo scambio demo, naviga e poi mostra la mappa; mappe e tour compaiono in dissolvenza; spostamento del buco e della bolla tra le tappe del tour più morbido; passaggio demo ↔ dati veri con dissolvenza; apertura/chiusura della tendina con molla.

### v3.44 (9 dicembre 2026) — S-91r2: seconda tornata di correzioni al tour (iOS + Android)

Tour: tasto «Indietro» in ogni tappa; l'occhio dei saldi (capitolo 4) non fa più avanzare da solo; nelle tappe «prova» lo scorrimento verticale è bloccato ovunque, anche dentro il riquadro; i riquadri dei gesti (righe, conti, Da confermare) sono a tutta larghezza e restano fermi; «Da recuperare» evidenzia solo il blocco; con la tastiera aperta in «Nome e importo» la bolla non copre il campo. Primi passi diventa una tendina dal basso (si alza e si abbassa, X per chiudere, sparisce da sola a lista completata). Guida: tolte le voci «Mappe» e «Rivedi i suggerimenti» (le Mappe si aprono solo dal «?»; tutti i 12 suggerimenti sono già spiegati nel tour). Pulsante «?» ora anche in Home, Statistiche, Pianifica e Nuovo movimento (non nel foglio Trasferimenti, che non ha mappa). Demo: parte fresca a ogni capitolo e a ogni «?», e torna allo stato iniziale quando si spegne; il «?» porta sempre alla schermata giusta. Pallini delle mappe: i chip dei Movimenti non coprono più il testo.

### v3.43 (9 dicembre 2026) — S-91r / S-91s: correzioni al tour dopo la prova di Matteo e pulsante «?» contestuale

Tour (iOS + Android): il riquadro evidenziato resta fermo mentre si scorre una riga (Movimenti, Conti, Da confermare) e «Da confermare» non ha più vuoto sopra il titolo; la tappa «Nome e importo» è modificabile dentro il tour (la bolla lascia posto alla tastiera); Primi passi spuntabili e de-spuntabili (la scelta manuale prevale sul calcolo automatico), in Guida come sezione di punti con barra e freccia che riavvia da capo; le Mappe si aprono sempre sui dati demo; i suggerimenti compaiono uno alla volta anche dopo «Rivedi i suggerimenti»; il capitolo «Spese divise» rigenera la demo se non ha più un credito aperto. Pulsante «?» contestuale in Movimenti e Conti (apre la mappa della schermata); Home, Statistiche e Pianifica non lo hanno perché la barra è già piena. Dettaglio in `.cantiere/tmp/s91s-aiuto.md`.

### v3.42 (9 dicembre 2026) — S-93z: collaudo finale notte S-93/S-91

Chiuso dal capocantiere: correzioni al tour iOS/Android e alla pulizia cache, test iOS (11 UI + 732 unitari) e Android verdi, controllo visivo a campione contro il mockup. Dettaglio in `.cantiere/tmp/collaudo-s93z.md`.

### v3.41 (9 dicembre 2026) — S-91a: Tour guidato, Benvenuto, Mappe, Suggerimenti, Stati vuoti e Guida (Android)

- **Modulo `com.bucktrail.android.ui.guide` (10 file Kotlin/Compose):** implementato in parità con iOS S-91i ma con forme, dimensioni e meccanismi nativi Android: Benvenuto (4 schermate `HorizontalPager` con illustrazioni Compose adattive), Giro guidato in modalità demo (scelta capitolo, 5 capitoli, 18 tappe interattive con `GuideAnchorRegistry` live su `positionInRoot() + size`, `GuideAutoScrollEffect` su coordinate reali, Canvas EvenOdd + anello `#5FD19B`, 4 quadranti bloccanti + buco pass-through, `BackHandler`), 10 Mappe a pallini numerati (incl. FAB `+` su Home e Cache S-93b su Impostazioni 2/2), motore `GuideTipEngine` in DataStore (`bucktrail_guide_prefs`) per i 12 suggerimenti contestuali, 6 stati vuoti, Centro Guida (+ Gesti utili, Mappe, guida rapida Android con attivazione diretta Tile/Widget, «Rivedi il benvenuto», «Rivedi i suggerimenti») e scheda «Primi passi» in Home.
- **Adattamenti Android e 7 lingue:** Capitolo 5 dedicato a riquadro Impostazioni rapide (`QuickAddTileService`, 5.1), widget Saldo (`BalanceWidget`) / pressione lunga icona (5.2) e Google Wallet (5.3, S-93a). 301 chiavi `guide_*` tradotte in tutte le 7 lingue (`it`, `en`, `de`, `es`, `fr`, `ja`, `zh-Hans`) con audit automatico anti-termini iOS e zero chiavi orfane.
- **Verifiche e controllo visivo rigoroso:** `assembleDebug`, `assembleRelease` (con R8 e `lintVitalRelease`), `lintDebug`, tutta la suite unitaria Android (`GuideTourAndTipsTest` 6/6) e i test UI Compose (`GuideS91UiTest` + regressione su `CacheCleanupUiTest`, `ShortcutSetupUiTest`, `HomeHeroCreditsUiTest`, `LedgerCrudUiTest`, `LayoutRegressionTest`) verdi. Catturate e ispezionate 90 schermate reali su `Bucktrail_API_36` (54 tema chiaro, 12 tema scuro, 12 tedesco `de-DE` con `font_scale=1.5`, 12 profilo compatto `360×760 dp`), con 0 difetti aperti (`.cantiere/tmp/s91-controllo-android.md`, `.cantiere/tmp/s91-parita.md`).

### v3.40 (9 dicembre 2026) — S-91i: Tour guidato, Benvenuto, Mappe, Suggerimenti, Stati vuoti e Guida (iOS)

- **Modulo `MoneyTracker/Guide/` (10 file):** implementato l'intero sistema Tour e Guida iOS sul mockup approvato Sentiero: Benvenuto (4 schermate con anteprime SwiftUI adattive), Giro guidato in modalità demo (scelta capitolo, 5 capitoli, 18 tappe interattive con gesti reali e modale «Fatto», ripristino sicuro dei dati reali), 10 Mappe a pallini numerati su ancore reali, motore `GuideTipEngine` in `UserDefaults` per i 12 suggerimenti contestuali (T01–T12), 6 stati vuoti, Centro Guida in Impostazioni → Automazioni (+ Gesti utili, Mappe, sotto-pagine informative, «Rivedi il benvenuto», «Rivedi i suggerimenti») e scheda «Primi passi» in Home con spunte automatiche.
- **Allineamenti di prodotto:** Wallet al posto della banca generica (S-93a, nessuna traccia di «Cosa ha imparato Bucktrail»), sezione «Cache» nella Mappa Impostazioni 2/2 (S-93b), gesti Conti uniformati a `SwipeRules.swift` (S-91u), «Prova e acquisto» visibile solo quando `StoreConfig.isPaywallEnabled` è attivo (spento in Release). 295 nuove chiavi localizzate nelle 7 lingue (it, en, de, es, fr, ja, zh-Hans).
- **Verifiche e controllo visivo rigoroso:** 732/732 unit test (`GuideTourAndTipsTests` 7/7 + `CoreLocalizationAuditTests` 3/3), `GuideS91UITests` 8/8 (benvenuto unico, Capitolo 1 con conferma reale, Salta/background/ripresa, Capitoli 2–5 completi, Guida/Gesti/Rivedi benvenuto/10 mappe/tip, stati vuoti, DE XL, Dark Mode), 17/17 test UI di regressione su 8 classi esistenti (`AccountFlow`, `AccountsSwipeUniformity`, `AutomationSettings`, `CacheCleanup`, `OverduePlanned`, `TransactionFlow`, `WalletAssociations`, `WhatIf`). Ispezionati 57 screenshot reali su iPhone 18 Pro B (`.cantiere/tmp/s91-controllo-ios.md`, 0 difetti aperti).

### v3.39 (9 dicembre 2026) — S-93b: pulsante «Pulisci cache» in Impostazioni (iOS e Android)

- **Sezione «Cache» in Impostazioni (iOS e Android):** posizionata tra «Info» e «Account» con struttura identica sulle due piattaforme. Pulsante primario Sentiero adattivo chiaro/scuro (`DS.ink`/`DS.paper` su iOS, `c.ink`/`c.surface` su Android; stato disabilitato `fog`/`smoke`) con peso calcolato realmente fuori dal main thread (`Libera X,X MB` / `Niente da pulire`), nessun alert di conferma, due righe compatte di spiegazione in `inkSecondary` (`smoke`) nelle 7 lingue (senza troncamento anche in tedesco e testo grande) e feedback immediato con aptico + toast capsule non bloccante (`Cache pulita · liberati X,X MB`).
- **Motore sicuro (`AppCacheCleaner` su iOS e Android):** elimina esclusivamente dati rigenerabili e residui temporanei (`URLCache.shared`, `Library/Caches` escluse directory di sistema iOS e file gestiti da `URLCache`, `tmp/`, `Documents/Inbox`, cache in memoria `AccountBalanceCache` su iOS; `cacheDir` e `externalCacheDir` + azzeramento handle export temporanei su Android), con blocco difensivo di symlink esterni e nomi di file utente. Mai toccati database SwiftData/Room, Keychain/AndroidKeyStore, chiavi/backup E2E, preferenze, backup automatici import, `AuditLogger`, cassetta bozze o memoria.
- **Verifiche:** iOS 725/725 unitari (`AppCacheCleanerTests` 6/6, `CoreLocalizationAuditTests` 3/3) + `CacheCleanupUITests` 2/2 (chiaro, scuro, DE AX-XL, navigazione e export PDF post-pulizia) + 6 screenshot verificati; Android `assembleDebug`, `lintDebug` (0 errori), 711/714 unitari (3 saltati, `AppCacheCleanerTest` 4/4) + `CacheCleanupUiTest` chiaro e scuro su `Bucktrail_API_36` + 4 screenshot verificati.

### v3.38 (9 dicembre 2026) — S-93a: archiviazione notifiche bancarie generiche, solo Wallet + ultime 4 cifre e memoria manuale (iOS e Android)

- **Archiviazione generico:** introdotto `BankFeatureFlags` condiviso concettualmente tra iOS e Android (`genericNotificationsEnabled = false`, `memoryPanelEnabled = false`). Spenti tutti gli ingressi, la UI, le stringhe visibili e `RegisterFromNotificationIntent` delle notifiche bancarie generiche/SMS/Nexi/catalogo banche/giroconti fusi da banca, conservando motore e test per `S-83-post`. Su Android il listener accetta solo il pacchetto Google Wallet (`com.google.android.apps.walletnfcrel`).
- **Conti e «Pagamenti con il telefono» (Wallet):** nuovo toggle per conto «Pagamenti con il telefono (Wallet)» con «Gestisci associazioni» (lista delle ultime 4 cifre modificabili ed eliminabili + «Aggiungi cifre», validazione 4 cifre, risoluzione conflitti duplicati tra conti, regole accensione/associazione da bozza/spegnimento/azzeramento alla riaccensione, migrazione sicura delle associazioni 4 cifre esistenti). Stesso componente riusato in Impostazioni → Automazioni → «Pagamenti con il telefono» → «Conti collegati». Guida passo passo riscritta solo per Apple Wallet (iOS) e Google Wallet (Android) nelle 7 lingue.
- **Memoria interna e rimozione pannello UI:** rimossa la voce e la schermata «Cosa ha imparato Bucktrail» da Impostazioni → Automazioni su iOS e Android. Audit completo della memoria in `.cantiere/tmp/audit-memoria.md`; colmate le lacune sicure (aggiornamento immediato `recordManualMovement` al salvataggio manuale, auto-applicazione categoria, suggerimento conto «Ultimo usato», chip facoltativo importo ricorrente «Solitamente …»).
- **Verifiche:** iOS 719/719 unitari + 10/10 UI (`WalletAssociationsUITests`, `SiriAccountNotifR13UITests`, `AutomationSettingsUITests`, `NewFlowsR15UITests`) + 3 classi UI archiviate disattivate con `XCTSkip` motivato + 12 screenshot chiaro/scuro verificati; Android `assembleDebug`, `lintDebug` (0 errori), 710/710 unitari (3 saltati) + Compose UI (`WalletAssociationsUiTest` 3/3, `ShortcutSetupUiTest` 1/1, `BankNotificationConnectionUiTest` con `@Ignore` motivato).

### v3.37 (7 dicembre 2026) — S-83 ondata 2: associazioni, classificazione, trasferimenti, «Cosa ha imparato», riuso memoria (iOS e Android)

- **S-93:** un solo promemoria del 1° del mese, alle 09:00, con il numero delle spese in programma di quel mese e nome e data della prima; si ricalcola quando cambiano movimenti o serie, si annulla in Demo e con le notifiche spente. Sostituisce «Hai N spese fisse da segnare come pagate».
- **S-91u:** lo swipe dei Conti è uguale a quello dei Movimenti (a sinistra «Elimina» con conferma, senza azione a destra); regole in un solo posto (`SwipeRules`) su iOS e Android.
- **S-83w:** associazione fonte → conto → identificativo con stati verificata / probabile / da scegliere / in conflitto; nessuna preselezione del conto fuori dalle regole §27.2; Wallet con scheda unica «Wallet + banca» (Tieni uno solo / Sono due pagamenti); domande in linea nella bozza; vettori condivisi A01–A15, W01–W11.
- **S-83f1:** classificazione estesa con lessico condiviso `bank-lexicon-v1.json`, formati appresi per fonte (provvisori fuori da «Conferma tutti»), «Ignora» per singola fonte; baseline bozze complete da 4/19 a 5/19, campi corretti 53/59; vettori C01–C26 ed E01–E16.
- **S-83g:** abbinamento dei trasferimenti dalle notifiche (T01–T25): coppia fusa o suggerita, scelta «Quale di questi?» che resta alla riconciliazione, commissione come spesa separata idempotente, conversione di un movimento in trasferimento con «Annulla» idempotente, collegamento a un trasferimento esistente.
- **S-83u1:** Impostazioni → Automazioni → «Cosa ha imparato Bucktrail»: conti e carte, nomi e categorie, formati, scarti; elimina e ripristina ogni voce, dimensione del file, «Dimentica tutto» con conferma.
- **S-83n3:** la memoria, in sola lettura, propone la categoria in inserimento manuale, nelle azioni guidate Siri (ora con domanda quando c'è una proposta), nelle bozze, riconosce un addebito ricorrente (M19) e propone il credito da rimborsare (M20).
- **Commissione Suprema:** approvata senza difetti bloccanti. Corretti: codice morto, indice dei crediti ricalcolato a ogni render, `!!` in produzione Android, lessico più veloce al primo avvio. Aperti (task futuri): file molto grandi (`BankInboxViews`, `BankNotifUi`, `BankInboxStore`, `MemoryService`) da spezzare; transazione Android sul pannello memoria; formato `learnedCategoryID` diverso ma compatibile tra iOS e Android; blocchi T11 su allegati e modifiche remote non ancora alimentati dalla UI.
- **Verifiche:** iOS 701/702 unitari seriali (il rosso è il test esistente `BankNotificationEngineTests` «run < 50ms», che oscilla sul primo vettore a freddo su un Mac da 8 GB); Android `assembleDebug`, `lintDebug`, 700 unitari (3 saltati).

### v3.36 (7 dicembre 2026) — Memoria bancaria di sistema S-83n (iOS e Android)

- **S-83 ondata 1:** S-83c1 rifiniture delle associazioni, S-83f0 corpus e baseline del filtro (4/19 bozze complete, 21%), S-83n1/n2 memoria bancaria iOS e Android (SQLite per account, importazione legacy, «Dimentica tutto»).
- **S-83n3:** collegamenti aggiornati per differenza, quarantena numerata solo per vera corruzione (cancellata da «Dimentica tutto»), indice S12 in background con impronta su tutti i campi, timbro di apprendimento solo dopo scritture riuscite, stesso archivio per id maiuscolo/minuscolo, conti archiviati uguali su iOS e Android.
- **S-83n4:** stessa rappresentazione interna su iOS e Android (compattazione nel payload, migrazione delle righe `meta` Android, stato `void` anche su iOS, potatura `observed`+`void`, categoria duplicata mai associata); vettori condivisi `memory-vectors-v1-parita.json` identici sulle due piattaforme.
- **S-83n5:** tetto di 200 ID evento compattati per collegamento.
- **Commissione Suprema (6×10/10):** lettura del payload Android tollerante a dati malformati (mai un’eccezione fuori dal grafo), migrazione Android che scarta le righe legacy malformate, normalizzazione iOS all’apertura non bloccante; test nuovi. Verifiche: iOS 669 unitari (escluso `storeKitSessionEndToEnd`), Android `assembleDebug`, `lintDebug`, 665 unitari (3 saltati).

### v3.35 (5 dicembre 2026) — Notifiche banca, Conti collegati e rifiniture COCI

- **S-83:** filtro e revisione delle bozze su iOS e Android, associazioni verificate, gestione di conferme ripetute e giroconti propri a riga unica. Corretta l’altezza della riga del conto verificato in «Modifica bozza» su iOS.
- **Siri e Tocco posteriore:** spesa, entrata e comando al tocco confermati su iPhone. «Bilancio Sentiero» mostra i conti a righe.
- **S-80hero:** «Da recuperare» apre i crediti in corso e resta visibile con previsione disattivata finché ci sono crediti aperti. Il saldo atteso continua a rispettare l’impostazione.
- **S-80lock:** copertura privacy immediata all’uscita dal primo piano, anche sopra le finestre modali e legata alla singola scena UIKit (multi-scena iPad inclusa), fino allo sblocco.
- **Commissione Suprema (6×10/10):** causali escluse da riferimenti e identificativi conto su entrambe le piattaforme; conflitti tra collegamenti verificati bloccati prima del salvataggio dei giroconti (conti sconosciuti restano selezionabili); «Collega avviso» preserva importo e data registrati chiedendo conferma esplicita in caso di scostamento o valuta estera; verifica atomica della coppia contabile su presentazione, modifica, completamento ed eliminazione dei giroconti; `LazyVStack`/`LazyColumn`, `ReferenceIndex`, invalidazione cache saldi su giroconto bancario e 7 lingue complete.
- **Verifica su iPhone:** 2.0 COCI, build 3, da `5508d01` installata sopra Bucktrail. Matteo ha confermato il funzionamento del fix visivo. La memoria di sistema S-83n e le rettifiche del filtro restano in piano.

### v3.34 (3 dicembre 2026) — Automazioni iOS e build personale 2.0 COCI (S-83)

- **Automazioni:** una sezione con Siri, Notifiche banca e Comando rapido. La schermata «Automazioni Siri» mostra le frasi vocali. I passaggi della guida Tocco posteriore usano schermate iPhone intere con anteprima ingrandibile.
- **Comandi:** «Aggiungi movimento» conserva le richieste «Quanto hai speso?» e «Per cosa hai speso?». Il modello «Notifiche Banca» su iOS 27 contiene l’evento e le variabili Corpo, Titolo e Data. In Comandi si scelgono l’app della banca e il nome della sorgente.
- **Verifica:** build 2.0 COCI firmata e installata sopra Bucktrail. Passati i test mirati iOS sul simulatore. Restano le prove di gesto e notifica sul telefono.

### v3.33 (3 dicembre 2026) — Bucktrail 2.0 (3): rifiniture R-00…R-28 e collaudo Android ST-01…ST-07

- **Versione app 2.0 (build 3)** su iOS e Android, fissa fino al lancio. Identificativo `com.bucktrail.app`, gruppo `group.com.bucktrail.app`.
- **Home · Ultimi movimenti:** niente ordinamento, ordine per data decrescente, solo movimenti normali (escluse spese fisse, ricorrenze e trasferimenti), spese divise compatte. Un movimento con data futura compare **dalla mezzanotte del suo giorno**.
- **Home · conti:** tre pulsanti di ordinamento (Personalizzato, Saldo, Nome); ritoccando Saldo o Nome si inverte la direzione.
- **Movimenti:** ordinamento per Data, Importo, Nome (tolta Categoria). **Da rimborsare:** swipe con Modifica ed Elimina anche per le spese non fisse.
- **Budget e Obiettivi:** pulsanti in alto come nella tab Conti (Budget: ordinamento · storico · impostazioni). L'elenco sotto la card Budget segue il lato visibile (categorie o conti).
- **Ricorrenze:** alert di conferma per ogni ambito di eliminazione o termine (solo questa, da qui in poi, dalla prossima, tutte) da ogni punto dell'app.
- **Impostazioni:** «Movimenti dalla banca (beta)» subito sopra Siri & Comandi rapidi; opzione «A fine mese» per «Da confermare»; guida ai Comandi rapidi iOS 27 e riquadro rapido Android.
- **Android (collaudo):** conferma con swipe e riprogrammazione aggiornano solo il campo toccato (niente movimenti ricreati o note perse), Movimenti fluido con 2.000 righe, percentuali Budget allineate a iOS, sola lettura bloccata già all'apertura degli editor, migrazione Room di test corretta, percentuali localizzate anche nel PDF.
- **Sviluppo:** in Debug l'app si firma senza «Accedi con Apple» (`MoneyTrackerDebug.entitlements`) così il team personale può installarla con Run; la Release mantiene tutte le capacità.

### v3.32 (30 novembre 2026) — Import dei dati, spese divise su ramo in collaudo, spese automatiche dalle notifiche della banca (S-71, S-80, S-83)

> Stato: nessuna di queste funzioni è ancora su `main`. Import sul ramo `feature-import`, in attesa della prova reale di Matteo. Spese divise sul ramo `feature-split`, in attesa dello stress test e della prova reale.

- **S-71 import (iOS e Android, ramo `feature-import`):** importazione del file esportato, con limite di 50.000 righe. Dopo import e Annulla, il sync Android si aggiorna subito (flush). Correzioni della Commissione Suprema giro 2 (6×10/10). iOS 359/359 test, Android 449.
- **S-80 spese divise (ramo `feature-split`):** Android UI completa (S-80n), traduzioni nelle 7 lingue con plurali veri (S-80p), pulizia delle stringhe Android (S-80n1), rifiniture del tedesco a dimensione XL (S-80p1, S-80t). Collaudate e unite su `feature-split` (`de5f5ca`, pushato). Restano lo stress test (S-80s) e la prova reale.
- **S-83 spese automatiche dalle notifiche della banca (in progetto):** collegamento bancario PSD2 abbandonato per i costi (Enable Banking 900–1500 €/mese; Salt Edge solo per aziende). Nuova strada: su iPhone l'automazione Comandi di iOS 27 passa la notifica a Bucktrail; su Android un lettore delle notifiche. Prova reale su iPhone riuscita. In attesa dei testi veri delle notifiche prima del progetto completo.
- **Decisioni:** valute (S-81) e archivio (S-82) dopo il lancio.

### v3.31 (28 novembre 2026) — Conti allineati alla Home, data futura = pianificato, «Da confermare» (S-73a…i, S-70h)

- **S-73a/b (iOS e Android):** in Conti la «→» sotto ogni conto e «A conti fatti» usano la stessa regola della Home. Nessun conto o movimento cambia posizione; cambia solo il numero.
- **S-73c/d (iOS e Android):** data futura ⇒ movimento pianificato in automatico (scelta B di Matteo). Su Android lo swipe per confermare copre anche i futuri già fatti.
- **S-73e (iOS):** modificare una fissa «già effettuata» non la riporta più a pianificata.
- **S-73f/g (iOS e Android):** nuova sezione ambra «Da confermare» in Home e Movimenti per i pianificati con data passata e non confermati. Conferma con ✓ (44pt/48dp) o swipe; esclusi i conti archiviati; testi in 7 lingue. Approvata da Matteo sugli screenshot.
- **S-73i (iOS e Android):** in modifica, un movimento pianificato con data passata mostra «Già effettuato», così si può confermare dal form.
- **Cache (iOS):** previsioni per conto e lista «Da confermare» memorizzate per impronta; logica della previsione spostata in `ProjectionRules.swift` (fuori dalle View).
- **S-70h (iOS e Android):** segnaposto «0» nella simulazione «E se…?»; il conteggio dei movimenti per conto nel form è più leggero.
- **S-52a:** movimenti senza conto sul server: 13 su 209 dopo la riparazione, come da criterio.
- **Collaudi:** Commissione Suprema giro 2 con 6×10/10. iOS 265/265 test unitari + 5/5 UI; Android 370/370.
- **Da fare:** S-73h (icona coerente, bassa priorità) e S-73j (due test di cache, bassa priorità).

### v3.30 (27 novembre 2026) — Sync più robusta, Protezione avanzata sul telefono vero, campi segreti e ordine dei movimenti (S-51…S-56, S-50z, S-50g2)

- **S-51 (iOS):** niente più perdita di movimenti quando l'app si apre a telefono bloccato (archivio con protezione `completeUntilFirstUserAuthentication`, nessuna sync su archivio volatile); corretti un crash all'avvio su iOS 27.2 e un'intermittenza di test. Prova automatica a due dispositivi sul server vero 12/12.
- **S-52 (iOS, Android, server):** movimenti scollegati dal conto sull'account vero riparati (113 ricollegati); guardie sui conti, pull senza eco e ricollegamento automatico; sul server FK `NO ACTION DEFERRABLE` e colonna `account_link_cleared`.
- **S-53 (iOS):** l'attivazione della Protezione avanzata falliva sul telefono vero perché la copia di sicurezza appena scritta veniva cancellata (percorsi `/var` e `/private/var`): ora le copie si riconoscono dal nome del file. Prova reale di Matteo su iPhone e Android ok; **S-50 chiuso**.
- **S-54 (iOS e Android):** stesso ordine dei movimenti ovunque: giorno più recente prima e, nello stesso giorno, l'ultimo aggiunto in cima.
- **S-55 (iOS e Android):** occhio mostra/nascondi su password, frase di sicurezza e chiave di recupero; il campo torna nascosto in background; etichette in 7 lingue.
- **S-56 (iOS e Android):** trattini automatici ogni 4 caratteri e maiuscole solo nei campi della chiave di recupero.
- **S-50z / S-50g2:** script ripetibile per la prova della release Android minificata (solo server finto); il guardiano ignora in locale il solo beacon Cloudflare Insights.
- **Collaudi:** iOS 211 unitari, Android 343 JVM + lint; Commissione Suprema 6×10/10.

### v3.29 (26 novembre 2026) — Protezione avanzata: pulizia, release verificata, email, privacy e sito (S-50u…y)

- **S-50u (iOS e Android):** la pulizia delle chiavi morte legge solo le righe obsolete (`key_id` diverso dalla chiave viva). Le cancellazioni restano solo sulla chiave morta.
- **S-50w:** prova sull'APK release minificata (R8): attivazione, sync, sblocco dopo pulizia dei dati e disattivazione verificati. Nessun traffico in chiaro nel manifest di release.
- **S-50x (email dell'account):** conferma e recupero password inviati da Supabase tramite Brevo. Il blocco per IP sconosciuti è disattivato solo per le chiavi SMTP; l'API resta protetta.
- **S-50v (privacy dell'app, it/en):** informativa completa in `SOCIAL/landing/privacy.html` e `privacy-en.html`: app senza account, account e sincronizzazione, Protezione avanzata, destinatari e trasferimenti, email dell'account tramite Brevo.
- **S-50y (sito):** meta description e hreflang sulle pagine secondarie (chi-siamo/about, confermato/confirmed, privacy it/en).
- **Sito:** testi approvati da Matteo e pubblicati su Cloudflare Pages (2026-11-26, 18:23 e 18:54).
- **Collaudi:** iOS 187/187 unitari (2 UI instabili come in S-50r), Android 324/324 JVM + lint, server finto 19/19, bilingue 100/100.
- **Aperti (non bloccanti):** S-50z (script per ripetere la prova R8), S-50g2 (guardiano: errore CORS del beacon Cloudflare in locale). Prova reale con account di prova: a Matteo.

### v3.28 (26 novembre 2026) — Protezione avanzata accesa (S-50p)

- **Interruttore acceso in release** su iOS e Android: la riga «Protezione avanzata» compare in Impostazioni → Sicurezza per chi ha l'account. Debug invariato (spento salvo argomento di avvio).
- **Sito (`SOCIAL/landing`):** FAQ «Come so che i miei dati sono al sicuro?» aggiornata in italiano e inglese con la Protezione avanzata; nuova sezione nell'informativa privacy su cosa conserva il server con la protezione attiva. Testi in attesa di approvazione in `.cantiere/APPROVAZIONI.md`, pubblicazione a cura di Matteo.

### v3.27 (25–26 novembre 2026) — Protezione avanzata (cifratura end-to-end), interruttore spento

- **S-50 (Protezione avanzata, 2026-11-25/26):** cifratura end-to-end facoltativa della sync su iOS e Android (vedi §6, «Protezione avanzata»). Lavoro in S-50a…S-50l: crittografia e vettori di test condivisi, vault, migratore con verifica e rollback, interfaccia e testi nelle 7 lingue, logout, eliminazione account, cambio utente e stress test. Correzioni dei collaudi in S-50h2, S-50l.1, S-50l.2, S-50q, S-50q.1, S-50q.2 e S-50q.3: `key_id` su ogni riga del vault, A6 e rollback atomici via RPC, pull limitata alla chiave viva, eliminazione account garantita dalla cascata del server.
- **Server Supabase:** 3 script SQL additivi applicati da Matteo: schema e trigger (S-50n, 24/11), `key_id` e RPC di A6 (S-50q, §6.7, 26/11), rollback atomico (S-50q.1, §6.9, 26/11).
- **Commissione Suprema S-50m:** primo giro con voti da 6 a 9. Correzioni: nuovo blocco «Protezione avanzata disattivata» quando la protezione sparisce dal server, blocco `unsupported` se `mt_e2e` è irraggiungibile e c'è una chiave locale, ricevute di verifica nei log solo in debug, `FLAG_SECURE` e pulizia degli appunti dopo 120 s su Android, chiavi azzerate in memoria, accessibilità della chiave di recupero e nuove stringhe (`e2e_usa_frase`, `e2e_nuova_chiave_titolo`, `e2e_copiata`, `e2e_rimossa_*`). Rimandati S-50r e S-50s. Secondo giro (voti 8–9): primo accesso con pull prima del push allineato tra iOS e Android in ogni ritorno in chiaro, conferma prima di «Esci dall'account» nel blocco, cancellazione locale in blocco corretta (Account per primo) e provata da test, chiave `e2e_rimossa_esci`. Esito finale (terzo giro, 2026-11-26): **10/10 per tutti e 6 i giudici**. Test: iOS 184 unitari + 7 UI E2E, Android 321 JVM + lint.
- **Interruttore spento in release** su entrambe le piattaforme: per chi usa l'app non cambia nulla.
- Prossimi: S-50o (Matteo approva le schermate) e S-50p (accensione, FAQ e privacy del sito).

### v3.26 (24 novembre 2026) — Sicurezza dei dati, analytics della landing e rifiniture Android

- **S-44 (verifica sicurezza):** relazione sul codice in `.cantiere/sicurezza-dati-2026-11-24.md`. iOS: protezione file `.complete` sul database, sessione nel Keychain, blocco biometrico. Android: database nell'area privata con backup disattivato, sessione cifrata AES-GCM con chiave del Keystore, blocco biometrico. Cloud: HTTPS, cifratura a riposo di Supabase, RLS. Non è cifratura end-to-end. Nessuna falla trovata; Room non cifrato a livello app, scelta documentata di non aggiungere SQLCipher.
- **S-45:** nella FAQ della landing (it/en) la risposta «Come so che i miei dati sono al sicuro?», limitata a ciò che S-44 conferma.
- **S-46:** Cloudflare Web Analytics sulla landing (senza cookie): CSP in `_worker.js`, informativa privacy aggiornata, frammento nelle 5 pagine. Hreflang reciproci aggiunti a `index.html` e `en.html`.
- **S-47/S-48 (Android):** splash di sistema senza icona (solo fondo carta, chiaro e scuro); lucchetto e grafico a torta ridisegnati come su iPhone (disegno proprio, non i glifi Apple). Provati da Matteo su telefono vero.
- **S-49:** login e sincronizzazione Supabase su Android provati da Matteo con il cloud reale: funzionano.
- `main` portato al ramo `redesign-sentiero` (push `6d574da..2364d6e`).
- Strumento `bilingue.py`: abbinamento esplicito `en.html`↔`index.html` e `confirmed.html`↔`confermato.html` (voto Lingue 64 → 87; resta la privacy solo in italiano).

### v3.25 (24 novembre 2026) — Pacchetto A della Commissione, font scalabili, traduzioni e test

- **S-38:** i filtri avanzati (importo e periodo) valgono anche per le occorrenze virtuali dei mesi futuri; le date del periodo personalizzato restano salvate; «Salta mese», «Termina da qui» e «Termina dopo questa» chiedono conferma (dialogo ancorato: si annulla toccando fuori); il rilevamento delle serie ricorrenti è in cache e si rifà solo se cambiano i dati; tolti i force-unwrap di `RecurrenceControls` e `RecurringSeriesDetector`; `RecurringMaterializer` usa lo `snapshot` unico del editor; «•••• €» usa il simbolo della valuta.
- **S-40:** 239 `.font(.system(size:))` sostituiti da `.scaledFont(size:weight:)` (`@ScaledMetric`): stesso aspetto a dimensione standard, ora seguono Dynamic Type. Scelta: non mappati su `DS.Typo.*` per non cambiare l'aspetto di icone e numeri decorativi.
- **S-39:** 46 stringhe che comparivano in italiano tradotte in en/de/es/fr/ja/zh-Hans (Login, Registrazione, Impostazioni, Cronologia modifiche, blocco app, «Saldo/Atteso», «Periodo»); chiavi doppie «Fine»/«Tipo» tolte. 437 chiavi allineate nelle 6 lingue.
- **S-41 (passaggio di mese):** la condizione «spesa fissa singola nel mese di competenza» è la funzione pura `DashboardView.countsInProjection`, coperta da 3 test; la data di riferimento della Home si aggiorna anche allo scoccare della mezzanotte (`NSCalendarDayChanged`).
- **S-43:** il test UI `SentieroReviewFixUITests` verificava che la lista finisse sopra il pulsante +, ma la scheda Pianifica la fa scorrere sotto la barra per scelta: ora controlla che, a fine scorrimento, l'ultimo testo resti sopra il pulsante.
- **S-16:** SwiftData conserva circa 15 cifre significative di un `Decimal`: gli importi reali (tetto 1 miliardo, 2 decimali) tornano esatti, il caso estremo a 19 cifre perde ~3·10⁻¹³ e l'interfaccia non può produrlo. Documentato da `DecimalPersistenceTests`.
- Test: 99 unitari iOS, 49 UI (nuovo test su conferma «Salta mese»), tutti verdi; Android 247 JVM e 2 strumentati su emulatore. Guardiano notturno riconfigurato sulla landing (`SOCIAL/landing`): prima puntava a una cartella senza sito.

### v3.24 (24 novembre 2026) — Android a parità con iOS, Commissione Suprema e pulizia dei rami

- Android: parità con iOS sulle schermate B0–B11 (Room v3, export PDF/CSV/JSON, notifiche, blocco app, modalità demo, widget e scorciatoie). 247 test JVM verdi; collaudo del 2026-11-23 superato.
- Sync Android: guardia anti-cancellazione del cloud (database vuoto o calo anomalo: serve conferma esplicita). Login e sync provati solo con server finto; la prova con il Supabase reale è ancora da fare.
- Commissione Suprema, giro 2: 10/10 su tutti i giudici dopo 4 correzioni. La build debug Android usa un URL finto. Cache della proiezione Home: la curva si ricalcola solo quando cambiano i dati.
- iOS: S-41 (spesa fissa singola nel mese di competenza) e S-42 (annullamento eliminazione serie, sezione Ultimi movimenti) chiusi. Rami git vecchi cancellati; resta `fix/nightly-20260727-0411`.

### v3.23 (21 novembre 2026) — Prima build Android e pianificazione locale

- Android usa Kotlin, Jetpack Compose e Room. Le prime schermate sono Home, Conti e Movimenti. La build debug si esegue con Gradle da VS Code e si collauda sull’emulatore `Bucktrail_API_36`.
- I movimenti Android supportano data, pianificazione, modifica e registrazione come effettuati. Il saldo attuale include gli effettuati. La previsione di fine mese include i pianificati del solo mese corrente. La migrazione Room conserva conti e movimenti della prima build.
- Android lavora sui dati locali. Il login e la sincronizzazione Supabase sono rinviati su indicazione di Matteo. Il calendario e la pubblicazione social li gestisce Matteo.

### v3.22 (21 novembre 2026) — Competenza mensile, stabilità iOS e piano multipiattaforma

- **S-41.** Una spesa fissa singola con data futura entra nel mese di competenza. Il saldo attuale e le previsioni dei mesi precedenti tengono conto delle rispettive date.
- **S-42.** Verificati sul simulatore l’annullamento dell’eliminazione di una serie programmata e la visualizzazione di «Ultimi movimenti» in Home.
- **Lancio e social.** La landing italiana e inglese annuncia iPhone e Android e presenta il collegamento bancario facoltativo come funzione successiva al lancio. Il calendario e i pacchetti dei Post-3–42 sono pronti per la revisione e la programmazione.
- **Android e banca.** Il primo traguardo Android è una build Kotlin/Compose con la stessa esperienza iOS e una prova di sincronizzazione offline su Supabase di test. Per il collegamento bancario si valuteranno copertura, ritardo e costi del fornitore prima della prova pilota. Lo stato e le verifiche aperte sono in `.cantiere/CHECKPOINT.md`.

### v3.21 (novembre 2026) — Home: curva del saldo allineata (S-36) e progetto SOCIAL in formato «faceless»

- `TrailView`: il tratteggio ambra parte ora dal punto reale di oggi (il pallino verde) e usa solo i punti proiettati dei giorni successivi; con movimenti pianificati per oggi prima partiva più in basso e il cerchio vuoto si sovrapponeva al pallino. Il cerchio dei pianificati di oggi non è più disegnato. Se oggi è l'ultimo giorno del mese il tratteggio unisce al «Saldo atteso». Nessun calcolo, modello o test modificato; collaudo 10/10 (6 giudici), build e test verdi.
- Progetto SOCIAL (nessun codice dell'app): formato dei contenuti «faceless» (mani + telefono, caroselli puliti, musica TikTok, mai voce o volto), messaggio di brand in 5 temi (regole di progetto), primo post pronto (carosello «Ogni conto al suo posto. Ogni euro in chiaro.», 9 slide + copertina, generato da `SOCIAL/caroselli/presentazione-v1/build.py`), consegna dei post su Drive in «Da postare» con file di istruzioni `.txt` (`SOCIAL/esporta-post.py`). Dettagli in `.cantiere/DECISIONI.md`.

### v3.20 (novembre 2026) — Pianifica: lista non più tagliata (fix) e nuova landing

- `PianificaView`: il margine in basso per la fascia del pulsante + era un `.padding` sullo `ScrollView`, che accorciava la lista e la tagliava di netto sopra la barra (Budget e Obiettivi). Ora è `.contentMargins(.bottom, …, for: .scrollContent)`: la lista scorre fino alla barra. Solo layout, nessun calcolo toccato; build verde. Collaudo visivo a cura di Matteo.
- Progetto SOCIAL: nuova landing statica IT/EN (`SOCIAL/landing/`, struttura del mockup v1, screenshot reali dell'app in demo, nessuna dipendenza esterna, ~720 KB). Funzioni descritte dalla sezione 6; claim secondo manuale 1.3 e 12.

### v3.19 (novembre 2026) — Manutenzione test UI (S-32, S-33)

- S-32: `DemoShowcaseUITests.testShowcaseScreens` era rosso anche senza S-30 perché gli swipe saltavano la bolletta; ora apre la voce con la ricerca esistente e attende che sia tappabile (5 s). Asserzioni e catture invariate; nessun codice di produzione toccato.
- S-33: `RecurrenceFlowUITests.testCreateEditAndDeleteScheduledSeries` era rosso una volta alla riga 100 (voce «Ricorrenza» non trovata) ma non si riproduce: 4 run verdi, suite UI 45/45, 90 unit. Causa non accertata, nessuna modifica; resta in osservazione (se ricompare si salva l'`.xcresult` e si riapre il task).

### v3.18 (novembre 2026) — Categoria dall’ultima volta (S-30, D-011)

- In inserimento la cronologia ha priorità sulle parole chiave: nome esatto normalizzato, ultimo movimento per inserimento, solo effettuati e non trasferimenti. Categoria eliminata: ripiego sulle parole chiave.
- Etichetta «Ultima usata» in sette lingue (traduzioni approvate da Matteo il 2026-11-16). Nessun modello, tabella, sync o classifier modificato. Funzione pura `LastUsedCategory` e test dedicati.

### v3.17 (novembre 2026) — Rimozione del confronto mese su mese (S-31, D-012)

- Su richiesta di Matteo (2026-11-16) la card «Confronto mese su mese» (S-14) è rimossa: eliminati `SpendingComparisonCard`, `Domain/MonthlySpendingComparison` e i relativi test (unit e UI); da `StatisticsView` tolti card, cache, osservatori e notifica del cambio giorno dedicati.
- Rimosse le 12 chiavi esclusive della card in tutte e 7 le lingue; «Dati insufficienti.» e i `.stringsdict` (S-7p) restano. Grafici, 6M/12M, medie, confronto annuale e PDF invariati.
- Collaudo ok: build riuscita, 83 unit test e 4 UI test Statistiche verdi, screenshot light/dark/XL/tedesco senza vuoti. Il capitolo S-14 qui sotto resta come storico.

### v3.16 (novembre 2026) — Redesign «Sentiero» completo: Statistiche, Pianifica, Conti, confronto mese su mese (S-6…S-10, S-14)

- S-6 Statistiche, S-7 Pianifica, S-8 Conti ridisegnate dai mockup (stili letti dal sorgente HTML): grafico `BarMark` con `position(by:)`, hero con anello e badge di stato testuali, raggruppamento per tipo solo visivo. Soglie, progresso ponderato, PDF e archiviazione invariati. Righe archiviate leggibili (contrasto 5,60:1 light, 7,28:1 dark); spazio in fondo a Pianifica per il pulsante flottante.
- S-14: card «Confronto mese su mese» in Statistiche (`Domain/MonthlySpendingComparison`, puro, `Decimal`): stesso periodo di giorni, per categoria e totale, freccia + testo, percentuali ≥100 senza decimali, righe per variazione assoluta decrescente, snapshot calcolato fuori dal `body`.
- Plurale di «Mancano %lld giorni» (`Localizable.stringsdict` it/en/de/es/fr; ja/zh forma unica). Nuove traduzioni S-6/S-7/S-8/S-14 in 7 lingue, approvate da Matteo.
- S-28: tab bar leggibile con Dynamic Type XL. S-29: helper calendario senza `!`, un fetch per regola nel materializer, errori localizzati, test round-trip `Decimal`.
- Qualità: Commissione S-13h e S-10 senza difetti bloccanti. 92 unit test; UI 45 test (42 verdi nel run completo, i 3 falliti rilanciati singolarmente verdi: un test sbagliato corretto e due instabilità del simulatore).
- Aperti: controlli manuali S-24 e S-21, prova Supabase reale (S-13f), precisione Decimal elevata (S-16), `TransactionsView` ancora 864 righe. Prossima funzione: S-30 «categoria dall'ultima volta» (D-011).

### v3.15 (novembre 2026) — Ricorrenze: rifinitura, demo vetrina e chiusura Commissione S-13h (S-17…S-29)

- S-17: il pull non cancella più regole locali non ancora spedite. S-18/S-19: rifinitura grafica di virtuali e serie programmate, revisione di testi e traduzioni (de/es/zh).
- S-21/S-22: meno ricalcoli per riga in `TransactionsView`, che viene spezzata in componenti. S-23/S-25: editor di singola occorrenza e uniformità dei campi per ambito (il tap normale applica «Tutte» alla serie). S-24: eliminazione delle serie con confronto per giorno originale; «già effettuato» resta della singola copia.
- S-26: demo vetrina completa (`DemoDataSeeder`, `seedVersion` 6) con vere regole, override e occorrenza effettuata, 32 chiavi `demo.*` in 7 lingue. S-27: full run UI 16/16.
- S-28: tab bar leggibile con Dynamic Type XL (`lineLimit(1)` + `minimumScaleFactor(0.6)`; «Bewegungen» completo su una riga).
- S-29 (Commissione S-13h, ora 10/10): helper di calendario con fallback al posto dei `!`, `lastMonth` calcolato su `interval.end - 1`, un solo fetch per regola nel materializer, `errorDescription` localizzati, test round-trip `Decimal` SwiftData/DTO; test sull'estremo dell'intervallo e commento sul guard. 82 unit test verdi.
- Aperti: approvazione traduzioni (Matteo), prova manuale S-24 sul caso reale, prova reale Supabase (S-13f).

### v3.14 (novembre 2026) — Ricorrenze a serie virtuali (S-13) — cambio di schema, sync e modello dati

- Nuovo motore: `RecurrenceCalculator`, `RecurringMaterializer`, `RecurringSeriesEditor`, `RecurringRule` sincronizzata; sostituisce `RecurringTransactionActor` (rimosso, commenti obsoleti aggiornati).
- UI: creazione, editor a tre ambiti, salta/termina/elimina, serie programmate e virtuali esclusi dai totali, alert errori, avvii lifecycle. Rimosso «Interrompi ricorrenza» legacy.
- S-20: `RecurringSeriesEditor` permette di eliminare/modificare una serie terminata prima della prima occorrenza (test di regressione). 68 unit test + `RecurrenceFlowUITests`.
- Aperti: prova reale Supabase (S-13f), rifinitura grafica (S-18), revisione traduzioni (S-19).

### v3.13 (novembre 2026) — Redesign «Sentiero», step 2–12: componenti, tab bar, Home, Movimenti, Impostazioni (S-2…S-5, S-9, S-12)

- S-2 (2026-11-13): componenti base in `Views/Components/` — `Card`, `HeroCard`, `MovementRow`, `ProgressBar`, `BudgetStatus`, `SegmentedPill`, `FilterChip`, ciascuno con `#Preview` light/dark. Il collaudo ha chiesto S-2b: chiavi «Sforato» e «Soglia 80%» nelle 7 lingue, raggio hero 24 (senza toccare `cardRadius`), nome della riga su una riga e importo mai troncato, `ProgressBar` che annuncia il valore reale anche oltre il 100%. Ricollaudo ok alle 20:40; nessuna vista esistente modificata.
- S-3 (2026-11-13): `FloatingTabBar` e FAB 58×58 con la grafica Sentiero. La `TabView` resta con la barra nativa nascosta: stessi indici di tab, stesse azioni del FAB, stessi identificatori `fabButton`/`fabMenu_*`; gli UI test passano agli id `tab_*`. Etichetta accessibile del FAB per tab («Nuovo movimento/budget/obiettivo/conto»). Collaudo ok alle 22:08; da riguardare le taglie di accessibilità oltre XL (altezza riservata fissa).
- S-4 (2026-11-13): Home ridisegnata. Nuova funzione pura `Domain/BalanceTrail` (serie giornaliera cumulata + proiezione, `Decimal`, 6 test) calcolata fuori dal `body`; `TrailView` e `HomeHeroCard` (ultimo punto reale = «Saldo attuale», ultimo proiettato = «Saldo atteso», tratto ambra solo se ci sono pianificati); conti in scroll orizzontale, fissi del mese, ultimi movimenti con `MovementRow`. Collaudo ok alle 22:40.
- S-5 (2026-11-13): Movimenti dal mockup: header, ricerca, chip tipo, selettore categorie con `SegmentedPill`, `MovementRow`, sezione «In arrivo · pianificati» in cima e card giornaliere con subtotali solo visivi (trasferimenti esclusi). `@Query`, filtri, swipe e mutazioni invariati. Collaudo ok alle 23:16 (27 unit + 12 UI verdi); le riserve cosmetiche sono confluite in S-12.
- S-9 (2026-11-13): stessi token applicati a Impostazioni, sheet di inserimento (`AddTransactionView` e affini), gestione categorie e viste di login/registrazione; solo aspetto, nessuna logica di `Auth/`, sync o Face ID toccata. Collaudo ok alle 23:16, 7 lingue senza testi tagliati (tedesco incluso), light/dark.
- S-12 (2026-11-14): Movimenti a pagina unica — titolo, impostazioni, ricerca e chip fermi, cambia solo la lista (Tutti/Fisse/Trasf./Uscite/Entrate); sotto i chip la zona mese · categoria · filtri avanzati come nel mockup; solo «Ricorrenti» resta pagina a sé. Assorbe le riserve di S-11 (importo a XL, badge demo). Collaudo ok alle 01:30 con confronto a vista (light, dark, XL, tedesco, filtri, swipe, Ricorrenti); 27 unit + 12 UI verdi. La tab bar a XL passa a S-10/S-28.

### v3.12 (novembre 2026) — Redesign «Sentiero», step 1: token, font, dark mode

- Palette «Sentiero» integrata in `DS` (adattiva light/dark, contrasto AA verificato); `ink/paper/fog/smoke` cambiano valore, `positive/negative` diventano alias di `accent/danger`; aggiunti `surface`, `divider`, `accentSoft`, `planned*`, `danger*`, `transfer`, `hero*`.
- Font Space Grotesk e Inter nel bundle (`Resources/Fonts`, `UIAppFonts`, licenze OFL) e `DS.Typo` con Dynamic Type.
- `CategoryTint`: tinta categoria deterministica (test `CategoryTintTests`); `FontRegistrationTests` verifica i font registrati.

### v3.11 (novembre 2026) — Redesign «Sentiero», step 0: rimozione del tour

- Rimossi `OnboardingTour/`, `TourFlowUITests`, `.tourAnchor(...)` in Dashboard/Transactions/Statistics/Pianifica/Accounts/ContentView, avvio automatico del tour, hook `--forceTour`, voce «Rivedi tour» e banner hint in Impostazioni, flag UserDefaults del tour nell'init `--uitesting`, stringhe `tour.*`/`hint.*`/«Rivedi tour» in tutte e 7 le lingue.
- Nessuna funzione dell'app toccata oltre al tour; modalità demo invariata.
- Tour conservato nel tag `tour-v1` (vedi «Tour archiviato»).

### v3.10 (settembre 2026) — Tre bug critici: Tocco posteriore che "sparisce", perdita dati al login, ricorrenze arretrate

Tre segnalazioni indipendenti dell'utente, tutte con causa radice nella sincronizzazione locale↔cloud e nel motore ricorrenze.

**Bug fix — la spesa aggiunta da Tocco posteriore/Siri/Shortcuts non compariva mai nell'app:**
- **Bug**: `AddExpenseIntent`/`AddIncomeIntent` (`Intents/AddExpenseIntent.swift`) girano fuori-processo rispetto all'app (`openAppWhenRun = false`, necessario perché il Tocco posteriore non deve aprire l'app). Senza un App Group configurato, quel processo separato e l'app principale aprono due `ModelConfiguration` senza `url:` esplicito, che risolvono in due container sandbox **diversi** — l'entitlements file era completamente vuoto, nessun App Group presente. Il salvataggio riusciva davvero (da qui il banner "salvato!"), ma finiva in uno store che l'app non apre mai.
- **Fix**: nuovo `Persistence/SharedStore.swift` — App Group `group.com.matteo.moneytracker.shared` aggiunto a `MoneyTracker.entitlements`; sia `MoneyTrackerApp.init()` sia `IntentContainer` in `AddExpenseIntent.swift` ora aprono lo store tramite lo stesso `url:` nel container condiviso. Migrazione automatica una tantum (`migrateLegacyStoreIfNeeded`) che copia (non sposta) lo store dalla vecchia posizione a quella condivisa al primo lancio dopo l'attivazione — altrimenti il nuovo percorso risulterebbe vuoto e l'utente perderebbe tutto. Se la capability non è (ancora) attiva in Xcode, `mainStoreURL` è `nil` e si ripiega sul comportamento precedente: nessuna regressione, ma il bug resta finché il passo manuale in Xcode (Signing & Capabilities → App Groups) non viene fatto.

**Bug fix — apertura app con tutti i dati cancellati, sostituiti da uno snapshot vecchio di mesi:**
- **Bug**: `MoneyTrackerApp.swift` chiamava `SyncService.clearLocalData()` in automatico ogni volta che `auth.isLoggedIn` diventava `false` — ma quel cambio di stato scatta anche per una sessione persa **passivamente** (token di refresh scaduto/fallito, rete instabile: il SDK Supabase emette comunque un evento "signed out"), non solo per un logout intenzionale. Il risultato: al primo hiccup di rete l'app svuotava silenziosamente tutto lo store locale, poi al login successivo lo ripopolava con l'ultimo snapshot su Supabase — spesso vecchio di settimane/mesi se il push locale era rimasto indietro (es. proprio a causa del bug precedente sul Tocco posteriore).
- **Fix**: rimosso lo svuotamento automatico reattivo. Il logout esplicito (bottone "Esci" in `SettingsView`) ora chiama `clearLocalData()` da solo, dopo aver tentato un push delle modifiche pendenti — stesso pattern già usato per l'eliminazione account. L'isolamento multi-utente resta garantito da `syncOnLogin()`, che svuota il locale solo quando rileva davvero un login con un `userId` diverso dall'ultimo salvato.
- **Indurimento aggiuntivo** in `SyncService.pull()`: le transazioni locali ancora "sporche" (create/modificate ma non ancora confermate su Supabase — es. `markTransactionDirty` chiamato dall'Intent ma il push non ancora partito) non vengono più cancellate solo perché assenti dall'ultimo pull; prima venivano trattate come "cancellate su un altro dispositivo".

**Bug fix — le transazioni ricorrenti non comparivano automaticamente all'inizio del mese:**
- **Bug**: il fix precedente (v3.8, agosto 2026, "fix trigger ricorrenze") faceva ripartire `processRecurring()` ad ogni ritorno in foreground, ma generava solo l'occorrenza del periodo **corrente** — se l'app non veniva aperta esattamente a cavallo del cambio mese/settimana/anno, quell'occorrenza restava persa per sempre, non recuperata nei lanci successivi.
- **Fix**: `RecurringTransactionActor.processRecurring()` ora recupera tutte le occorrenze mancanti dall'ultima generata fino a oggi (backfill), non solo quella corrente — fino a un tetto di sicurezza di 60 per template (5 anni per le mensili) per evitare che un template dimenticato a lungo generi migliaia di righe in un colpo solo; oltre il tetto, il recupero prosegue nei run successivi. La ricerca dell'ultima occorrenza generata usa ora un fetch mirato per `templateId` invece di una finestra fissa di 2 mesi, che perdeva di vista le ricorrenze annuali e causava un duplicato ad ogni run. Coperto da `MoneyTrackerTests/RecurringTransactionEngineTests.swift` (backfill di mesi arretrati, non-duplicazione delle annuali dopo 2+ mesi, template appena creato).

**Correttezza — precisione degli importi migrati da Double a Decimal (`SchemaMigration.swift`):**
- **Bug**: la migrazione V1→V2 usava `Decimal(Double)`, che congela l'espansione binaria imprecisa del `Double` (es. 19.99 diventava 19.98999999999999488 per sempre).
- **Fix**: conversione tramite la rappresentazione testuale più breve del `Double` (`Decimal(string: String(value))`), che restituisce l'importo "pulito" effettivamente inserito dall'utente. Le closure di migrazione ora propagano gli errori invece di inghiottirli con `try?`, coerente con il fallback già esistente in `MoneyTrackerApp.init()` in caso di store non migrabile.

⚠️ **Passo manuale richiesto per il fix del Tocco posteriore**: in Xcode, target "MoneyTracker" → Signing & Capabilities → "+ Capability" → "App Groups" → verificare/aggiungere `group.com.matteo.moneytracker.shared`. Finché non viene fatto, il Tocco posteriore continua a comportarsi come prima (fix inattivo, nessuna regressione).

### v3.9 (agosto 2026) — Nuova icona, nuovo nome "Bucktrail", grafico trend a barre affiancate

**Identità visiva — nuova App Icon:**
- Sostituito il vecchio grafico bianco/nero (barre + linea spezzata con pallini) con un design più pulito: barre crescenti minimali con l'ultima colorata in oro/ambra come unico accento cromatico.
- Aggiunte le varianti `AppIcon_dark_1024.png` e `AppIcon_tinted_1024.png` (prima dichiarate in `Contents.json` ma mai popolate — l'icona non cambiava mai in dark mode o con temi icona personalizzati iOS 18+).

**Nome visualizzato → "Bucktrail":**
- Impostato `INFOPLIST_KEY_CFBundleDisplayName = Bucktrail` su entrambe le configurazioni Debug/Release del target `MoneyTracker` in `project.pbxproj`. Il nome tecnico del progetto (cartella, target, bundle id) non cambia — vedi nota in testa a questo documento.

**Statistiche — trend mensile da barre+linea a barre affiancate:**
- `StatisticsView.swift`: il grafico "Uscite" (barre) + "Entrate" (linea con pallini) è stato sostituito con due `BarMark` affiancate per mese (`.position(by:)`), una per entrate e una per uscite — più leggibile del confronto barra/linea, specialmente quando le entrate erano ricorrenti a importo simile.
- Rimosso il parametro `isDot` di `legendItem(color:label:)`, diventato morto dato che entrambe le serie sono ora barre (nessuna legenda "a pallino" residua).

### v3.8 (agosto 2026) — Rettifica saldo conto, fix trigger ricorrenze, interrompi ricorrenza

**Bug fix — modifica del saldo di un conto con storico produceva un risultato sbagliato:**
- **Bug**: il campo "Saldo attuale" in `AddAccountView` mostrava e sovrascriveva `Account.initialBalance`, che è solo l'ancora sommata a *tutte* le transazioni storiche (`AccountBalanceCache`). Su un conto con transazioni già registrate, scrivere un nuovo valore non produceva mai quel saldo: il risultato finale restava `nuovo_valore + storico`, non il numero digitato.
- **Fix**: il campo ora precompila e accetta il saldo *reale* (`currentBalance`). In salvataggio, se il conto ha già transazioni, viene creata una transazione di rettifica ("Rettifica saldo", nuova categoria di default) per la sola differenza, datata oggi, invece di toccare `initialBalance` — lo storico resta intatto e il saldo risultante coincide esattamente col valore inserito. Su un conto senza transazioni il comportamento resta identico a prima (aggiorna direttamente `initialBalance`).
- Nuova categoria di default "Rettifica saldo" (`Category.swift`), aggiunta anche retroattivamente ai profili già esistenti tramite la migrazione già presente in `seedIfNeeded`.

**Bug fix — le transazioni ricorrenti non venivano riportate al mese nuovo:**
- **Bug**: `RecurringTransactionActor.processRecurring()` (logica di generazione corretta e già presente) veniva invocato solo dentro un `.task` legato al primo montaggio di `ContentView`, cioè solo a un lancio "da zero" dell'app. Chi teneva l'app viva in background attraverso il cambio di mese non vedeva mai generare le nuove occorrenze finché non chiudeva e riapriva il processo.
- **Fix**: `processRecurring()` viene ora invocato anche a ogni ritorno in foreground (`scenePhase == .active`, `MoneyTrackerApp.swift`). La guardia giornaliera già esistente evita elaborazioni ridondanti nello stesso giorno.

**Nuova funzionalità — "Interrompi ricorrenza":**
- Nuova voce nel context menu (long press) di `TransactionsView`, disponibile sia sulla transazione template originale sia su una qualunque copia già generata (risale al template tramite `Transaction.templateId`) — così non serve risalire a una transazione creata magari mesi o anni fa. Svuota `recurringFrequency` sul template: nessuna transazione già esistente viene toccata, semplicemente non ne verranno generate di nuove nei mesi successivi.

**i18n:** aggiunte le chiavi "Rettifica saldo" e "Interrompi ricorrenza" a tutti i 6 file di traduzione non italiani (EN/FR/ES/DE/JA/ZH-Hans).

### v3.7 (luglio 2026) — Card "Fissi del mese" in Home + tour onboarding testato end-to-end

**Nuova funzionalità — totali spese/entrate fisse del mese in Home:**
- Nuova sezione "Fissi del mese" in `DashboardView` (tra "Saldo atteso" e "Ultimi movimenti"): due mini-card affiancate (`FixedTotalTile`, nuovo componente in `Theme.swift`) con il totale di tutte le transazioni `isFixed` del mese corrente, separate per Uscita/Entrata — a prescindere da `isDone`, così l'utente vede il totale dei fissi (affitto, auto, assicurazione, ecc.) indipendentemente dal fatto che siano già stati pagati.
- Ciascuna delle due card è mostrabile/nascondibile **indipendentemente** dall'altra da Impostazioni → nuova sezione "Home" (due `Toggle` separati), persistiti via `@AppStorage("showFixedExpensesTotal")`/`("showFixedIncomeTotal")`, default entrambi attivi.
- Rispetta "Nascondi saldo" (`hideBalance`): con l'occhio disattivato mostra "• • •" come il resto della Home.
- Testi tradotti nelle 6 lingue non italiane (riuso della chiave esistente "Fissi del mese" per il titolo sezione, nuove chiavi "Spese fisse"/"Entrate fisse" per le card e "Spese fisse mensili"/"Entrate fisse mensili" per i toggle in Impostazioni).

**QA — tour di onboarding verificato end-to-end prima del checkpoint:**
- Aggiunti `accessibilityIdentifier` (`tourModalCTA`, `tourNext`, `tourBack`, `tourHintGotIt`) ai bottoni di `TourOverlayView.swift`: il solo testo "Avanti" era ambiguo negli XCUITest perché iOS assegna automaticamente la stessa etichetta di accessibilità (in italiano) alla chevron "mese successivo" di `MonthBar`, un componente estraneo al tour presente su più tab.
- Nuovo `MoneyTrackerUITests/TourFlowUITests.swift`: percorre l'intera panoramica (17 step, incluse le due card modali iniziale/finale) con screenshot ad ogni passaggio, verificando titolo e presenza del testo atteso per ciascuno step. Utile come test di regressione per future modifiche al tour.
- Verificato manualmente, screenshot per screenshot, che ogni spotlight punti all'elemento corretto e che i cambi tab/segmento (Movimenti → Statistiche → Pianifica → Conti) avvengano senza artefatti; nessun problema riscontrato.

### v3.6 (luglio 2026) — Trasferimenti: fix eliminazione e nuova modalità di modifica

**Bug fix — eliminazione trasferimento non funzionava dentro la sezione "Trasf." (`TransactionsView.swift`):**
- **Bug**: il dialog di conferma "Elimina entrambi i movimenti" era agganciato solo alla vista hub (root della `NavigationStack`), non alla vista della sezione realmente in primo piano quando si è dentro "Trasferimenti". Un `.confirmationDialog`/`.alert` attaccato a una vista non in cima allo stack di navigazione resta "in sospeso": compariva solo tornando indietro all'hub, mai subito dopo lo swipe.
- **Fix**: il modificatore (estratto in `View.transferDeleteConfirmation(pending:onConfirm:)`) è ora agganciato sia all'hub sia a `subListContent(for:)` (la vista pushata per ciascuna sezione), così l'eliminazione funziona subito indipendentemente da dove viene avviata.

**Nuova funzionalità — modifica di un trasferimento esistente:**
- Prima, toccare un trasferimento mostrava solo un alert bloccante ("elimina e ricrea"): non era possibile modificarlo.
- `AddTransferView` ora accetta un parametro opzionale `editing: Transaction?` (una delle due gambe collegate). In modalità modifica, `save()` aggiorna **entrambe** le gambe esistenti in modo sincronizzato (importo, data, note, stato fatto/pianificato, conti "Da"/"A") invece di crearne di nuove — il ruolo (`.uscita`/`.entrata`) e il `transferGroupId` di ciascuna gamba non vengono mai alterati, solo il conto assegnato.
- `TransactionsView`: il tap su un trasferimento apre ora `AddTransferView(editing:)` in una sheet, al posto dell'alert bloccante rimosso.
- Aggiunta la traduzione di "Modifica trasferimento" nelle 6 lingue non italiane.

### v3.5 (luglio 2026) — Colori semantici positivo/negativo, fix ricorrenze, tour a due livelli riscritto

**Colori (verde/rosso), indipendenti dal tema attivo:**
- Nuovi `DS.positive`/`DS.negative` in `Theme.swift` (toni smorzati, adattivi chiaro/scuro) + `DS.signColor(_:)` come unica fonte di verità per "colora in base al segno"
- Saldi (Home, Conti) colorati per segno; uscite/entrate colorate ovunque appaiano come riga (Movimenti, Home, storico ricorrenze) tranne i trasferimenti (restano neutri: non sono un guadagno/perdita reale)
- Statistiche: "Uscite"/"Entrate" e relativi grafici (barre, linea, legenda, barre per categoria), confronto anno su anno colorato in base a miglioramento/peggioramento
- Budget: resta neutro entro il limite, rosso solo se sforato
- Rimosso un flag morto (`FixedExpenseRow.colorCoded`) mai attivato da nessuna parte che avrebbe dovuto occuparsi di questo

**Bug fix — motore ricorrenze automatiche (`RecurringTransactionEngine.swift`):**
- **Bug**: quando una transazione con `recurringFrequency` impostata (Settimanale/Mensile/Annuale) veniva creata, il motore che genera le occorrenze future non considerava che il template stesso copre già il proprio periodo (mensile/settimanale/annuale) — perché il template è escluso dal fetch delle transazioni "normali" (`recurringFrequency.isEmpty`). Risultato: al lancio successivo dell'app veniva generata una copia duplicata per lo stesso mese/settimana/anno del template.
- **Fix**: aggiunto un controllo esplicito che salta la generazione se la data del template ricade già nel periodo corrente.
- Verificato separatamente che il rilevamento passivo delle ricorrenze (`RecurringSeriesDetector`, tab "Ricorrenti") **non** esclude le transazioni da Tutti/Uscite/Entrate/Trasf. — sono due sistemi distinti, il secondo è solo di lettura/analisi.

**Tour onboarding — riscritto da "un'icona per tab" a step sui singoli elementi:**
- Livello 1 (panoramica) ora ha 16 step-elemento (Home ×4, Movimenti ×3, Statistiche ×3, Pianifica ×3, Conti ×1) invece di un semplice spotlight sull'icona della tab bar; motore di spotlight anchor-based condiviso col Livello 2
- Aggiunti campi di tuning per-step (`spotlightPadding`, `spotlightYOffset`, `secondaryAnchorID`, `cardAtTop`) per correggere ritagli troppo piccoli/grandi, margini asimmetrici e card che coprivano il contenuto spiegato
- Lo step "Tutti i movimenti" ora naviga davvero dentro la sezione e ne mostra il contenuto reale mentre lo spiega, richiudendola quando si avanza
- Fine tour: torna sempre alla Home (prima restava sull'ultima tab visitata)
- Rimossa la spiegazione del FAB "+" ovunque (sia il mini-tour post-tour sia lo step dedicato in Conti) e i mini-tour per barra di ricerca/spese ricorrenti — giudicati poco chiari
- Bug fix: bottone "Elimina" nello swipe (Movimenti) ereditava un tint ambientale pensato per altro, mostrando sfondo bianco/icona nera in tema scuro invece del rosso di sistema
- Bug fix: la tastiera della ricerca in Movimenti ricompariva da sola tornando all'hub dopo aver aperto una sezione — il focus non veniva mai resettato

### v3.4 (luglio 2026) — Fix mini-tour contestuali che non comparivano mai

- **Bug**: `MoneyTrackerApp` montava `TourOverlayView` solo quando `tourManager.isActive` era vero (panoramica in corso). I mini-tour contestuali di Livello 2 (`ContextualHint`, il tooltip "Ho capito" tab per tab) scattano invece **dopo** che la panoramica è finita — la view che li disegna non esisteva più in quel momento, quindi non comparivano mai.
- **Fix**: la condizione di montaggio ora è `tourManager.isActive || tourManager.activeHint != nil` (`MoneyTrackerApp.swift`).
- **Bug correlato**: al termine della panoramica l'utente resta sull'ultima tab visitata durante il tour; il trigger dei mini-tour in `ContentView` scattava solo su `onChange(of: selectedTab)`, quindi l'hint di quella tab non partiva mai finché non se ne usciva e vi si tornava. Aggiunto un secondo trigger su `onChange(of: tourManager.isActive)` che controlla subito la tab corrente a fine tour.
- **Contenuto**: aggiunto il mini-tour `hint.goalsList` (anchor `goalsList`, già presente in `PianificaView` ma orfano) per spiegare gli obiettivi di risparmio quando si passa al segmento "Obiettivi" — prima quella sezione non aveva alcuna spiegazione contestuale. Rifiniti alcuni testi italiani per un tono più professionale (`hint.tabStatistiche.body`, `hint.movimentiHub.body`, `hint.fab.body`).

### v3.3 (luglio 2026) — Fix tocco posteriore/Siri: transazioni che sparivano dopo il salvataggio

- **Bug**: `AddExpenseIntent`/`AddIncomeIntent` (App Intent usati dal tocco posteriore e da Siri/Comandi Rapidi) girano in un processo separato dall'app principale. Il salvataggio locale andava a buon fine (da qui il messaggio "salvato!"), ma il loro `ctx.save()` non generava la notifica `ModelContext.didSave` osservata da `SyncService.recordChanges()` nel processo principale — quindi la transazione non veniva mai marcata come "da sincronizzare". Alla riapertura dell'app, la sequenza push→pull di `SyncService` trattava la transazione (mai arrivata su Supabase) come cancellata da un altro dispositivo e la eliminava anche in locale.
- **Fix**: aggiunto `SyncService.markTransactionDirty(_:)`, chiamato esplicitamente da entrambi gli Intent subito dopo `ctx.save()`, per marcare la transazione come dirty a prescindere dal processo in cui è stata creata (vedi `Sync/SyncService.swift`, `Intents/AddExpenseIntent.swift`).

### v3.2 (luglio 2026) — XCUITest e automazione notturna

- Nuovo target **MoneyTrackerUITests** (XCUITest) nel progetto Xcode, creato via script Ruby (`xcodeproj` gem) sul `project.pbxproj`
- 12 test UI in 4 classi: flusso movimenti, conti, categorie, e uno stress test di navigazione (tab switching rapido, apertura/chiusura ripetuta di fogli, aggiunta/eliminazione multipla)
- Aggiunto hook `MoneyTrackerApp.isUITesting` (`--uitesting` come launch argument): bypassa login Supabase, Face ID e tour di onboarding, forza la modalità demo con dati deterministici — nessuna chiamata di rete durante i test
- Aggiunti `accessibilityIdentifier` su tutti gli elementi interattivi chiave (campi, bottoni, swipe actions) in AddTransactionView, AccountsView, CategoryManagementView, SettingsView, TransactionsView, ContentView (FAB), BudgetView, GoalsView
- `TestPlan.xctestplan` aggiornato per includere il nuovo target
- **Routine notturna**: script `run_nightly_tests.sh` + LaunchAgent `com.moneytracker.nightlytests.plist` (fuori dal repo, in `~/Desktop/NightTestApp/`) — esegue i test ogni notte alle 4:00, corregge automaticamente il codice con Claude Code headless in caso di fallimento (fino a 5 tentativi), scrive `report_notturno.md` e apre una PR

### v3.1 (luglio 2026) — Riorganizzazione e documentazione

- Riorganizzata struttura cartella: Views/, Domain/, Models/, Auth/, Export/, Intents/, Debug/, Persistence/, Formatting/, OnboardingTour/, Sync/
- Eliminati file residui (.Rhistory, worktree stantio)
- Tutta la documentazione consolidata in questo unico file

### v3 (giugno–luglio 2026) — Enterprise audit e bug fix

**43 miglioramenti su 6 aree:**

- **FormatterCache**: eliminata allocazione `NumberFormatter`/`DateFormatter` per ogni render (hot path)
- **DashboardView**: `List` fissa → `LazyVStack` (Dynamic Type fix)
- **GoalsView**: `EmptyStateView`, VoiceOver, bug `load()` con "1000.0"
- **BudgetView**: `EmptyStateView`, VoiceOver su `BudgetRow`
- **AddTransactionView**: keyboard navigation con `@FocusState`
- **AddTransferView**: `.submitLabel(.done)` su importo
- **AddExpenseIntent**: `try!` → `try?` safe init (SEC-01 critico)
- **StatisticsView**: `CategoryStat.id` stabile, `shortMonthFormatted` via FormatterCache
- **TransactionsView**: `filteredSnapshot` per accesso centralizzato
- **NotificationManager**: alert saldo basso per singolo conto
- **SettingsView**: loading indicator CSV/PDF, toggle report mensile, animazioni spring
- **i18n**: sezione Siri localizzata in 6 lingue, accessibility labels con `String(localized:)`
- **QA**: rimossi 7 `print()` di debug da TabBarFrameCapture e TourOverlayView

### v2 (primavera 2026) — Feature complete

- Conti multipli con saldo attuale / saldo atteso
- Trasferimenti tra conti (inclusi pianificati)
- Budget per categoria con filtro per conto
- Obiettivi di risparmio
- Shortcut Apple (banner senza aprire l'app)
- Multi-lingua 7 lingue
- Statistiche mensili con grafici
- Esportazione CSV e PDF
- Ricorrenze automatiche (`recurringFrequency`)
- Biometria (Face ID / Touch ID)
- Onboarding tour (in sviluppo)

### v1 (inverno 2025) — Base

- Progetto iniziale: transazioni, categorie, saldo singolo conto

---

## 11. Workflow Checkpoint

Ogni volta che si fa un checkpoint significativo:

1. **Aggiorna questo documento** (`docs/MoneyTracker.md`) con le modifiche apportate
2. **Rigenera il PDF**: `cd /Users/matteo/Desktop/MoneyTracker && pandoc docs/MoneyTracker.md -o docs/MoneyTracker.pdf --pdf-engine=weasyprint`
3. **Commit e push**: `git add -A && git commit -m "checkpoint: [descrizione]" && git push`
4. **Aggiorna il grafo**: `/graphify --update` in Claude per aggiornare `graphify-out/`

---

*Documento unico — aggiornato ad ogni checkpoint · Generato con Claude (Anthropic)*
