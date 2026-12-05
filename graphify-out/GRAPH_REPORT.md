# Graph Report - MoneyTracker  (2026-12-05)

## Corpus Check
- 910 files · ~1,038,440 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 14030 nodes · 33325 edges · 836 communities (603 shown, 233 thin omitted)
- Extraction: 91% EXTRACTED · 9% INFERRED · 0% AMBIGUOUS · INFERRED: 2977 edges (avg confidence: 0.8)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `375bb52a`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- CategoryManagementView & AddTransactionView
- Ricorrenze — motore backfill & Intents dirty-tracking
- Sync/ricorrenze — file sorgente del checkpoint settembre 2026
- Schema Migration V1→V2 (Decimal precision)
- Supabase DTOs (SBAccount/SBBudget/SBGoal/SBTransaction)
- Community 5
- AppIntents — Tocco posteriore/Siri (AddExpenseIntent)
- Supabase CodingKeys (snake_case mapping)
- Community 8
- Community 9
- Community 10
- Community 11
- Community 12
- AddTransactionView & roadmap funzionalità future
- DashboardView
- Community 15
- SettingsView — biometria, export, GDPR
- View
- Bug noti Dashboard/GoalsView & FormatterCache
- AddTransferView, changelog, automazione test notturni
- Community 20
- Community 21
- RecurrenceEditorView
- Community 23
- Budget/Obiettivi & localizzazione 7 lingue
- Modelli dati (Account/Budget/Transaction) & rettifica saldo
- Design system, App Icon Bucktrail, colori semantici
- Community 27
- Community 28
- Community 29
- Checkpoint settembre 2026 — Tocco posteriore, perdita dati, ricorrenze arretrate
- Community 31
- Biometria & roadmap Livello 2 (Watch/Widget)
- Community 33
- Community 34
- RecurrenceCalculator
- Community 36
- ModelConfiguration
- Community 38
- Community 39
- Community 40
- Community 41
- RecurrenceOperationStatus
- Community 43
- Community 44
- AddTransactionView
- Community 46
- Community 47
- Community 48
- Community 49
- Community 50
- Community 51
- Community 52
- Community 53
- Community 54
- Community 55
- Community 56
- Community 57
- PianificaView
- Community 59
- Community 60
- Community 61
- Community 62
- Community 63
- Community 64
- Community 65
- Community 66
- Community 67
- Community 68
- Community 69
- AccountType
- Community 71
- Community 72
- Community 73
- Community 74
- Community 75
- Community 76
- Community 77
- Community 78
- Community 79
- Community 80
- AuditLogger
- Community 82
- Community 83
- Community 84
- Community 85
- Community 86
- Community 87
- Community 88
- Community 89
- Community 90
- Community 91
- Community 92
- Community 93
- Community 94
- Community 95
- Community 96
- Community 97
- Community 98
- Community 99
- Community 100
- Community 101
- Community 102
- Community 103
- Community 104
- Community 105
- Community 106
- Community 107
- Community 108
- Community 109
- Community 110
- Community 111
- TxFilter
- Schema
- Community 114
- Community 115
- Community 116
- Community 117
- Community 118
- Community 119
- Community 120
- Community 121
- Community 122
- Community 123
- Community 124
- Community 125
- Community 126
- Community 127
- Community 128
- Community 129
- Community 130
- Community 131
- Community 132
- Community 133
- Community 134
- Community 135
- Community 136
- StatisticsView.swift
- MoneyTrackerApp.swift
- Community 139
- Community 140
- Community 141
- Community 142
- Community 143
- Community 144
- Community 145
- Community 146
- Community 147
- Community 148
- Community 149
- Community 150
- Community 151
- Community 152
- Community 153
- Community 154
- Community 155
- Community 156
- Community 157
- Community 158
- Community 159
- Community 160
- Community 161
- Community 162
- Community 163
- Community 164
- .invalidateAll
- Community 166
- Community 167
- Community 168
- Community 170
- Community 171
- Community 172
- Community 173
- Community 174
- Community 175
- Community 176
- Community 177
- Community 178
- Community 179
- Community 180
- ModelConfiguration
- FloatingTabBar
- .init
- 7. Audit Qualità (Score: 7.2 / 10)
- .init
- Color
- DS
- Schema
- Action
- FontRegistrationTests
- SupabaseManager
- ShareSheet
- MaterializationError
- LoginView
- make
- HapticStyle
- .invalidateAll
- RecurringRule
- .capture
- TransactionsAdvancedFilterSheet
- DaysRemainingPluralTests.swift
- Row
- MemorySyncState
- .dao
- .materializeDue
- ProgrammedRuleCard
- .build
- FilterChip
- S-44 · Sicurezza dei dati — verifica sul codice (2026-11-24)
- AuditLogView
- RecurringSeriesDetailView
- 7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)
- 8. Roadmap
- Scope
- FormatterCache
- DaysRemainingPluralTests.swift
- commissione-suprema-2026-11-24-giro3.md
- SupabaseConfig.swift
- 3. Architettura tecnica
- KeywordCategoryClassifier
- 4. Modello dati
- 7. Migrazione
- String
- Transaction
- Option
- URL
- SignUpView
- Date
- Financial Health Score (0-100, 5 dimensions)
- "Fissi del mese" Home card (fixed expense/income totals)
- Folder reorg + documentation consolidation into single doc
- FormatterCache singleton pattern
- Goal (savings goal) data model
- Obiettivi / GoalsView feature set
- Haptic feedback (swipe edit/delete)
- i18n-01: Siri section untranslated in any language
- i18n-02: hardcoded Italian accessibility labels
- "Interrompi ricorrenza" (stop recurrence) feature
- Italian tax features (Bollette, F24, Detrazioni 19%, 730, TFR trackers)
- On-device keyword-based category classifier
- Localization (7 languages, 340 keys/file)
- Tracciatore Patrimonio Netto (assets - liabilities)
- Nightly test automation (run_nightly_tests.sh + LaunchAgent, 4:00 AM)
- Onboarding Tour (two-level: overview + contextual hints)
- PERF-01: NumberFormatter/DateFormatter allocated per render
- PERF-02: hardcoded € symbol in AddAccountView/AddTransferView
- PERF-R01: Account.currentBalance O(n_tx), scales poorly >5000 tx
- PERF-R02: @Query without fetchLimit in DashboardView
- Privacy radicale / Completamente offline positioning
- Audit Qualità (Score 7.2/10)
- Fix: recurring transactions backfill missed periods instead of only current one
- Fix: recurring engine generated a duplicate occurrence for the template's own period
- Fix: recurring engine now also runs on foreground return, not just cold launch
- Recurring transaction engine (RecurringTransactionActor.processRecurring)
- MoneyTrackerTests/RecurringTransactionEngineTests.swift (backfill/dedup coverage)
- Roadmap Livello 2 — competitive necessities
- Roadmap Livello 4 — future (investments, crypto wallet, FIRE calculator, marketplace, public API)
- SEC-01: try! on ModelContainer in Shortcuts extension crashed on failure
- SEC-02: NotificationManager.isEnabled doesn't verify actual OS authorization
- SEC-04: CheckBalanceIntent biometric policy removed (iOS 26 API change)
- DS.positive/DS.negative semantic colors + DS.signColor(_:)
- Impostazioni / SettingsView feature set
- Setup e Installazione (Xcode signing, USB pairing, Shortcuts banner config)
- Apple Shortcuts integration (AddExpenseIntent)
- Singleton architectural pattern (NotificationManager.shared, FormatterCache)
- SMELL-01: CategoryManagementView empty section bare Text
- SMELL-02: AddGoalView/AddBudgetView missing @FocusState
- Split spese (bill splitting via contacts + iMessage/WhatsApp)
- Statistics trend: bar+line → side-by-side BarMark redesign
- Statistiche / StatisticsView feature set
- Subscription tracker (recurring payment detection, unused-subscription alerts)
- Supabase cross-device sync (in sviluppo; offline-first, TLS+AES-256, last-write-wins)
- Swift 6.0 strict concurrency
- SwiftData persistence (@Model, ModelContext, FetchDescriptor)
- Fix: local data wiped on passive session loss, replaced by stale Supabase snapshot
- Theme.swift design system (DS namespace, spacing, components)
- TourFlowUITests.swift (17-step onboarding regression test)
- Onboarding tour rewrite: per-tab icon spotlight → 16 element-level steps
- Transaction data model
- Movimenti / TransactionsView feature set
- Fix: transfer deletion confirmation dialog not firing inside "Trasf." section
- Edit existing transfer (AddTransferView editing: parameter)
- CSVFile Transferable (DataRepresentation, no temp file on disk)
- v1 (inverno 2025) — Base milestone
- v2 (primavera 2026) — Feature complete milestone
- v3 (giugno-luglio 2026) Enterprise audit: 43 improvements across 6 areas
- Apple Watch App (watchOS + WatchConnectivity, planned)
- WidgetKit Home/Lock Screen widget (planned)
- MoneyTrackerUITests XCUITest target (12 tests, 4 classes)
- "Stipendio → Zero" zero-based budgeting (YNAB-style)
- Budgeting (per category/account)
- Demo mode (try without account)
- Multi-account tracking
- Multi-device sync via Supabase
- Multi-language support (7 languages)
- Personal Finance Tracker (README)
- Savings goals
- Security via Supabase Row Level Security (RLS)
- Smart categorization (keyword-based)
- Visual insights (color-coded charts)
- Esito test notturno: TEST OK (tentativo 1/5)
- 8. Roadmap
- Decimal
- RecurringSeriesDetailView
- test-fumo.sh
- PIANO DEI LAVORI
- copilot-instructions.md
- README.md
- .centsSurviveSwiftDataAndDTOJSON
- README.md
- 7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)
- build.py
- FormatterCache
- .resolve
- README.md
- ProgrammedRuleCard
- build.gradle.kts
- script.js
- Bundle
- ModelConfiguration
- Proposte in ordine
- Decimal
- Direttive social Bucktrail
- .rule
- AddAccountView
- 11. Piano di lavoro
- ShareSheet
- AccountBalanceCache
- SyncStatus
- Option
- .centsSurviveSwiftDataAndDTOJSON
- 7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)
- FormatterCache
- HttpSupabaseApiTest
- Row
- FakeLocalStore
- Statistics
- NotificationScheduler
- RecurrenceEditorSheet
- RecurringRuleEntity
- AuthManager.kt
- NotificationRules
- QuickAdd.kt
- Snapshot
- categoryLabel
- Content
- 10. Piano di prova
- RecurringMaterializerTests
- 12. Rischi, costi, decisioni
- Budgeting
- QuickAddTest
- .rule
- SyncMapperTest
- String
- StatisticsScreen
- AccountEditingTest
- NotificationRulesTest
- HttpHostileServerTest
- TransactionData
- SupabaseManager
- 4. Schermata per schermata
- AccountEditing
- 7. Interfaccia
- TransactionEntity
- .build
- 9. Setup e Installazione
- HomeScreen
- .ledger
- SchemaMigration.swift
- MoneyTrackerApp.swift
- ScriptedApi
- PianificaView
- DemoDataTest
- H
- 6. Coerenza con S-50
- HomeAccountOrder
- SessionStore
- StatisticsTest
- 3. Logica di dominio da portare identica
- 11. Rischi e decisioni
- Theme.kt
- 5. Interfaccia
- SupabaseManager
- .rule
- 10. Piano di lavoro
- 1. Visione e Posizionamento
- SfIcons
- AmountsTest
- HomeAccountOrderTest
- SyncStatus
- FontRegistrationTests.swift
- .suggest
- e2e-vectors.py
- .authenticate
- TransactionOpsTest
- .tx
- TrailView
- Calendario social Bucktrail · v2 (23/11/2026)
- ClassifierProvider
- Categories
- ShortcutSetup
- Parità Android ↔ iOS — inventario e checklist
- 5. Auth, sync, Intents, notifiche, export
- Collaudo Android — 2026-11-23
- Commissione Suprema 2026-11-24
- make
- DaysRemainingPluralTests.swift
- Type.kt
- WidgetContentTest
- 1. Token grafici
- Test grafico di parità Android ↔ iOS (B11 + collaudo visivo)
- Collaudo iOS 2026-11-24 (collaudatore, Claude Code · Sonnet)
- RecurrenceCalculator
- RecurringSeriesEditor
- .rule
- CategoryTintTest
- ExportsTest
- AmountsLimitsTest
- 7. Checklist funzioni (F-xxx)
- Stress test Android Bucktrail (2026-11-23)
- SwipeRules
- NetworkMonitor
- Sendable
- CategoryEntity
- CategoryTint.kt
- KeywordCategoryClassifier
- RecurringOps.kt
- Error
- riassunto.mjs
- Mode
- AddGoalView
- AuditLogger
- TxFilter
- Movement
- RecoveryKey
- ApiException
- esporta.py
- FilterChip
- MovementRow
- TransactionsSecondaryChips
- ProgrammedRuleCard
- RecurringSeriesDetailView
- Date
- .format
- Fixture
- Type.kt
- .plan
- AuditLogView
- .tx
- .resolve
- 4. Modelli Dati
- CodingKeys
- .forceReset
- .build
- .loginAndBothPushAndPullUseOnlyOriginalPlainCalls
- Selection
- .dateFormatter
- .dateFormatter
- SyncEngine.kt
- SupabaseConfig.swift
- CodingKeys
- categoryLabel
- .isDuplicate
- .plan
- AdvancedFilterSheet
- .movement
- Failure
- E2EStringsTest
- .saveTransaction
- FilterChip
- MovementRow
- FormatterCache
- TransactionsAdvancedFilterSheet
- CodingKeys
- Scope
- ios-strings-to-android.py
- E2EOperation
- SyncStatus
- ExportsTest
- MoneyTrackerApp.swift
- RecurringSeriesDetailView
- RecoveryKeyCard
- .bothClientsDecodeAllVaultRows
- DaysRemainingPluralTests.swift
- E2EMigratorGenerationTests.swift
- .decode
- OldClientURLProtocol
- ObsoleteVaultFilterTest
- FontRegistrationTests
- AuditLogView
- HapticStyle
- Date
- ProgrammedRuleCard
- .testLiveSync
- RecurringSeriesDetailView
- 1. Modello di minaccia
- FilterChip
- Fixture
- applyFileProtection
- .isEnabled
- E2EOperation
- DaysRemainingPluralTests.swift
- Row
- MoneyTrackerApp.swift
- MoneyTrackerApp.swift
- SyncBaselineTest
- UploadMode
- Failure
- Scope
- .sortedForDisplay
- E2EMigratorGenerationTests.swift
- E2EKeyStoreInstrumentedTest
- .exchange
- .owns
- SyncAccountLinkHttpTest
- GoldenURLProtocol
- .nativeRows
- ObsoleteVaultURLProtocol
- RecurringSeriesDetectorTests
- .forceReset
- e2e-vectors.py
- AddTransactionView.swift
- E2ECryptoTests.swift
- SchemaMigration.swift
- RecoveryKeyInputFormatterTests
- MonthlyPlannedBalanceTests
- Theme.kt
- LifecycleURLProtocol
- CodingKeys
- AddTransactionView.swift
- 6. Flussi UI (stile «Sentiero»)
- AuditLogView
- RecurrenceCancelAndHomeUITests
- CacheInvalidationTests
- ProjectionAndOverdueCacheTests
- FuturePlannedRulesTest
- .testShowcaseScreens
- Phase
- PIANO DEI LAVORI
- NameSuggestionSource
- VaultRemote.swift
- .habits
- TransactionsSecondaryChips
- AddTransactionView.swift
- Appendice S-80d · SQL
- E2EOperation
- MovementRow
- .testLiveSync
- Fixture
- UploadMode
- .historyMovement
- Type.kt
- .perform
- .isEnabled
- .compute
- RecurringSeriesDetailView
- CategoryFlowUITests
- ExportsTest
- 14. Invarianti e piano di test
- 2. Decisioni
- 3. Modello dati
- CategoryClassifying
- start
- ImportPlannerTests
- Aggregatori PSD2 / Open Banking (AIS) a basso costo per sviluppatore singolo in Italia (stato fine 2026)
- .writeAutomaticBackup
- ImportJournalCodec
- SplitReminderScheduler
- ImportSyncCoordinating
- ImportFlowModel
- ImportReaderTests
- SplitFilterPeopleUITests
- SplitCreditSegment
- .put
- SplitCreditList.kt
- .assertParity
- ImportSupport.kt
- LedgerFuzzTest
- HomeOpenCreditsCard
- Scenario
- .volumesAtRowLimitApplyReplaceUndoAndExpiredUndo
- String
- .planSplits
- .plan
- .post
- SplitReminderScheduler
- .makeDataset
- SplitCreditsFilterView
- .planRounded
- SplitExportTest
- SplitVectorSamples
- FakeSupabaseSplitTests
- Call
- ImportFlowUITests
- .schemaStatements
- .api
- .plan
- AuditLog
- .evaluate
- .provideGlance
- FakeServer
- ImportJournal
- ImportApplyError
- .planFromOpenCreditsMatchesFullScan
- .demoBackupData
- PausingRemote
- GatedRemote
- AddTransactionForm.kt
- SplitRowPresentation.kt
- .buildV2
- AddSplitPaymentSheet
- SplitFormRegressionUITests
- .from
- QuietSync
- .loadActiveJournal
- .message
- WhatIfSheet
- SpyLiveSyncCoordinator
- .isDuplicate
- .rows
- .rows
- ImportDateFastPathS71s1bTests
- SplitLocalizationTests
- Collegare le banche senza pagare il canone
- .diff
- SplitProgressBar
- .world
- ProtectedDevice
- RecurringMaterializer
- .applySplitWrites
- Phase
- CodingKeys
- ImportColloadoRegressionTests
- .testGermanAXXLVerificationScreens
- SplitShareIntent
- Commissione Suprema — import S-71, secondo giro (2026-11-30)
- AddTransactionDoneToggleTests
- IntentLocalizationTests
- .build
- ImportLimits
- .failedJournalWriteClearsPreviousJournalAndWarnsNoUndo
- fromParticipants
- QuietSync
- .forceReset
- .placeholderSignature
- OverduePlannedMovementsTest
- 9. Setup e Installazione
- .readFileData
- 6. Collegamento con account esistenti (niente doppioni, niente furti)
- Decisioni da approvare — lavoro notturno 2026-12-01
- .roundTrip
- StubSyncCoordinator
- OverduePlannedUiTest
- RecoveryKeyCard
- 8. Cancellazione account e revoca
- WhatIfScenarioTests
- SplitShareTextAndPaymentLogicTest
- StrictAmountParsingTests
- .firstBy
- 1. Visione e Posizionamento
- SplitStore
- test-ui-ios.sh
- LockedBox
- StrictRecurrenceAmountTests
- ModelContext
- Decimal
- Decimal
- ModelContext
- Decimal
- Decimal
- AuditLogView
- 12. Privacy e sicurezza
- 18. Cosa serve a Matteo (passo passo)
- 6. Pipeline e dati
- 11. Offline e casi d'errore
- 14. Configurazione: cosa serve a Matteo (passo passo)
- UploadMode
- SplitFormUnitTests
- 13. Messaggi non riconosciuti e apprendimento
- 15. Schermate, testi, accessibilità
- 9. Categoria, conto, conferma
- 12. Regole Apple/Google e grafica dei pulsanti
- 13. Privacy
- 15. Test e sicurezza
- 9. Protezione avanzata (E2E) senza password
- BankNotificationModels.kt
- 3. Vincoli e decisioni
- 5. Schermata e badge
- RecurrenceException
- notte.sh
- RecurrenceCalculator
- StorePaywallContent
- StorePolicyTest
- HttpHostileServerTest
- AuthSafariSheet
- SocialAuthLogicTests.swift
- MovementSectionTotalsTest
- PlayBillingGateway
- .now
- RelayHintStore
- TrustedClockState
- LoginMethod
- SocialAuthAndroidTest
- .rule
- StoreErrorMessage
- SettingsView
- StorePolicyTests.swift
- NotificationEnvelope
- TransactionOps
- ScriptedApi
- .rows
- StubStoreGateway
- BankNotificationEngineTests.swift
- StubEntitlementsTransport
- .capture
- .init
- RequiresFullAccessModifier
- .parseDecimal
- .write
- MonthlyPlannedBalanceTests
- StorePolicyTests
- .matches
- SplitMix64
- Decimal
- StoreHomeBannerView
- BankNotificationEngineTests.swift
- FullAccessGate
- AndroidClockProvider
- RowInteropTest
- GoogleSignInCoordinator.swift
- CodingKeys
- CodingKeys
- MonthlyStartNotificationTest
- MovementSectionTest
- MoneyTrackerApp.swift
- TransactionsSecondaryChips
- .encodesAndDecodesEveryBatchOffMainThread
- BankInboxStoreAndroidTest
- .plan
- FilterChip
- .makeGate
- RegisterWalletTransactionIntent
- StubSyncCoordinator
- .parseJson
- HttpServerTimeFetcher
- WhatIfSheet
- HabitsView
- OverduePlannedUiTest
- StoreConfig
- .buildMonthlyStart
- E2EMigratorGenerationTests.swift
- SocialAuthLocalizationTests
- TransactionFormKind
- BankNotifStringsTest
- StoreStringsTest
- 21. S-83n · Memoria esercenti (nome personalizzato + categoria)
- Type.kt
- BankNotifLocalizationTests.swift
- .placeholderSignature
- StoreLocalizationTests.swift
- README.md
- README-s92.md
- NSString
- FilterChip
- AccountBalanceCache
- RevealableSecureFieldTests.swift
- SignUpView
- RegisterWalletTransactionIntent
- MarkForReimbursementSheet
- MarkForReimbursementSheet
- CodingKeys
- TransactionsSecondaryChips
- OverdueEndOfMonthTests
- UploadMode
- SignUpView
- .checkFixedExpenseSwipe
- SplitFormUnitTests
- OverduePlannedMovementsTest
- HabitsView
- OverduePlannedUiTest
- AccountOrderingR14Test
- SocialLogin
- .build
- .migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData
- TrailView
- AddGoalView
- .buildMonthlyStart
- .isEnabled
- RecurrenceConfirmationStringsTest
- Type.kt
- UploadMode
- E2EMigrationTransportInstrumentedTest
- SecureWindowProtectionTest
- acquire
- StoreSettingsSection
- .exchange
- FuturePlannedRulesTest
- ListSortingTests
- KeychainStoreCache
- E2EMigratorGenerationTests.swift
- BudgetHeroFlipR11Test
- AddTransferView
- SplitPersistenceTests
- AppVersionTest
- SplitCreditsActionsR12Test
- .expectPaywall
- OverdueEndOfMonthTests
- AddTransactionDoneToggleTests
- FontRegistrationTests
- SplitFormUnitTests
- .hasActiveVaultKey
- .cleanupLegacyMonthlyReportIfNeeded
- Fixture
- Scalar
- .seed
- FilterChip
- AddGoalView
- installa-coci.sh
- .fullExportMatchesFixtureAndSurvivesJsonRoundTrip
- .forceReset
- .loadFromUri
- MarkForReimbursementSheet
- SplitShareTextAndPaymentLogicTest
- TransferPresentationTest
- StubSyncCoordinator
- .observeTransactionUpdates
- .setAccountTarget
- .canTogglePlanned
- E2EMigrationTransportInstrumentedTest
- ObsoleteVaultFilterTest
- Failure

## God Nodes (most connected - your core abstractions)
1. `Bool` - 524 edges
2. `Foundation` - 243 edges
3. `Text` - 189 edges
4. `SwiftData` - 139 edges
5. `Testing` - 133 edges
6. `Row` - 127 edges
7. `MoneyTracker` - 127 edges
8. `TransactionEntity` - 122 edges
9. `SyncTable` - 112 edges
10. `Split` - 110 edges

## Surprising Connections (you probably didn't know these)
- `pauseE2ESync()` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/Sync/SyncService+E2E.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt
- `BankSettingsBlock()` --references--> `Color`  [EXTRACTED]
  03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/banknotif/ui/BankLinkedAccountsUi.kt → MoneyTracker/Views/Theme.swift
- `AppLockState` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/Auth/AppLockGate.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt
- `LockOverlay` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/Auth/AppLockGate.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt
- `AuthWelcomeView` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/Auth/AuthWelcomeView.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt

## Import Cycles
- None detected.

## Communities (836 total, 233 thin omitted)

### Community 0 - "CategoryManagementView & AddTransactionView"
Cohesion: 0.08
Nodes (23): Encodable, Activation, ActivationRollback, E2EServer, E2EServerAccess, E2EServerLookup, absent, row (+15 more)

### Community 1 - "Ricorrenze — motore backfill & Intents dirty-tracking"
Cohesion: 0.09
Nodes (33): ArraySlice, CodingKeys, id, keyId, kind, payload, userId, IDRow (+25 more)

### Community 2 - "Sync/ricorrenze — file sorgente del checkpoint settembre 2026"
Cohesion: 0.05
Nodes (43): 0. Regole comuni a tutti i task, Cosa cambia per l'utente, Cosa cambia per l'utente, Cosa cambia per l'utente, Cosa cambia per l'utente, Cosa cambia per l'utente, Decisioni tecniche, Domande per Matteo (non decise dall'architetto) (+35 more)

### Community 3 - "Schema Migration V1→V2 (Decimal precision)"
Cohesion: 0.05
Nodes (35): ImportApplier, LiveImportSyncCoordinator, defaultAvailableDiskSpace(), ImportBackupStorage, ByteArray, File, ImportOptions, LocalDek (+27 more)

### Community 4 - "Supabase DTOs (SBAccount/SBBudget/SBGoal/SBTransaction)"
Cohesion: 0.11
Nodes (10): InvalidRow, Nothing, HttpSupabaseApiTest, Int, ServerSocket, Socket, String, Recorded (+2 more)

### Community 5 - "Community 5"
Cohesion: 0.11
Nodes (13): NavigationStressUITests, RecurrenceCancelAndHomeUITests, String, RecurrenceFlowUITests, String, XCUIElement, TransactionFlowUITests, Int (+5 more)

### Community 6 - "AppIntents — Tocco posteriore/Siri (AddExpenseIntent)"
Cohesion: 0.09
Nodes (18): ImportStreamingS71s2Test, InMemoryImportStore, Any, Boolean, ByteArray, File, ImportApplier, ImportJournal (+10 more)

### Community 7 - "Supabase CodingKeys (snake_case mapping)"
Cohesion: 0.23
Nodes (5): Instant, Int, RuleSnapshot, String, RecurrenceCalculatorTest

### Community 8 - "Community 8"
Cohesion: 0.20
Nodes (10): Card, Binding, Decimal, Int, LocalizedStringKey, String, UUID, WhatIfBaseline (+2 more)

### Community 9 - "Community 9"
Cohesion: 0.11
Nodes (24): MovementTotalsBlock, Binding, Date, Decimal, Int, MovementSortKey, Occurrence, Set (+16 more)

### Community 10 - "Community 10"
Cohesion: 0.07
Nodes (32): HomeAccountSortMode, DashboardView, HomeAccountOrderSheet, ProjectionCache, Account, BalanceTrail, Binding, Calendar (+24 more)

### Community 11 - "Community 11"
Cohesion: 0.20
Nodes (13): Bar, BigDecimal, List, SplitIndex, String, YearMonth, ZoneId, Labels (+5 more)

### Community 12 - "Community 12"
Cohesion: 0.04
Nodes (47): 0. Indice, 10.1 Tabella, 10.2 `TrustedClock` (logica pura + adattatori), 10. Anti-frode, 11. Offline, acquisti in sospeso, Ask to Buy, 12. Utenti già esistenti al lancio, 13. Prezzi, tasse, quanto incassa Matteo, 14.1 Schermate (iOS `MoneyTracker/Store/Views/`, Android `store/ui/`; mockup S-92m, colori `[?]` Matteo S-92c) (+39 more)

### Community 15 - "Community 15"
Cohesion: 0.20
Nodes (9): a) Diagnosi: perché oggi le ricorrenti "non compaiono", b) Modello dati, c) Algoritmi, d) Eccezioni (`Domain/RecurringSeriesEditor.swift`, `@MainActor`), Domande per Matteo, e) Viste (solo interfaccia dati, la grafica la fa l'impresa grafica sul mockup), f) Test (Swift Testing, `@Suite`, container in memoria `SchemaV3`), g) Sotto-task (ordine obbligato) (+1 more)

### Community 16 - "SettingsView — biometria, export, GDPR"
Cohesion: 0.04
Nodes (59): UUID, parseUuidOrNull(), accountSnapshot(), budgetSnapshot(), byUuid(), categorySnapshot(), goalSnapshot(), ImportDatabaseStore (+51 more)

### Community 17 - "View"
Cohesion: 0.11
Nodes (19): In corso / prossimi, S-0 [x] Rimozione del tour, S-11 [x] Riserve da S-5 (XL e badge demo) — assorbito da S-12; resta solo tab bar XL in S-10, S-12 [x] Movimenti: pagina unica + zona sotto i chip + Ricorrenti (da mockup) — collaudo 2026-11-14 01:30 ok, S-13 [x] (S-13f chiuso da Matteo 2026-11-16) Motore ricorrenze a serie virtuali (D-008), S-1 [x] Token, font, dark mode, S-2 [x] Componenti base (chiuso 2026-11-13 20:40, collaudatore), S-2b [x] Correzioni componenti base (+11 more)

### Community 20 - "Community 20"
Cohesion: 0.29
Nodes (6): Chi fa meglio cosa (osservazioni, non verità: aggiornare), Cosa va bene (da tenere), Da cambiare nell'azienda (priorità alta), Esiti recenti, LEZIONI PER L'AZIENDA — da MoneyTracker (redesign Sentiero), Suggerimenti per la versione successiva

### Community 22 - "RecurrenceEditorView"
Cohesion: 0.16
Nodes (18): build_and_sign_apk(), checked(), Emulator, ensure_device_unlocked(), enter_system_pin(), FakeApi, find_apksigner(), free_emulator_port() (+10 more)

### Community 27 - "Community 27"
Cohesion: 0.07
Nodes (35): data, DiskSpaceProvider, AccountRecord, BackupEntry, BudgetRecord, CategoryRecord, GoalRecord, ImportBackupStorage (+27 more)

### Community 29 - "Community 29"
Cohesion: 0.11
Nodes (24): chiave(), chiave_hreflang(), file_da_url(), leggi(), Lettore, main(), Pagina, Path (+16 more)

### Community 30 - "Checkpoint settembre 2026 — Tocco posteriore, perdita dati, ricorrenze arretrate"
Cohesion: 0.06
Nodes (36): CodingKeys, accountId, accountLinkCleared, amount, category, categoryIcon, colorHex, createdAt (+28 more)

### Community 31 - "Community 31"
Cohesion: 0.33
Nodes (5): Cartellino, Claude Code = CAPOCANTIERE, Lavoro in parallelo (AGENTS.md §4), Quando un'impresa o un subagente ha finito, Risparmio di crediti (regole ferree)

### Community 34 - "Community 34"
Cohesion: 0.06
Nodes (39): Long, SemanticsMatcher, String, MovementListLoadUiTest, ThinDivider(), AdvancedFilterSheet(), AmountField(), DateRow() (+31 more)

### Community 35 - "RecurrenceCalculator"
Cohesion: 0.24
Nodes (10): Date, RecurringCollisionTests, RecurringSeriesEditorTests, Calendar, Date, Int, ModelContainer, ModelContext (+2 more)

### Community 36 - "Community 36"
Cohesion: 0.10
Nodes (20): 11.3 Task di Claude Code, S-60a · Contratto e vettori condivisi (≈ 1,5 h), S-60b · Funzione `bank` (≈ 2 h), S-60c · SQL e server finto (≈ 1,5 h), S-60d · Dominio puro iOS (≈ 2 h), S-60e · Dominio puro Android (≈ 2 h), S-60f · Modelli iOS e SchemaV4 (≈ 1,5 h), S-60g · Room 3 → 4 (≈ 1,5 h) (+12 more)

### Community 37 - "ModelConfiguration"
Cohesion: 0.22
Nodes (22): background(), body_slide(), brand(), closer(), diagram(), font(), frame(), infographic() (+14 more)

### Community 38 - "Community 38"
Cohesion: 0.09
Nodes (22): Commissione Suprema S-13h (2026-11-14 11:08), Fatti, S-16 [x] FUORI DAL RESTYLING (test su precisione Decimal elevata) Verificare precisione Decimal elevata nella persistenza RecurringRule, S-17 [x] (collaudo ok 2026-11-14) Pull: non cancellare regole locali non ancora spedite, S-18 [x] Rifinitura grafica dei virtuali e delle serie programmate, S-19 [x] Revisione testi e traduzioni S-13g · collaudato 2026-11-16 09:47: collaudo ok (solo 7 strings + .cantiere, plutil ok, 380 chiavi allineate, nessuna chiave persa, 0 marker). Approvazione Matteo in APPROVAZIONI.md ancora ⏳. Note: de "Keine" per "Conto" (neutro) → "Keines"; es "Ninguno" per "Conto" (cuenta) → "Ninguna"; de riga 103 resta "Vorkommen"; zh riga 103 "记录" per occorrenze (vs 项目). · **chiuso 2026-11-16 09:48: collaudo ok** (5ca721e): de «Keines»/«Termine», es «Ninguna», zh «项目» applicati, chiavi invariate, plutil ok, nessun altro «Vorkommen»/«记录» residuo (99 «历史记录» = Storico ok). Approvazione Matteo in APPROVAZIONI.md resta ⏳; «Termin» (de) e i termini segnalati vanno riletti da un madrelingua., S-20 [x] collaudato 2026-11-14 11:06 (bf9727e: guard ok, regressione ok, 68 unit verdi) CONFERMATO Verificare editor di una serie terminata prima della prima occorrenza, S-21 [x] Performance: ricalcoli per riga in TransactionsView (Commissione S-13h, giudice 4: 8/10) (+14 more)

### Community 39 - "Community 39"
Cohesion: 0.05
Nodes (38): 10. Changelog, v1 (inverno 2025) — Base, v2 (primavera 2026) — Feature complete, v3.10 (settembre 2026) — Tre bug critici: Tocco posteriore che "sparisce", perdita dati al login, ricorrenze arretrate, v3.11 (novembre 2026) — Redesign «Sentiero», step 0: rimozione del tour, v3.12 (novembre 2026) — Redesign «Sentiero», step 1: token, font, dark mode, v3.13 (novembre 2026) — Redesign «Sentiero», step 2–12: componenti, tab bar, Home, Movimenti, Impostazioni (S-2…S-5, S-9, S-12), v3.14 (novembre 2026) — Ricorrenze a serie virtuali (S-13) — cambio di schema, sync e modello dati (+30 more)

### Community 40 - "Community 40"
Cohesion: 0.11
Nodes (19): 6. Funzionalità Implementate, Aggiunta Transazione (AddTransactionView), Android (`03_CODICE/bucktrail-android`), Biometria (Auth/), Budget (BudgetView), Conti (AccountsView), Haptic Feedback, Home (DashboardView) (+11 more)

### Community 42 - "RecurrenceOperationStatus"
Cohesion: 0.13
Nodes (24): JVal, array, bool, null, number, object, string, MiniJSONParser (+16 more)

### Community 43 - "Community 43"
Cohesion: 0.11
Nodes (17): 1. Profili (@bucktrailapp), 2. Caption per format (primo blocco), 3. Scheda App Store, 4. Landing, Aggiornamento lancio mobile · testi approvati il 20/11, Bucktrail — testi social, App Store, landing (v1), Dubbi per Matteo, English (+9 more)

### Community 44 - "Community 44"
Cohesion: 0.14
Nodes (15): ByteArray, String, RecoveryKey, CryptoException, Failure, ByteArray, Int, String (+7 more)

### Community 45 - "AddTransactionView"
Cohesion: 0.36
Nodes (5): hero(), html(), Prima slide / copertina: scura, di impatto. alto=1350 (carosello 4:5) o 1920 (co, slide_app(), slide_fine()

### Community 46 - "Community 46"
Cohesion: 0.17
Nodes (11): dependencies, axe-core, gremlins.js, lighthouse, pixelmatch, playwright, pngjs, description (+3 more)

### Community 48 - "Community 48"
Cohesion: 0.11
Nodes (31): BankAccountLinkEditor(), BankLinkedAccountsModal(), BankSettingsBlock(), BankAccountLink, BankInboxStore, List, Map, String (+23 more)

### Community 50 - "Community 50"
Cohesion: 0.38
Nodes (9): esegui_json(), limita(), main(), peso_locale_kb(), Path, radice(), Interpolazione lineare a tratti: punti = [(x, voto), ...] con x crescente., Peso della home: HTML + risorse locali che richiama (stima senza browser). (+1 more)

### Community 51 - "Community 51"
Cohesion: 0.08
Nodes (25): 11. Workflow Checkpoint, 1. Visione e Posizionamento, 2. Stack Tecnico e Architettura, 3. Struttura del Progetto, 7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»), 8. Roadmap, 9. Setup e Installazione, Bug risolti (sessioni precedenti) (+17 more)

### Community 55 - "Community 55"
Cohesion: 0.22
Nodes (8): 1. Il progetto, 2. La squadra, 3. Frasi-comando (uguali con ogni IA: le skill sono in `.agents/skills/`), 4. Turni e lavoro in parallelo (reparti + «riunione»), 5. Lettura a strati (per risparmiare crediti), 6. Regole ferree, 7. Cartelle e nomi, REGOLAMENTO DI CANTIERE — MoneyTracker

### Community 56 - "Community 56"
Cohesion: 0.03
Nodes (68): 2026-11-16 · Riferimenti S-6/S-7/S-8 (Matteo), 2026-11-17 · Nessun premium in abbonamento, 2026-11-17 · Nome utente dei profili social: @bucktrailapp, 2026-11-17 · Regola permanente del progetto SOCIAL, 2026-11-17 · Social prima di Apple Developer Program, 2026-11-17 · Social senza elementi personali; video in IA in valutazione, 2026-11-17 · Soglie del segnale di interesse (✅ CONFERMATE da Matteo il 2026-11-17, cifre comprese: 40 iscritti, 200 visite, 5%, 5 commenti — non si spostano più) — SC-1b, 2026-11-17 · TikTok: account personale, senza musica (+60 more)

### Community 58 - "PianificaView"
Cohesion: 0.07
Nodes (35): TwoDeviceLiveSyncTest, Criteria, BigDecimal, Boolean, Int, List, String, T (+27 more)

### Community 59 - "Community 59"
Cohesion: 0.50
Nodes (7): candidati(), impronta(), leggi_fonti(), magazzino(), main(), Path, scrivi_fonti()

### Community 61 - "Community 61"
Cohesion: 0.14
Nodes (13): MovementSectionTotals, MovementSectionTotalsValue, Decimal, Occurrence, SplitIndex, Transaction, MovementSectionTotalsTests, Calendar (+5 more)

### Community 63 - "Community 63"
Cohesion: 0.10
Nodes (16): ImportSyncStateRollback, Boolean, com, E2EController, Flow, Job, List, Long (+8 more)

### Community 64 - "Community 64"
Cohesion: 0.33
Nodes (5): Catalogo, Da controllare prima di entrare sullo scaffale, Impronte (sha256, primi 16 caratteri), SCAFFALE DELLE SKILL, Scartate

### Community 65 - "Community 65"
Cohesion: 0.33
Nodes (5): Albo delle assunzioni, Quando un'IA è senza quota, Smistamento (chi fa cosa) — regola: il più economico che lo fa bene, Squadra fissa, SQUADRA — organigramma, smistamento e albo delle assunzioni

### Community 66 - "Community 66"
Cohesion: 0.47
Nodes (4): main(), Path, tipo_di(), trova_magazzino()

### Community 67 - "Community 67"
Cohesion: 0.17
Nodes (15): HomeAccountOrder, Int, List, String, State, HypothesisRow(), Boolean, Int (+7 more)

### Community 68 - "Community 68"
Cohesion: 0.06
Nodes (61): Work, build(), main(), p_dir(), testi(), bars(), before_after(), cards() (+53 more)

### Community 69 - "Community 69"
Cohesion: 0.12
Nodes (18): IntentItem, CategoryChoiceDisplay, IntentCategoryMenu, Movement, NameSuggestion, NameSuggestionSource, history, keyword (+10 more)

### Community 70 - "AccountType"
Cohesion: 0.12
Nodes (19): E2EMigratorTests, Fixture, Interrupted, Remote, E2EMigrationMarker, E2EMigrator, E2EVerifier, Int (+11 more)

### Community 71 - "Community 71"
Cohesion: 0.33
Nodes (5): Cantiere di sviluppo, Features, Personal Finance Tracker, Security, Tech Stack

### Community 72 - "Community 72"
Cohesion: 0.06
Nodes (31): 0. Indice, 10. Casi limite, 11. Impatti per modulo, 12. Sicurezza e GDPR, 13. Costi Supabase (da verificare su supabase.com/pricing al momento dell'avvio: le fonti terze sono discordi), 14. Test, 15. Task (ramo `feature-archivio` da `main`, dopo S-81 unito), 16. Rischi (+23 more)

### Community 73 - "Community 73"
Cohesion: 0.80
Nodes (4): esegui(), manca(), peggiora(), collaudo.sh script

### Community 74 - "Community 74"
Cohesion: 0.60
Nodes (4): main(), Path, radice_progetto(), suggerisci()

### Community 75 - "Community 75"
Cohesion: 0.26
Nodes (7): Instant, Int, Set, String, RecurringOpsTest, World, Action

### Community 77 - "Community 77"
Cohesion: 0.29
Nodes (6): Aperto, CHECKPOINT — MoneyTracker (Bucktrail), Domani si riparte così, Fatto dall’ultimo checkpoint, Siamo qui, Stato di salute

### Community 78 - "Community 78"
Cohesion: 0.40
Nodes (4): Come si costruisce, Dettaglio, MAPPA DEL CANTIERE — dove sta tutto, Social · backup novembre 2026

### Community 79 - "Community 79"
Cohesion: 0.18
Nodes (10): BUCKTRAIL PERSONALE (2026-12-03), Da fare, E2E · Protezione avanzata: promemoria (2026-11-27), Fatte, PER MATTEO — le cose che aspettano te, S-24 — verifica del blocco sul caso reale, S-80hero · Crediti nella card Sentiero, S-80lock · Schermata di privacy (+2 more)

### Community 81 - "AuditLogger"
Cohesion: 0.13
Nodes (22): BankAccountDirectory, BankAccountEvidence, BankAccountIdentifierKind, account, card, sourceOnly, BankAccountLink, BankAccountObservation (+14 more)

### Community 82 - "Community 82"
Cohesion: 0.50
Nodes (3): Dettaglio tentativi, Modifiche automatiche, Report notturno MoneyTracker — 25/07/2026

### Community 85 - "Community 85"
Cohesion: 0.12
Nodes (16): APPROVAZIONI DEL COMMITTENTE, S-14 · confronto mese su mese · ritirate — Matteo 2026-11-16 (S-31), S-14 · formulazione percentuali italiana · ritirate — Matteo 2026-11-16 (S-31), S-30 · Categoria dall’ultima volta · ✅ traduzioni approvate da Matteo 2026-11-16, S-50p · Sito: FAQ sicurezza (IT/EN) e informativa privacy con la Protezione avanzata · ✅ Matteo 2026-11-26 18:23 (operaio, 2026-11-26), S-50v · Privacy dell'app (it/en) · ✅ Matteo 2026-11-26 18:23 (redattore, 2026-11-26), S-50x · Privacy: email dell'account inviate tramite Brevo · ✅ Matteo 2026-11-26 18:54 (capocantiere, 2026-11-26 18:52), S-50y · Meta description e hreflang del sito · ✅ Matteo 2026-11-26 18:54 (redattore, 2026-11-26) (+8 more)

### Community 99 - "Community 99"
Cohesion: 0.05
Nodes (5): Foundation, MoneyTracker, MoneyTrackerTestsBundleToken, SwiftData, Testing

### Community 100 - "Community 100"
Cohesion: 0.27
Nodes (10): android, com, Exception, String, lastLoginMethod(), resetPassword(), signIn(), signInWithGoogle() (+2 more)

### Community 101 - "Community 101"
Cohesion: 0.21
Nodes (6): E2EGateTests, E2EGate, Fixture, Int, SymmetricKey, UUID

### Community 102 - "Community 102"
Cohesion: 0.07
Nodes (39): Bool, LAContextAuthenticator, BudgetDuplicateKey, DayKey, GoalDuplicateKey, ImportPlanner, RuleDuplicateKey, SplitPlan (+31 more)

### Community 103 - "Community 103"
Cohesion: 0.11
Nodes (16): DeleteConfirmationAlertModifier, DeleteConfirmationItem, Account, Binding, Budget, Date, Decimal, Goal (+8 more)

### Community 104 - "Community 104"
Cohesion: 0.16
Nodes (13): HomeProjection, BigDecimal, Boolean, java, List, Map, SplitIndex, String (+5 more)

### Community 105 - "Community 105"
Cohesion: 0.15
Nodes (17): CategoryStat, Charts, App Icon (Dark Mode, 1024x1024), App Icon (Light Mode, 1024x1024), App Icon (Tinted, 1024x1024), CategoryStat, Date, MonthStat (+9 more)

### Community 106 - "Community 106"
Cohesion: 0.17
Nodes (15): SplitEditor, SplitEditorDraft, SplitEditorEvaluation, SplitEditorParticipant, Binding, Date, Decimal, Int (+7 more)

### Community 107 - "Community 107"
Cohesion: 0.09
Nodes (20): BudgetData, Budgeting, GoalData, HeroSideTotals, HeroSummary, BigDecimal, Boolean, Collection (+12 more)

### Community 108 - "Community 108"
Cohesion: 0.24
Nodes (8): BankDraftEditorSheet, Account, Binding, Date, Decimal, String, TransferPresentation, UUID

### Community 109 - "Community 109"
Cohesion: 0.09
Nodes (33): SplitPayment, Date, Decimal, String, UUID, AccountDeletionImpact, ExpenseDeletionChoice, deleteReimbursements (+25 more)

### Community 110 - "Community 110"
Cohesion: 0.07
Nodes (27): 0. Indice, 10. Impatti per modulo, 11. Privacy e sicurezza, 12. Test, 13. Task (ramo `feature-valute` da `main`, dopo S-80 unito), 14. Rischi, 15. Domande per Matteo (con raccomandazione), 1. Obiettivo (+19 more)

### Community 111 - "Community 111"
Cohesion: 0.14
Nodes (14): E2ESettingsOffUITests, E2EUITests, Fixture, interrupted, locked, off, offline, priorAttempt (+6 more)

### Community 112 - "TxFilter"
Cohesion: 0.12
Nodes (10): HttpSupabaseApi, Boolean, Int, java, JsonObject, List, Long, Map (+2 more)

### Community 113 - "Schema"
Cohesion: 0.06
Nodes (42): BankNotificationEngine, BankProfile, DraftSnapshotForDedup, ExistingTxForDedup, Int, Int64, MerchantMemoryRule, NSRegularExpression (+34 more)

### Community 114 - "Community 114"
Cohesion: 0.06
Nodes (43): ComparisonResult, Key, BudgetSortKey, limit, name, usage, GoalSortKey, deadline (+35 more)

### Community 115 - "Community 115"
Cohesion: 0.05
Nodes (68): SplitCreditSwipeUiTest, Unit, rememberNotificationPermission(), AppViewModel, BucktrailApp(), Boolean, LocalDate, ZoneId (+60 more)

### Community 116 - "Community 116"
Cohesion: 0.13
Nodes (30): SemanticsMatcher, String, StressLedgerUiTest, AppData, budgetColor(), BudgetCard(), BudgetContent(), BudgetFlipHeroCard() (+22 more)

### Community 117 - "Community 117"
Cohesion: 0.13
Nodes (23): QuickAddTileService, accountGroupDotColor(), accountGroupLabel(), AccountOrderPreviewRow(), AccountsOrderSheet(), CustomSortChip(), AccountCategoryGroup, BigDecimal (+15 more)

### Community 118 - "Community 118"
Cohesion: 0.22
Nodes (12): AppleRevokeDeps, AppleRevokeEnv, AuthenticatedUser, decodeJwtPayload(), extractAppleSub(), handleAppleRevoke(), jsonResponse(), readBoundedText() (+4 more)

### Community 119 - "Community 119"
Cohesion: 0.06
Nodes (44): Content, Animatable, OptionalAccessibilityIdentifier, RevealableSecureField, Style, auth, e2e, LocalizedStringKey (+36 more)

### Community 122 - "Community 122"
Cohesion: 0.14
Nodes (13): BigDecimal, Boolean, Instant, Int, MutableList, SplitResult, SplitSnapshot, String (+5 more)

### Community 123 - "Community 123"
Cohesion: 0.12
Nodes (28): SplitInvalidReason, duplicateParticipantId, duplicateSplitForExpense, ineligibleExpense, invalidExpenseAmount, invalidMode, invalidOwedSum, invalidParticipantOwed (+20 more)

### Community 124 - "Community 124"
Cohesion: 0.12
Nodes (22): build(), deduplicateAndSortSplits(), foldNameCharacter(), isGraphemeExtend(), BigDecimal, Boolean, Int, List (+14 more)

### Community 125 - "Community 125"
Cohesion: 0.14
Nodes (15): SplitIndex, SplitPersonCreditItem, SplitPersonSummary, Calendar, Date, Decimal, Int, Set (+7 more)

### Community 126 - "Community 126"
Cohesion: 0.23
Nodes (12): Line, SplitPeopleView, SplitShareText, Date, Decimal, Int, SplitPersonCreditItem, SplitPersonSummary (+4 more)

### Community 127 - "Community 127"
Cohesion: 0.11
Nodes (11): E2EMigratorTest, expectError(), InterruptedMigration, E2EController, MigrationRows, Snapshot, SyncService, T (+3 more)

### Community 128 - "Community 128"
Cohesion: 0.06
Nodes (42): StorePaywallSheet, PaywallContext, String, Void, HomeHeroCard, BalanceTrail, Date, Void (+34 more)

### Community 129 - "Community 129"
Cohesion: 0.06
Nodes (79): Hashable, EntityKind, account, budget, category, goal, recurringRule, split (+71 more)

### Community 130 - "Community 130"
Cohesion: 0.09
Nodes (11): ImportInvalidRow, ImportReaderTest, BigDecimal, ByteArray, ImportReadError, String, ImportSplitsS88bTest, ByteArray (+3 more)

### Community 131 - "Community 131"
Cohesion: 0.12
Nodes (15): bannerText(), ImportStrings, ImportApplyResult, ImportPlan, ImportUndoPreview, ImportWarning, Int, Locale (+7 more)

### Community 132 - "Community 132"
Cohesion: 0.17
Nodes (10): CATEGORIE, dirLh, lh, OUT, perTipo, principali, r, raggruppati (+2 more)

### Community 133 - "Community 133"
Cohesion: 0.08
Nodes (38): ExactJSONParser, ExactJSONValue, array, bool, null, number, object, Data (+30 more)

### Community 134 - "Community 134"
Cohesion: 0.12
Nodes (18): Device, Server, SplitSyncTests, Decimal, Device, Int, ModelContainer, ModelContext (+10 more)

### Community 135 - "Community 135"
Cohesion: 0.12
Nodes (14): E2EMigratorCleanupTests, Fixture, Remote, E2EMigrationMarker, E2EMigrator, E2EVerifier, ModelContainer, ModelContext (+6 more)

### Community 136 - "Community 136"
Cohesion: 0.09
Nodes (21): SplitIndex, SplitIndexCache, SplitPreferences, SplitSnapshotAdapter, Decimal, Int, Set, SplitIndex (+13 more)

### Community 137 - "StatisticsView.swift"
Cohesion: 0.25
Nodes (12): E2EVerifier, Boolean, JsonElement, JsonObject, List, Map, Set, Snapshot (+4 more)

### Community 138 - "MoneyTrackerApp.swift"
Cohesion: 0.12
Nodes (21): E2EGate, E2EMigrationDirection, disable, enable, E2EMigrationMarker, LockReason, needsSecret, protectionRemoved (+13 more)

### Community 139 - "Community 139"
Cohesion: 0.08
Nodes (19): Env, ImportSplitsS88Test, Boolean, ByteArray, E, File, ImportApplyResult, ImportAppSnapshot (+11 more)

### Community 140 - "Community 140"
Cohesion: 0.03
Nodes (66): CaseIterable, CodingKeys, errorCount, ignoredCount, lastReceivedEpochSeconds, sourceId, sourceLabel, AccountCategoryGroup (+58 more)

### Community 144 - "Community 144"
Cohesion: 0.04
Nodes (46): 1. AISP registration in Italy (Banca d'Italia, art. 114-septies co. 2-bis TUB / D.Lgs. 11/2010), 2. Agent of a licensed AISP / "licence-as-a-service" / partner models, 3. eIDAS QWAC/QSealC certificates for direct PSD2 access, 4. Is an app that lets users access their OWN data an AIS? Technical-service-provider exclusion, on-device processing, 5. Screen scraping after the PSD2 RTS (Sept 2019), 6. PSD3 / PSR status (2026), 7. FiDA (Financial Data Access Regulation) status (2026), 8. CBI Globe and Italian bank API gateways — can individuals use them? (+38 more)

### Community 154 - "Community 154"
Cohesion: 0.10
Nodes (22): BannerTone, amber, danger, neutral, PaymentSheetTarget, SplitDetailView, Date, Decimal (+14 more)

### Community 159 - "Community 159"
Cohesion: 0.16
Nodes (12): ImportApplierTests, MockSyncCoordinator, Data, Date, Decimal, ImportBackupStorage, ModelContainer, Set (+4 more)

### Community 164 - "Community 164"
Cohesion: 0.14
Nodes (43): Text, SectionLabel(), ImportFlowState, ImportAccountChoices(), ImportApplyFooter(), ImportApplyingOverlay(), ImportCountItem, ImportCountRow() (+35 more)

### Community 165 - ".invalidateAll"
Cohesion: 0.29
Nodes (6): Caption, Instagram, Musica, Post 1 — Carosello «Ogni conto al suo posto» (v2), Slide (ordine di pubblicazione), TikTok

### Community 170 - "Community 170"
Cohesion: 0.07
Nodes (27): ImportSplitsS88cTests, NoopSync, Calendar, ImportFile, Int, Set, SplitSnapshot, String (+19 more)

### Community 180 - "Community 180"
Cohesion: 0.14
Nodes (14): ImportApplier, ImportLocalization, Bundle, Date, Duration, ImportAppSnapshot, ImportBackupStorage, ImportFile (+6 more)

### Community 181 - "ModelConfiguration"
Cohesion: 0.11
Nodes (19): ImportStoreActor, Account, Budget, Goal, ImportAccountSnapshot, ImportBudgetSnapshot, ImportCategorySnapshot, ImportGoalSnapshot (+11 more)

### Community 182 - "FloatingTabBar"
Cohesion: 0.08
Nodes (40): accountName(), amountValue(), kind(), BigDecimal, Boolean, List, MovementKind, String (+32 more)

### Community 183 - ".init"
Cohesion: 0.24
Nodes (3): Failure, String, VaultCryptoVectorsTest

### Community 184 - "7. Audit Qualità (Score: 7.2 / 10)"
Cohesion: 0.15
Nodes (12): 0. Indice, 10. Sync, 11. Android (parità), 12. i18n (7 lingue: it, en, de, es, fr, ja, zh-Hans), 13. Sicurezza (OWASP mobile, integrità dati), 15. Task (dopo Sentiero, ramo separato `feature-split`), 1. Obiettivo, 5. Stati e transizioni (+4 more)

### Community 185 - ".init"
Cohesion: 0.08
Nodes (24): Progetto SOCIAL (avviato 2026-11-17), S-10 [x] (2026-11-16: Commissione S-10, nessun difetto bloccante; 92 unit verdi; UI 42/45 nel run completo, i 3 falliti rilanciati singolarmente verdi; 2 voti 9 per commento obsoleto e sentence() lunga, corretti in 1748ef5 senza nuova valutazione) Verifica finale + Commissione Suprema, S-14 [x] Statistiche: confronto mese su mese — rimosso su richiesta di Matteo 2026-11-16, S-15 [x] Diagnosticare due test UI che non trovano il movimento appena salvato, S-38 [x] Commissione — pacchetto A (Codex): virtuali che ignorano filtri avanzati, date filtro personalizzato non salvate, conferma per «Salta mese/Termina…», «•••• €» fisso, detector ricalcolato a ogni render, set di ID regole in `movementList`, force-unwrap (RecurrenceControls:69, RecurringSeriesDetector:58-66), `RecurringMaterializer` duplica `snapshot`, tipo/selected ridondanti in `typeChips`., S-39 [x] Commissione — traduzioni (redattore): ~40 stringhe visibili in italiano in tutte le lingue (Settings, notifiche, Login/SignUp, AuditLog, Budget, filtri…), frasi composte a pezzi, chiavi doppie «Fine»/«Tipo». Poi approvazione Matteo., S-40 [x] Commissione — font fissi (Codex): ~200 `.font(.system(size:))` → token `DS.Typo.*` (Dynamic Type), `SectionLabel` incluso., S-41 [x] Home — spesa fissa singola nel mese di competenza (Matteo, 2026-11-20) (+16 more)

### Community 186 - "Color"
Cohesion: 0.13
Nodes (43): BudgetStatus(), Card(), CategoryIconBox(), CompactSplitRowBar(), dashedBorder(), defaultMinSize18(), DemoBanner(), EmptyState() (+35 more)

### Community 188 - "Schema"
Cohesion: 0.11
Nodes (16): EntitlementRepository, AccessState, Activity, Boolean, FullAccessReason, Job, List, LocalTrialAnchor (+8 more)

### Community 189 - "Action"
Cohesion: 0.14
Nodes (20): String, RecurrenceConfirmationUiTest, ActionRow(), frequencyLabel(), HabitsPage(), android, androidx, Boolean (+12 more)

### Community 190 - "FontRegistrationTests"
Cohesion: 0.19
Nodes (19): Hasher, FilteredCache, ListCache, OverdueCardBorderShape, OverduePlannedCardBackground, OverduePlannedHeader, OverduePlannedMovements, OverduePlannedRow (+11 more)

### Community 191 - "SupabaseManager"
Cohesion: 0.42
Nodes (8): cacheHeader(), fetch(), handle(), json(), secure(), SECURITY, subscribe(), UTM

### Community 192 - "ShareSheet"
Cohesion: 0.06
Nodes (50): Bundle, QuickAddActivity, QuickAddCard(), AccountSaveRequest, AddAccountForm(), BigDecimal, Boolean, List (+42 more)

### Community 193 - "MaterializationError"
Cohesion: 0.20
Nodes (9): Boolean, Int, JsonElement, JsonObject, Long, String, SyncFormatException, SyncMapper (+1 more)

### Community 194 - "LoginView"
Cohesion: 0.22
Nodes (8): attribution, button, campaign, fields, form, localPreview, msg, status

### Community 195 - "make"
Cohesion: 0.07
Nodes (29): 0. Richieste di Matteo (testo vincolante), 1. Sintesi e fattibilità, 2.1 Autorizzazione (primo passo della sessione), 2.2 File, 2.3 Decisioni tecniche (motivate), 2.4 Forma del tipo puro (indicativa, Codex può adattare i nomi), 2.5 Casi limite, 2.6 Localizzazione (chiave = testo italiano, come da convenzione; aggiungere in tutti e 7 i `.lproj`, incluso `it`) (+21 more)

### Community 196 - "HapticStyle"
Cohesion: 0.08
Nodes (18): ImportMode, ImportAppSnapshot, ImportEntityCounts, ImportPlan, Boolean, Int, ImportSplitsS88cTest, Boolean (+10 more)

### Community 197 - ".invalidateAll"
Cohesion: 0.22
Nodes (10): ImportAccountSnapshot, ImportTransactionSnapshot, ImportPlannerTest, BigDecimal, ImportAppSnapshot, ImportFile, ImportOptions, Instant (+2 more)

### Community 198 - "RecurringRule"
Cohesion: 0.18
Nodes (10): Calcolo settimanale, Colonne dal 25/11/2026, Decisione sui format, Diario delle metriche social, Engagement rate, Post 1 · Instagram, Post 1 · TikTok, Post 2 · Instagram (+2 more)

### Community 199 - ".capture"
Cohesion: 0.11
Nodes (21): AccountDeletionFlow, AccountDeletionOutcome, completed, revocationFailedNeedsChoice, AccountProviderFormatter, AppleRevocationClient, AppleRevocationClientError, httpError (+13 more)

### Community 201 - "TransactionsAdvancedFilterSheet"
Cohesion: 0.26
Nodes (14): CGContext, CGPoint, CGRect, string, NumberFormatter, PDFReportGenerator, PDFTxSnapshot, CGFloat (+6 more)

### Community 202 - "DaysRemainingPluralTests.swift"
Cohesion: 0.23
Nodes (10): account_values(), checked(), Cloud, Devices, free_emulator_port(), main(), ProbeError, run_probe() (+2 more)

### Community 204 - "MemorySyncState"
Cohesion: 0.18
Nodes (7): Char, Int, List, String, RecoveryKeyInputFormatter, RecoveryKeyInputFormatterTest, TextFieldValue

### Community 205 - ".dao"
Cohesion: 0.23
Nodes (11): AddBudgetView, BudgetHistorySheet, BudgetRow, Account, Budget, Date, Decimal, Set (+3 more)

### Community 206 - ".materializeDue"
Cohesion: 0.12
Nodes (17): 10.3 Task, S-50a · Server finto e test del server finto (≈ 1 h), S-50b · Nucleo crittografico iOS + vettori (≈ 2 h), S-50c · Nucleo crittografico Android + vettori (≈ 1,5 h), S-50d · iOS: trasporto `SyncRemote` senza cambiare comportamento (≈ 2 h) → poi COLLAUDO BLOCCO 1, S-50e · iOS: vault, Keychain, server `mt_e2e`, gate (≈ 2 h), S-50f · Android: `VaultApi`, decoratore, Keystore, gate (≈ 2 h), S-50g · Interoperabilità delle righe iOS↔Android (≈ 1 h) (+9 more)

### Community 207 - "ProgrammedRuleCard"
Cohesion: 0.08
Nodes (17): E2EKeyStoreInstrumentedTest, E2EProtectionUiTest, Boolean, Int, Long, Set, String, E2EKeyStore (+9 more)

### Community 208 - ".build"
Cohesion: 0.08
Nodes (25): 0. Indice, 10. Impatti per modulo, 11.1 Unitari (iOS `ImportPlannerTests`, `ImportReaderTests`, `BackupExportTests`; Android equivalenti), 11.2 UI (XCUITest / Compose), 11.3 Sync, 11.4 Stress test (skill `stress-test`: dati e sync), 11. Test, 12. Task (ramo `feature-import` da `main`) (+17 more)

### Community 209 - "FilterChip"
Cohesion: 0.15
Nodes (11): ApiException, FakeVaultSupabase, Boolean, ByteArray, E2EMigrationMarker, Int, JsonObject, List (+3 more)

### Community 210 - "S-44 · Sicurezza dei dati — verifica sul codice (2026-11-24)"
Cohesion: 0.33
Nodes (5): Android, Cloud (Supabase, comune a iOS e Android), iOS, Lacune e decisione, S-44 · Sicurezza dei dati — verifica sul codice (2026-11-24)

### Community 211 - "AuditLogView"
Cohesion: 0.18
Nodes (17): Absent, clearDeadVaultKeys(), E2ERowLookup, e2eStateChanged(), generation(), Boolean, Int, JsonObject (+9 more)

### Community 212 - "RecurringSeriesDetailView"
Cohesion: 0.20
Nodes (7): RelayHintPolicy, RelayHintStore, Date, Int, String, TimeInterval, UserDefaults

### Community 213 - "7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)"
Cohesion: 0.15
Nodes (12): 1.1 In 12 righe, 1.2 Cosa fa, 1.3 Cosa NON fa (v1), 1. Sintesi e perimetro, 2.1 Confronto (verificato sul web il 2026-11-24; dove la fonte è di terzi è scritto), 2.2 Raccomandazione, 2.3 Uscita dal fornitore (lock-in), 2. Scelta del fornitore (+4 more)

### Community 214 - "8. Roadmap"
Cohesion: 0.17
Nodes (11): 0. Sintesi, 10.1 Regole comuni a tutti i task (R1–R10) — valgono come parte di ogni prompt, 10.2 Ordine e dipendenze, 10. Piano di lavoro, 2. Cosa si cifra, 4.1 Dove sta la DEK sul dispositivo, 4.2 Casi di vita, 4. Custodia delle chiavi (+3 more)

### Community 215 - "Scope"
Cohesion: 0.11
Nodes (18): 10. Cosa fare, in ordine, 11. Fonti, 1. Sintesi in dieci righe, 2. Chi paga chi (il flusso dei soldi), 3. Perché serve un abbonamento: il problema dei costi, 4. Cosa sappiamo e cosa NO su Enable Banking, 5. Il modello scelto (decisione di Matteo, 2026-11-25), 6. Tabelle con `c` variabile (+10 more)

### Community 216 - "FormatterCache"
Cohesion: 0.18
Nodes (18): byCategory, CategoryAmount, FixedTotals, ForecastAdjustment, MonthlyTrendPoint, MonthStatisticsSummary, SplitConsumers, Budget (+10 more)

### Community 217 - "DaysRemainingPluralTests.swift"
Cohesion: 0.18
Nodes (7): E2EMigrationMarker, E2EGateTest, ByteArray, E2EGate, JsonObject, String, CoroutineContext

### Community 219 - "SupabaseConfig.swift"
Cohesion: 0.06
Nodes (44): CodingKey, CodingKeys, accounts, budgets, categories, goals, recurringRules, splitPayments (+36 more)

### Community 220 - "3. Architettura tecnica"
Cohesion: 0.18
Nodes (11): 3.1 Componenti, 3.2 Segreti (mai nell'app, mai nel repository, mai nei log), 3.3 Interfaccia interna `BankProvider`, 3.4.1 Azioni, 3.4.2 Sigilli (`session_token`, `account_token`), 3.4.3 Errori (HTTP + `{"error":"<codice>"}`, nient'altro), 3.4 Contratto v1 tra app e funzione (unico, uguale per iOS e Android), 3.5 Flusso di collegamento (con protezione tipo PKCE) (+3 more)

### Community 221 - "KeywordCategoryClassifier"
Cohesion: 0.25
Nodes (4): Device, E2ELifecycleTest, ErasureRemote, String

### Community 222 - "4. Modello dati"
Cohesion: 0.22
Nodes (9): 4.1 Principio, 4.2 Entità nuove, 4.3 Identificativi stabili e deduplica idempotente, 4.4 Riconciliazione con i movimenti manuali (soglie esatte), 4.5 Schema server (SQL completo, idempotente, additivo, reversibile), 4.6 Migrazioni locali (senza perdita di dati, retrocompatibili), 4.7 Codice puro aggiunto (Domain, solo file nuovi, motivati: logica testabile senza UI né rete, condivisa nei vettori), 4.8 Sincronizzazione delle entità nuove (+1 more)

### Community 223 - "7. Migrazione"
Cohesion: 0.22
Nodes (9): 7.1 Stati, 7.2 Modalità decisa a ogni operazione di sync — `E2EGate.resolve()`, 7.3 Attivazione (dispositivo A), 7.4 Disattivazione (dispositivo con DEK), 7.5 Prova che nessuna riga si perde (verifica), 7.6 Cambi di modalità e conflitti, 7.7 Rollback dell'attivazione (automatico dopo 2 verifiche fallite, o pulsante K44 finché lo stato è `migrating`), 7.8 «Ricomincia da questo dispositivo» (frase e chiave perse) (+1 more)

### Community 226 - "Option"
Cohesion: 0.13
Nodes (14): Backoff, ChangeWatcher, Idle, Int, Map, Offline, Syncing, SyncStatus (+6 more)

### Community 303 - "8. Roadmap"
Cohesion: 0.17
Nodes (12): «2.0 COCI» è la versione di lavoro (decisione di Matteo, 2026-12-03), Chi riesegue i test nel collaudo (decisione di Matteo, 2026-11-29), Commissione Suprema (controllo qualità pre-checkpoint), Graphify, graphify, Lancio rimandato: archivio pubblicazione (decisione di Matteo, 2026-12-03), Lavoro in parallelo: reparti separati e «riunione» (decisione di Matteo, 2026-11-29), Progetto SOCIAL (+4 more)

### Community 304 - "Decimal"
Cohesion: 0.09
Nodes (24): DynamicOptionsProvider, AccountOptionsProvider, AddExpenseIntent, AddIncomeIntent, BalanceReportSnippet, CategoryOptionsProvider, CheckBalanceIntent, IncomeCategoryOptionsProvider (+16 more)

### Community 307 - "PIANO DEI LAVORI"
Cohesion: 0.14
Nodes (14): Richieste di Matteo · 2026-11-24 sera, 🚀 ROADMAP DI LANCIO (Matteo 2026-11-30), S-52 · Movimenti scollegati dal conto sull'account vero (incidente 2026-11-26, PRIMA di S-50 e S-70), S-53 · Attivazione Protezione avanzata fallisce sul Supabase vero (prova S-50 di Matteo, 2026-11-27, PRIMA di S-70), S-54 [x] (2026-11-27 18:26, collaudo ok con 1 correzione del collaudatore: `MovementsScreen.kt:252` Android riordinava i pianificati con `sortedByDescending { it.date }` scavalcando `sortedForDisplay`; tolto. Saldi/totali indipendenti dall'ordine; query `localtime` coerente col fuso di sistema e comunque riordinata in UI) Ordine dei movimenti uniforme (giorno di calendario DESC, poi createdAt DESC), S-55 [x] (2026-11-27 18:26, collaudo ok: nessun campo segreto rimasto senza occhio, Auth/ solo UI, 7 lingue; screenshot «dark» E2E chiari anche nella barra di stato → il test non applica lo scuro, non è un bug della sheet; resta prova su telefono) Occhio mostra/nascondi su tutti i campi nascosti (iOS e Android), S-56 [x] (2026-11-27 18:26, collaudo ok: solo campi chiave, 32 caratteri = formato RecoveryKey, parse invariato; iOS 211/211 + XCTest verdi, Android 343/343 + lint verdi) Formattatore chiave di recupero (trattini ogni 4 caratteri), S-70 · Doppio tap con categorie + simulazione «E se…?» (idee di Matteo, 2026-11-26) (+6 more)

### Community 309 - "README.md"
Cohesion: 0.31
Nodes (4): AppleCredentialStatePolicy, String, AppleIdentityOwnershipTests, AppleCredentialStatePolicyTests

### Community 310 - ".centsSurviveSwiftDataAndDTOJSON"
Cohesion: 0.83
Nodes (3): gradlew script, die(), warn()

### Community 311 - "README.md"
Cohesion: 0.13
Nodes (8): Calendario social Bucktrail · v2 (23/11/2026), Mappa vecchi post → nuovi, Note di verifica, Nuovo elenco, Guida alle schermate di Bucktrail, Master social Bucktrail, Cosa raccogliere, Schermate dell’app

### Community 312 - "7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)"
Cohesion: 0.07
Nodes (9): BucktrailDao, Boolean, com, Flow, List, Long, String, AccountOrderConfigEntity (+1 more)

### Community 313 - "build.py"
Cohesion: 0.35
Nodes (11): calculation(), editorial(), inset(), laptop(), left(), phone(), right_phone(), save() (+3 more)

### Community 314 - "FormatterCache"
Cohesion: 0.12
Nodes (7): ExportFilesUiTest, Int, String, LedgerCrudUiTest, RefinementMenusUiTest, captureStressScreen(), String

### Community 315 - ".resolve"
Cohesion: 0.18
Nodes (10): E2EServerTests, E2EURLProtocol, Fixture, State, Data, Int, String, SupabaseClient (+2 more)

### Community 316 - "README.md"
Cohesion: 0.40
Nodes (4): Account, sync e prove senza toccare il cloud, Bucktrail per Android, Prova release Android minificata (R8, S-50w / S-50z), Prova S-51b su Supabase reale

### Community 317 - "ProgrammedRuleCard"
Cohesion: 0.17
Nodes (14): Any, List, LocalDate, Long, Map, String, ZoneId, migrate() (+6 more)

### Community 318 - "build.gradle.kts"
Cohesion: 0.83
Nodes (3): iosSupabase(), String, supabaseValue()

### Community 319 - "script.js"
Cohesion: 0.50
Nodes (3): bento, shots, steps

### Community 322 - "ModelConfiguration"
Cohesion: 0.25
Nodes (13): android, Boolean, Int, List, LocalDate, Set, String, Unit (+5 more)

### Community 323 - "Proposte in ordine"
Cohesion: 0.11
Nodes (18): Calendario social Bucktrail, Consegna prima serie, Consegna seconda serie, Gate · dom 06/12, Già pubblicati, Mappa di copertura, Orari di partenza · Europe/Rome, Post-10 · Sequenza approvata (+10 more)

### Community 324 - "Decimal"
Cohesion: 0.25
Nodes (8): 3.1 Primitive (decisioni), 3.2 Gerarchia delle chiavi, 3.3 Formato dell'involucro (identico per payload e chiavi avvolte), 3.4 AAD (dati associati, in UTF-8, tutto minuscolo), 3.5 Contenuto in chiaro del payload, 3.6 Riga `mt_e2e` (una per utente), 3.7 Vettori di test condivisi, 3. Crittografia

### Community 325 - "Direttive social Bucktrail"
Cohesion: 0.12
Nodes (12): OldClientTest, FakeSupabase, Boolean, Collection, Int, JsonObject, List, Long (+4 more)

### Community 326 - ".rule"
Cohesion: 0.10
Nodes (8): LastLoginMethodStorage, LoginMethod, MemoryLastLoginMethodStore, SharedPrefsLastLoginMethodStore, Activity, SocialSignInCoordinator, String, SocialAuthAndroidTest

### Community 327 - "AddAccountView"
Cohesion: 0.05
Nodes (42): HomeHeroCreditsUiTest, Boolean, ImportScreenUiTest, LayoutRegressionTest, ImportApplyResult, FitText(), Float, BalanceTrail (+34 more)

### Community 328 - "11. Piano di lavoro"
Cohesion: 0.29
Nodes (7): 11.1 Regole comuni (R1–R12) — fanno parte di ogni prompt, 11.2 Ordine e dipendenze, 11.4 Passi di Matteo (3 in tutto, istruzioni complete AGENTS §6.13), 11. Piano di lavoro, S-60r · [?] Matteo · Banco di prova tecnico + prova guidata in sandbox (dopo S-60m, ~40 minuti, una sola seduta), S-60t · [?] Matteo · Verifiche commerciali e legali (si può fare SUBITO, in parallelo; ~30 minuti + attese), S-60u · [?] Matteo · Produzione e dichiarazioni (dopo S-60q, S-60s, S-60t; ~30 minuti)

### Community 329 - "ShareSheet"
Cohesion: 0.11
Nodes (17): E2EMigrator, GenerationGuardedRemote, Data, E2EKeyStore, E2EMigrationMarker, Int, Row, Set (+9 more)

### Community 330 - "AccountBalanceCache"
Cohesion: 0.29
Nodes (8): Fixture, ModelContainer, ModelContext, Set, SyncService, UserDefaults, UUID, SyncLostTransactionTests

### Community 331 - "SyncStatus"
Cohesion: 0.13
Nodes (16): BalanceTrail, Entry, Any, BigDecimal, Boolean, Instant, List, ZoneId (+8 more)

### Community 332 - "Option"
Cohesion: 0.18
Nodes (11): 6.10 Istruzioni per Matteo — passo S-50q.1, 6.1 Perché una modifica SQL è inevitabile (e perché è sicura), 6.2 Lo script (da incollare UNA volta; rieseguirlo non fa danni), 6.3 Istruzioni per Matteo (AGENTS.md §6.13) — passo S-50n, 6.4 Script di ritorno (SOLO se Matteo lo chiede; cancella i dati cifrati di chi ha attivato la protezione), 6.5 Cosa vede un client vecchio, 6.6 Server finto (`03_CODICE/bucktrail-android/scripts/fake-supabase.py`) — estensioni richieste, 6.7 S-50q · Guardia atomica sul vault (secondo script, dopo il §6.2) (+3 more)

### Community 333 - ".centsSurviveSwiftDataAndDTOJSON"
Cohesion: 0.10
Nodes (12): AuthManager, Boolean, StateFlow, String, T, AuthManagerTest, kotlinx, List (+4 more)

### Community 334 - "7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)"
Cohesion: 0.21
Nodes (7): BankAntiDuplicateTests, BankInboxStore, BankProfile, Int, Int64, ModelContainer, String

### Community 335 - "FormatterCache"
Cohesion: 0.13
Nodes (7): AppPrefs, Boolean, Flow, Int, List, String, PrefsState

### Community 336 - "HttpSupabaseApiTest"
Cohesion: 0.18
Nodes (17): ExactJsonValue, List, Long, Map, ImportAccountSnapshot, ImportBudgetSnapshot, ImportCategorySnapshot, ImportGoalSnapshot (+9 more)

### Community 337 - "Row"
Cohesion: 0.19
Nodes (29): E2EBackend, applyGateEffects(), clearE2ESession(), continueWithoutE2EProtection(), downloadE2E(), e2eRemote(), initialE2ESync(), makeMigrator() (+21 more)

### Community 338 - "FakeLocalStore"
Cohesion: 0.10
Nodes (11): VaultSupabaseApiTest, SyncAccountLinkHttpTest, Int, SyncEngineTest, account(), FakeLocalStore, tx(), Int (+3 more)

### Community 339 - "Statistics"
Cohesion: 0.22
Nodes (11): CategoryStat, BigDecimal, Int, List, Map, SplitIndex, YearMonth, ZoneId (+3 more)

### Community 340 - "NotificationScheduler"
Cohesion: 0.30
Nodes (7): Instant, Int, List, LocalDate, Long, RecurrenceCalculator, RuleSnapshot

### Community 341 - "RecurrenceEditorSheet"
Cohesion: 0.16
Nodes (11): Account, Int, ModelContext, UUID, AccountUsageCountTests, AccountUsageOrderTests, ProjectionMonthTests, Calendar (+3 more)

### Community 342 - "RecurringRuleEntity"
Cohesion: 0.22
Nodes (10): Fixture, Account, ModelContainer, ModelContext, Set, SyncBaseline, SyncService, UserDefaults (+2 more)

### Community 343 - "AuthManager.kt"
Cohesion: 0.16
Nodes (6): BucktrailApplication, Boolean, kotlinx, String, Unit, Application

### Community 344 - "NotificationRules"
Cohesion: 0.09
Nodes (31): NotSignedInException, AuthGateway, Decoded, DeletionGuard, Done, Failed, Boolean, Collection (+23 more)

### Community 345 - "QuickAdd.kt"
Cohesion: 0.22
Nodes (12): Add, Balance, BalanceLine, BalanceSummary, Draft, Home, Kind, List (+4 more)

### Community 346 - "Snapshot"
Cohesion: 0.27
Nodes (12): E2EGate, Boolean, Int, JsonObject, String, Locked, LockReason, Mode (+4 more)

### Community 347 - "categoryLabel"
Cohesion: 0.09
Nodes (22): CodingKeys, amount, archivedAt, createdAt, date, direction, expenseTransactionId, id (+14 more)

### Community 348 - "Content"
Cohesion: 0.11
Nodes (30): AddCategoryForm(), CategoryManagementSheet(), CategoryPickerSheet(), CategoryRowItem(), Boolean, List, Modifier, String (+22 more)

### Community 349 - "10. Piano di prova"
Cohesion: 0.33
Nodes (6): 10.1 Principi, 10.2 Strumenti, 10.3 Test, 10.4 Sandbox vera e banca vera (mai senza Matteo), 10.5 Comandi, 10. Piano di prova

### Community 350 - "RecurringMaterializerTests"
Cohesion: 0.09
Nodes (17): E2ELifecycleTests, LifecycleFixture, E2EMigrator, Int, ModelContainer, ModelContext, String, SyncService (+9 more)

### Community 351 - "12. Rischi, costi, decisioni"
Cohesion: 0.33
Nodes (6): 12.1 Rischi residui, 12.2 Costi, 12.3 Decisioni (riportate in `.cantiere/DECISIONI.md`), 12.4 Stima, 12.5 Cosa NON fare, 12. Rischi, costi, decisioni

### Community 352 - "Budgeting"
Cohesion: 0.13
Nodes (14): BudgetAlert, BigDecimal, Boolean, Instant, Int, List, RuleSnapshot, SplitIndex (+6 more)

### Community 353 - "QuickAddTest"
Cohesion: 0.16
Nodes (4): Boolean, Long, String, QuickAddTest

### Community 354 - ".rule"
Cohesion: 0.19
Nodes (11): Device, E2EDeadVaultKeyTests, E2EMigrationMarker, E2EMigrator, InMemoryRemote, ModelContainer, ModelContext, SyncService (+3 more)

### Community 355 - "SyncMapperTest"
Cohesion: 0.14
Nodes (11): ImportFlowModel, ImportApplier, ImportAppSnapshot, ImportFile, ImportMode, ImportOptions, ImportPlan, ImportUndoPreview (+3 more)

### Community 356 - "String"
Cohesion: 0.33
Nodes (8): Failed, Invalid, Boolean, Context, String, Outcome, QuickAddOps, Saved

### Community 357 - "StatisticsScreen"
Cohesion: 0.19
Nodes (14): BankAccountEvidence, BankAccountIdentity, BankAccountLink, BankAccountMatch, BankAccountMatchState, BankIdentifier, BankIdentifierKind, BankTransferAccountMatch (+6 more)

### Community 358 - "AccountEditingTest"
Cohesion: 0.15
Nodes (4): AccountEditingTest, CategoryEditingTest, String, SwipeRulesTest

### Community 359 - "NotificationRulesTest"
Cohesion: 0.21
Nodes (4): Boolean, Int, String, NotificationRulesTest

### Community 360 - "HttpHostileServerTest"
Cohesion: 0.07
Nodes (34): Fixture, HttpSupabaseApiGoldenTest, Int, String, LoopbackServer, Request, FakeServer, String (+26 more)

### Community 361 - "TransactionData"
Cohesion: 0.21
Nodes (10): ImportReader, BigDecimal, ByteArray, Char, ImportFile, ImportTransactionSnapshot, List, Set (+2 more)

### Community 362 - "SupabaseManager"
Cohesion: 0.06
Nodes (39): Error, SocialAuthError, accountBanned, appleAccountMissing, cancelled, generic, invalidCredentials, missingAuthorizationCode (+31 more)

### Community 363 - "4. Schermata per schermata"
Cohesion: 0.12
Nodes (16): 4.0 Struttura app e navigazione (`ContentView`, `MoneyTrackerApp`), 4.10 Auth (`Auth/LoginView.swift`, `SignUpView.swift`), 4.11 Audit log (`V/AuditLogView.swift`), 4.12 Modalità demo e dati demo (`Debug/DemoDataSeeder.swift`), 4.13 Notifiche e permessi — vedi §5.5. Banner sync/demo — vedi §1.4., 4.1 Home (`V/DashboardView.swift`), 4.2 Movimenti (`V/TransactionsView.swift` + `TransactionsTypeChips/SecondaryChips/SearchField/AdvancedFilterSheet`), 4.3 Aggiungi / modifica movimento (`V/AddTransactionView.swift`) (+8 more)

### Community 364 - "AccountEditing"
Cohesion: 0.24
Nodes (10): AccountEditing, Adjust, BalanceChange, BigDecimal, Boolean, List, String, T (+2 more)

### Community 365 - "7. Interfaccia"
Cohesion: 0.33
Nodes (6): 7.1 Dove (design «Sentiero», stessi componenti delle righe vicine), 7.2 Schermate e flusso passo passo, 7.3 Stati (ogni stato ha una schermata o una riga; nessun dialogo bloccante), 7.4 Testi (chiavi `bank_*` identiche su iOS e Android, come `e2e_*` di S-50; in iOS anche in `it.lproj`), 7.5 Verifica visiva senza l'ok di Matteo (libertà data da Matteo), 7. Interfaccia

### Community 366 - "TransactionEntity"
Cohesion: 0.33
Nodes (6): 8.1 Modello di minaccia, 8.2 Cosa si conserva e per quanto, 8.3 Cancellazione, 8.4 Testi per il sito (da inserire in S-60v; l'approvazione dei testi del sito resta di Matteo, AGENTS §6.6), 8.5 Store, 8. Sicurezza e privacy

### Community 367 - ".build"
Cohesion: 0.19
Nodes (12): CsvExport, Any, Appendable, Int, List, Map, SplitIndex, String (+4 more)

### Community 368 - "9. Setup e Installazione"
Cohesion: 0.14
Nodes (24): MigrationStage, Double, Account, Budget, decimalFromLegacyDouble(), DecimalMigrationBuffer, Goal, MoneyTrackerMigrationPlan (+16 more)

### Community 369 - "HomeScreen"
Cohesion: 0.05
Nodes (37): 1. Android NotificationListenerService (notifiche di banca e pagamenti) e lettura SMS, 2. iOS: notifiche di altre app, automazione «Transazione» di Comandi, trigger SMS, App Intents, 3. Apple FinanceKit, 4. Google Wallet: API dei dati di transazione per app di terzi, 5. Export dalle banche italiane, estratti conto via email, parsing delle email (Gmail API), 6. API o webhook personali di Revolut, N26, Wise, PayPal e Trade Republic, 7. OCR di screenshot, Live Text, foglio di condivisione, altre vie creative, Alternative non-PSD2 per importare i movimenti bancari (iOS + Android, sviluppatore singolo in Italia, stato 2026) (+29 more)

### Community 370 - ".ledger"
Cohesion: 0.06
Nodes (37): AdvancedProtectionView, E2EAction, E2EMessage, E2EProgress, E2ESettingsRow, E2ESheet, Sheet, activate (+29 more)

### Community 371 - "SchemaMigration.swift"
Cohesion: 0.05
Nodes (38): 0. Indice, 10. Fonti, 1. Sintesi e consiglio, 2.1 Sei tipi di onboarding: «spingere» o «tirare» l'aiuto, 2.2 Le cifre su completamento e abbandono, 2.3 Cosa fanno le app di finanza e produttività fatte bene, 2.4 Come si costruisce: iPhone (SwiftUI), 2.5 Come si costruisce: Android (Compose) (+30 more)

### Community 372 - "MoneyTrackerApp.swift"
Cohesion: 0.33
Nodes (7): ImportAppliedCounts, ImportApplyResult, ImportUndoPreview, ImportUndoResult, ImportJournal, ImportMode, Int

### Community 373 - "ScriptedApi"
Cohesion: 0.16
Nodes (17): Action, Changes, Delete, Edit, BigDecimal, Instant, List, RecurrenceCalculator (+9 more)

### Community 374 - "PianificaView"
Cohesion: 0.15
Nodes (12): Aggiunte dal capocantiere (servono solo per vendere; Matteo può rimetterle fra i lavori), ARCHIVIO PUBBLICAZIONE — congelato il 2026-12-03 15:59, BANCA · modello economico — cosa resta a te (tutto spiegato in `.cantiere/banca-modello-economico.md`, copia su Drive `02_RISORSE/lavorate/banca-modello-economico-2026-11-25.md`), BANCA · S-60t — tre verifiche prima del collegamento bancario (si può fare quando vuoi, non blocca il lavoro dell'IA), Collegamento bancario diretto (S-60) — aggiunto dal capocantiere, LANCIO · prima di tutto (2026-12-03), S-89 · Login Apple/Google (codice già in main, spento in Release), S-91 · Tour nuovo della demo (+4 more)

### Community 376 - "H"
Cohesion: 0.11
Nodes (18): decode_jwt_payload(), e2e_error(), e2e_state(), eq_filter(), FakeServer, H, has_rows(), known_kinds() (+10 more)

### Community 377 - "6. Coerenza con S-50"
Cohesion: 0.40
Nodes (5): 6.1 Decisione, 6.2 Dove stanno i segreti e cosa vede chi, 6.3 Più dispositivi con Protezione avanzata, 6.4 Cosa si promette (e cosa no), 6. Coerenza con S-50

### Community 378 - "HomeAccountOrder"
Cohesion: 0.25
Nodes (11): Arr, decodeUtf8(), ExactJsonParser, Boolean, ByteArray, Int, String, Null (+3 more)

### Community 379 - "SessionStore"
Cohesion: 0.12
Nodes (9): SessionStore, KeystoreSessionStore, SecretKey, ErrorKind, fromJson(), Response, Session, E2ETestSession (+1 more)

### Community 380 - "StatisticsTest"
Cohesion: 0.18
Nodes (3): Boolean, String, StatisticsTest

### Community 381 - "3. Logica di dominio da portare identica"
Cohesion: 0.17
Nodes (12): 3.10 Ordinamenti, 3.11 Spese divise e crediti da recuperare (S-80n), 3.1 Importi e valuta (`Formatting/`), 3.2 Saldo (`AccountBalanceCache`), 3.3 «Saldo atteso» e curva (BalanceTrail, `D/BalanceTrail.swift`) — competenza mensile S-41, 3.4 Ricorrenze (serie virtuali, D-008/D-009) — `D/RecurrenceCalculator.swift`, `RecurringMaterializer`, `RecurringSeriesEditor`, 3.5 Budget (`PianificaView`, notifiche), 3.6 Obiettivi (+4 more)

### Community 382 - "11. Rischi e decisioni"
Cohesion: 0.40
Nodes (5): 11.1 Rischi residui, 11.2 Decisioni (riportate in `.cantiere/DECISIONI.md`), 11.3 Stima di tempo e quota, 11.4 Cosa NON fare, 11. Rischi e decisioni

### Community 383 - "Theme.kt"
Cohesion: 0.16
Nodes (14): AccountCategoryGroup, AccountGroupSortMode, AccountOrdering, AccountsDisplayMode, AccountsTabOrderState, decode(), HomeAccountSortMode, Int (+6 more)

### Community 384 - "5. Interfaccia"
Cohesion: 0.40
Nodes (5): 5.1 Dove e come (design «Sentiero»), 5.2 Schermate, 5.3 Testi (chiavi e 7 lingue), 5.4 D-014 (prima il mockup), 5. Interfaccia

### Community 385 - "SupabaseManager"
Cohesion: 0.50
Nodes (4): 8.1 Interruttore, 8.2 Percorsi esistenti toccati e come restano identici a interruttore spento, 8.3 File nuovi, 8. Compatibilità

### Community 386 - ".rule"
Cohesion: 0.18
Nodes (23): PrimaryButton(), AdvancedProtectionRow(), AdvancedProtectionSheet(), clearClipboardLater(), findActivity(), Activity, Boolean, Context (+15 more)

### Community 387 - "10. Piano di lavoro"
Cohesion: 0.08
Nodes (37): EditorException, AmbiguousAccountName, AttachmentsNotIncluded, CreateNew, DifferentAccount, DifferentCurrency, EmptyFile, EntityKind (+29 more)

### Community 388 - "1. Visione e Posizionamento"
Cohesion: 0.15
Nodes (7): AppleNativeUserStore, UserDefaults, SupabaseManager, Date, String, SupabaseClient, UUID

### Community 389 - "SfIcons"
Cohesion: 0.28
Nodes (6): Float, ImageVector, Map, Set, String, SfIcons

### Community 392 - "SyncStatus"
Cohesion: 0.36
Nodes (4): E2EProtectionRemovedUiTest, Boolean, Long, String

### Community 393 - "FontRegistrationTests.swift"
Cohesion: 0.06
Nodes (33): 1. Sintesi in 10 righe, 2. Tabella riassuntiva, 3. Note per banca, 4. Rischi trasversali, 5. Indicazioni utili per l'architetto, 6. Fonti, Affidabilità del trigger iOS 27, Apple Wallet e Google Wallet: canali strutturati ma fragili (+25 more)

### Community 394 - ".suggest"
Cohesion: 0.36
Nodes (5): List, Set, String, LastUsedCategory, Movement

### Community 395 - "e2e-vectors.py"
Cohesion: 0.27
Nodes (5): Amounts, BigDecimal, Boolean, Long, String

### Community 396 - ".authenticate"
Cohesion: 0.29
Nodes (6): Authenticator, Boolean, Context, FragmentActivity, Int, String

### Community 398 - ".tx"
Cohesion: 0.15
Nodes (18): E2EVerifier, Failure, count, duplicateID, fields, Field, bool, null (+10 more)

### Community 399 - "TrailView"
Cohesion: 0.11
Nodes (23): GenericInvalidQuote, InvalidQuoteForPerson, BigDecimal, Boolean, Instant, Int, List, SplitParticipantSnapshot (+15 more)

### Community 400 - "Calendario social Bucktrail · v2 (23/11/2026)"
Cohesion: 0.27
Nodes (3): E2EVectorsInstrumentedTest, Failure, String

### Community 401 - "ClassifierProvider"
Cohesion: 0.43
Nodes (4): ClassifierProvider, Context, KeywordCategoryClassifier, String

### Community 402 - "Categories"
Cohesion: 0.33
Nodes (5): Categories, Default, List, Set, String

### Community 403 - "ShortcutSetup"
Cohesion: 0.38
Nodes (3): Boolean, Context, ShortcutSetup

### Community 404 - "Parità Android ↔ iOS — inventario e checklist"
Cohesion: 0.29
Nodes (6): 2.1 Entità, 2.2 Proposta Room v3 (migrazione dal v2 attuale), 2. Modello dati (SwiftData SchemaV3 → Room), 6. Localizzazione (7 lingue: it, en, de, es, fr, ja, zh-Hans), 8. Ordine di costruzione consigliato (blocchi eseguibili uno alla volta), Parità Android ↔ iOS — inventario e checklist

### Community 405 - "5. Auth, sync, Intents, notifiche, export"
Cohesion: 0.29
Nodes (7): 5.1 Auth Supabase (`Auth/SupabaseManager.swift`, `SupabaseConfig.swift`), 5.2 Tabelle Supabase e DTO (`Sync/SyncService.swift`, snake_case, tutte con `user_id`), 5.3 Strategia di sync (`SyncService`), 5.4 Intents Apple → equivalenti Android (`Intents/AddExpenseIntent.swift`), 5.5 Notifiche (`Domain/NotificationManager.swift`, `NotificationScheduling`), 5.6 Export, 5. Auth, sync, Intents, notifiche, export

### Community 406 - "Collaudo Android — 2026-11-23"
Cohesion: 0.29
Nodes (6): Collaudo Android — 2026-11-23, Comandi e log, Difetti, Emulatore `Bucktrail_API_36` (modalità aereo, nessun account), Esito per blocco, Release e Supabase reale

### Community 407 - "Commissione Suprema 2026-11-24"
Cohesion: 0.29
Nodes (6): Commissione Suprema 2026-11-24, Correzioni, Giro 1 (prima delle correzioni), Giro 2 (dopo le correzioni), Per Matteo (non toccato: zone intoccabili o decisioni sue), Verifiche dopo le correzioni

### Community 408 - "make"
Cohesion: 0.24
Nodes (13): countsInMonth(), ForecastAdjustment, forecastWithCredits(), BigDecimal, Boolean, java, List, LocalDate (+5 more)

### Community 409 - "DaysRemainingPluralTests.swift"
Cohesion: 0.33
Nodes (8): Archived, Dp, Modifier, String, Open, Settled, SplitProgressBar(), SplitProgressBarStyle

### Community 410 - "Type.kt"
Cohesion: 0.35
Nodes (7): RecurringSeries, RecurringSeriesDetector, Date, Decimal, Int, String, Transaction

### Community 412 - "1. Token grafici"
Cohesion: 0.33
Nodes (6): 1.1 Colori (hex, light / dark) — `V/Theme.swift` `DS`, 1.2 Tipografia, 1.3 Spaziature e misure (`DS.Space`, `DS.Layout`), 1.4 Componenti riutilizzabili (Compose), 1.5 Icone (SF Symbols → Android), 1. Token grafici

### Community 413 - "Test grafico di parità Android ↔ iOS (B11 + collaudo visivo)"
Cohesion: 0.33
Nodes (5): Compito B11, Differenze residue (decise o di piattaforma), Esito per schermata, Secondo giro (2026-11-23, sera): flussi che erano scoperti, Test grafico di parità Android ↔ iOS (B11 + collaudo visivo)

### Community 414 - "Collaudo iOS 2026-11-24 (collaudatore, Claude Code · Sonnet)"
Cohesion: 0.33
Nodes (5): Collaudo iOS 2026-11-24 (collaudatore, Claude Code · Sonnet), Difetti piccoli, Esito, S-36 — rami vecchi (nessuna cancellazione; proposta), Suggerimenti

### Community 415 - "RecurrenceCalculator"
Cohesion: 0.32
Nodes (9): DeleteConfirmation, DeleteConfirmationBuilder, DeleteConfirmationDialog(), Boolean, List, Long, Resources, String (+1 more)

### Community 416 - "RecurringSeriesEditor"
Cohesion: 0.15
Nodes (10): Calendar, BalanceTrailTests, BalanceTrail, Calendar, Date, Decimal, Int, SplitLocalizationTests (+2 more)

### Community 417 - ".rule"
Cohesion: 0.17
Nodes (10): AccountsDisplayMode, AccountsTabOrderState, AccountsOrderSheet, RotatingAmountSortButton, Account, AccountCategoryGroup, Int, LocalizedStringKey (+2 more)

### Community 419 - "ExportsTest"
Cohesion: 0.32
Nodes (5): Index, String, Transaction, UUID, TransferPresentation

### Community 421 - "7. Checklist funzioni (F-xxx)"
Cohesion: 0.40
Nodes (5): 7. Checklist funzioni (F-xxx), Auth, sync, piattaforma, Dati e dominio, Fondamenta e design, Schermate

### Community 422 - "Stress test Android Bucktrail (2026-11-23)"
Cohesion: 0.40
Nodes (4): Esiti e correzioni, Non completato / rischi residui, Scenari superati senza difetti, Stress test Android Bucktrail (2026-11-23)

### Community 425 - "Sendable"
Cohesion: 0.17
Nodes (11): E2EProtectionRemovedTests, Fixture, E2EGate, E2EMigrationMarker, InMemoryRemote, ModelContainer, ModelContext, String (+3 more)

### Community 426 - "CategoryEntity"
Cohesion: 0.06
Nodes (32): BillingGateway, BillingLaunchResult, BillingProductInfo, BillingPurchaseRecord, BillingPurchaseState, BillingQueryResult, Activity, Boolean (+24 more)

### Community 430 - "RecurringOps.kt"
Cohesion: 0.15
Nodes (14): toData(), Balance, BigDecimal, List, LocalDate, ZoneId, AccountData, AccountType (+6 more)

### Community 431 - "Error"
Cohesion: 0.10
Nodes (34): ActionBanner(), ActionTile(), BottomActionsRow(), HeaderCard(), InfoBanner(), KpiTile(), android, Boolean (+26 more)

### Community 432 - "riassunto.mjs"
Cohesion: 0.19
Nodes (10): Darwin, InMemoryStoreCache, StorePersistedCache, TrustedClockState, FixedClockProvider, StoreKitIntegrationTests, StubServerTimeClient, TimeInterval (+2 more)

### Community 433 - "Mode"
Cohesion: 0.20
Nodes (11): SplitMathTests, SplitMix64, Calendar, Date, Decimal, Int, SplitResult, SplitSnapshot (+3 more)

### Community 434 - "AddGoalView"
Cohesion: 0.06
Nodes (18): ImportFlowModelTest, InMemoryImportStore, Boolean, ByteArray, CoroutineScope, File, ImportApplyError, ImportBackupStorage (+10 more)

### Community 435 - "AuditLogger"
Cohesion: 0.18
Nodes (17): AccountBanned, AlreadyExists, AuthErrors, AuthMessage, EmailNotConfirmed, Generic, GoogleNotConfigured, GoogleUnavailable (+9 more)

### Community 436 - "TxFilter"
Cohesion: 0.17
Nodes (12): BudgetAlert, MonthlyStartSummary, Bundle, Calendar, Date, Decimal, Int, Locale (+4 more)

### Community 437 - "Movement"
Cohesion: 0.34
Nodes (5): RuleState, Instant, Int, String, RecurringMaterializerTest

### Community 438 - "RecoveryKey"
Cohesion: 0.24
Nodes (6): AutomationSettingsUITests, Int, StaticString, String, UInt, XCUIElement

### Community 439 - "ApiException"
Cohesion: 0.10
Nodes (22): VaultRecord, Call, delete, deleteE2E, deleteVault, fetchIds, insertE2E, lookupE2E (+14 more)

### Community 440 - "esporta.py"
Cohesion: 0.22
Nodes (10): Boolean, JsonObject, Map, Result, String, UUID, Occurrence, occurrenceId() (+2 more)

### Community 441 - "FilterChip"
Cohesion: 0.09
Nodes (21): AddTransactionView, AddTxFocus, importo, nome, CategoryPickerView, Calendar, Date, Decimal (+13 more)

### Community 442 - "MovementRow"
Cohesion: 0.09
Nodes (32): AccountRecord, BackupExport, BudgetRecord, CategoryRecord, GoalRecord, JSONExportFile, RecurringRuleRecord, Account (+24 more)

### Community 443 - "TransactionsSecondaryChips"
Cohesion: 0.22
Nodes (9): Boolean, Collection, Int, Long, Map, Set, String, SyncBaseline (+1 more)

### Community 444 - "ProgrammedRuleCard"
Cohesion: 0.19
Nodes (8): Boolean, Flow, List, SplitIndex, String, LedgerState, Repository, Source

### Community 445 - "RecurringSeriesDetailView"
Cohesion: 0.26
Nodes (11): BankDraftConfirmationService, Account, BankDraftItem, Date, Decimal, ModelContext, ObjectIdentifier, Set (+3 more)

### Community 446 - "Date"
Cohesion: 0.26
Nodes (4): E2ECryptoTests, Data, Fixture, SymmetricKey

### Community 447 - ".format"
Cohesion: 0.16
Nodes (15): K, BudgetSortKey, defaultBudgets(), defaultGoals(), defaultMovements(), GoalSortKey, BigDecimal, Boolean (+7 more)

### Community 448 - "Fixture"
Cohesion: 0.24
Nodes (4): HttpHostileServerTest, Int, ServerSocket, Socket

### Community 449 - "Type.kt"
Cohesion: 0.23
Nodes (6): ImportSplitsS88bTests, Calendar, Data, ImportFile, String, UUID

### Community 450 - ".plan"
Cohesion: 0.33
Nodes (4): SplitFormUITests, Int, String, XCUIElement

### Community 451 - "AuditLogView"
Cohesion: 0.12
Nodes (17): AnyObject, AppleSignInCoordinating, AuthWelcomeView, LoginMethod, String, Void, GoogleSignInCoordinating, LastLoginMethodStore (+9 more)

### Community 452 - ".tx"
Cohesion: 0.08
Nodes (16): Combine, CommonCrypto, CryptoKit, LocalAuthentication, Secret, passphrase, recovery, CodingKeys (+8 more)

### Community 453 - ".resolve"
Cohesion: 0.12
Nodes (34): Row, BuyNowButton(), errorMessage(), android, Boolean, FullAccessReason, Modifier, PaywallContext (+26 more)

### Community 454 - "4. Modelli Dati"
Cohesion: 0.24
Nodes (8): ImportPlannerTests, Calendar, Data, Date, Decimal, ImportAppSnapshot, String, UUID

### Community 455 - "CodingKeys"
Cohesion: 0.24
Nodes (11): BigDecimal, Boolean, List, LocalDate, Occurrence, Set, String, YearMonth (+3 more)

### Community 456 - ".forceReset"
Cohesion: 0.14
Nodes (11): Failed, from(), ImportFlowModel, Boolean, ImportAccountMappingTarget, ImportJournal, ImportMode, Job (+3 more)

### Community 457 - ".build"
Cohesion: 0.11
Nodes (17): BucktrailDatabase, Snapshot, RoomLocalStore, IgnoredIds, Boolean, Int, List, Set (+9 more)

### Community 458 - ".loginAndBothPushAndPullUseOnlyOriginalPlainCalls"
Cohesion: 0.34
Nodes (9): Fixture, SplitRowLookupParityTests, Account, Date, Decimal, Int, ModelContainer, String (+1 more)

### Community 459 - "Selection"
Cohesion: 0.09
Nodes (27): Logger, E2EOperation, foreground, login, pull, push, refresh, runE2ESync() (+19 more)

### Community 460 - ".dateFormatter"
Cohesion: 0.17
Nodes (7): ClassifierTest, Boolean, LastUsedCategory, List, Long, Set, String

### Community 461 - ".dateFormatter"
Cohesion: 0.16
Nodes (11): AuthSafariSheet, Context, SFSafariViewController, StoreSafariSheet, Context, SFSafariViewController, ShareSheet, Any (+3 more)

### Community 462 - "SyncEngine.kt"
Cohesion: 0.09
Nodes (14): Int32, URL, SocialLogin, Locale, BankInboxStore, BankInboxViewModel, BankAccountLink, BankProfile (+6 more)

### Community 463 - "SupabaseConfig.swift"
Cohesion: 0.27
Nodes (4): AppLockState, AppLockStateTests, StubAuthenticator, UserDefaults

### Community 464 - "CodingKeys"
Cohesion: 0.09
Nodes (35): BudgetEntity, CategoryEntity, fromParticipants(), GoalEntity, Boolean, Int, List, Long (+27 more)

### Community 465 - "categoryLabel"
Cohesion: 0.18
Nodes (11): canonicalUuid(), UUID, JsonObject, List, String, VaultSupabaseApi, Boolean, Set (+3 more)

### Community 466 - ".isDuplicate"
Cohesion: 0.25
Nodes (7): Causa, Copertura S-51, Diagnosi · movimenti scollegati dal conto (account vero) · architetto 2026-11-27, Divieti (fino a riparazione verificata), Fatti misurati sulle due esportazioni, Riparazione (S-52a, dopo l'esito della query), Verifica server (Matteo, SQL Editor di Supabase, sola lettura)

### Community 468 - "AdvancedFilterSheet"
Cohesion: 0.11
Nodes (18): Step, a0, a1, a2, a3, a4, a5, a6 (+10 more)

### Community 469 - ".movement"
Cohesion: 0.35
Nodes (4): LastUsedCategoryTests, LastUsedCategory, Set, String

### Community 470 - "Failure"
Cohesion: 0.29
Nodes (10): BankAccountIdentifierKind, BankAccountDirectoryTests, Fixture, BankAccountLink, BankDraftItem, BankInboxStore, Int64, Set (+2 more)

### Community 472 - ".saveTransaction"
Cohesion: 0.08
Nodes (25): Conferma precedente di Siri, CONSEGNA — 2026-12-04 23:32 · verifiche estese S-80lock + passaggio completo a Codex (S-80hero + S-80lock), Installazione e collaudo, Installazione precedente, Installazione precedente e scheda a righe, Modifiche installate e collaudo, Modifiche installate e verifiche, Riferimento precedente · architettura della memoria (+17 more)

### Community 473 - "FilterChip"
Cohesion: 0.12
Nodes (16): E2EController, Protection, active, locked, off, pending, AnyCancellable, E2EGate (+8 more)

### Community 474 - "MovementRow"
Cohesion: 0.39
Nodes (5): LastUsedCategory, Movement, Date, Set, String

### Community 475 - "FormatterCache"
Cohesion: 0.11
Nodes (13): ImportCollaudoS71s4Test, InMemoryImportStore, Boolean, File, ImportApplier, ImportBackupStorage, InMemoryImportStore, Snapshot (+5 more)

### Community 476 - "TransactionsAdvancedFilterSheet"
Cohesion: 0.42
Nodes (4): Character, RecoveryKeyInputFormatter, Int, String

### Community 477 - "CodingKeys"
Cohesion: 0.16
Nodes (12): BankAccountCatalogSheet, BankAccountIdentifierKind, BankAccountLinkDetail, BankAccountLinkEditor, Account, BankAccountLink, Date, LocalizedStringKey (+4 more)

### Community 478 - "Scope"
Cohesion: 0.31
Nodes (6): RecurringMaterializer, Date, Int, ModelContext, RecurrenceCalculator, TimeZone

### Community 479 - "ios-strings-to-android.py"
Cohesion: 0.15
Nodes (16): FakeReminderCenter, Fixture, SplitFilterReminderTests, Calendar, Date, DateComponents, Int, ModelContainer (+8 more)

### Community 480 - "E2EOperation"
Cohesion: 0.18
Nodes (10): Cache (rischio dati vecchi), Commissione Suprema — checkpoint 2026-11-28, Correzioni fatte, Correzioni fatte, Rinvii, Secondo giro — 2026-11-28 12:05, Verifiche, Verifiche (+2 more)

### Community 481 - "SyncStatus"
Cohesion: 0.21
Nodes (13): AppleNotificationsDeps, DecodedAppleNotification, handleAppleNotification(), json(), verifySignedPayload(), AppleJwsOptions, b64urlToBuf(), OID_INTERMEDIATE (+5 more)

### Community 482 - "ExportsTest"
Cohesion: 0.20
Nodes (8): ImportFailure, L(), ImportApplyError, ImportApplyResult, ImportInvalidRow, ImportReadError, ImportWarning, String

### Community 483 - "MoneyTrackerApp.swift"
Cohesion: 0.09
Nodes (20): AppEntity, AppEnum, DisplayRepresentation, EntityQuery, AddMovementIntent, IntentCategoryChoice, IntentCategoryChoiceQuery, MovementKind (+12 more)

### Community 484 - "RecurringSeriesDetailView"
Cohesion: 0.13
Nodes (13): Bundle, MainActivity, acceptsAppUnlock(), AppLockGate(), fragmentActivity(), Boolean, Int, LockOverlay() (+5 more)

### Community 485 - "RecoveryKeyCard"
Cohesion: 0.27
Nodes (12): main(), makeDeps(), makeStoreDb(), runTest(), sha256Hex(), AppleTransactionClaims, EntitlementRow, GooglePurchaseInfo (+4 more)

### Community 486 - ".bothClientsDecodeAllVaultRows"
Cohesion: 0.08
Nodes (33): AccountSnapshot, AuditLogger, BudgetSnapshot, Entry, GoalSnapshot, RestoreError, alreadyExists, invalidAmount (+25 more)

### Community 487 - "DaysRemainingPluralTests.swift"
Cohesion: 0.13
Nodes (17): EntitlementStore, AccessState, FullAccessReason, MainActor, Never, PaywallContext, ServerGrantState, String (+9 more)

### Community 488 - "E2EMigratorGenerationTests.swift"
Cohesion: 0.21
Nodes (8): VerifiedGooglePurchase, Boolean, Int, Long, Map, String, ServerEntitlementsClient, ServerEntitlementsTest

### Community 489 - ".decode"
Cohesion: 0.15
Nodes (14): CategoryEditing, DeleteMessage, Boolean, Int, List, String, fold(), KeywordCategoryClassifier (+6 more)

### Community 490 - "OldClientURLProtocol"
Cohesion: 0.25
Nodes (6): BigDecimal, Boolean, List, SplitIndex, String, SplitHabitsConsumersTest

### Community 491 - "ObsoleteVaultFilterTest"
Cohesion: 0.22
Nodes (8): 1. Causa, 2. Scelta: merge a tre vie sugli ID con «base» persistita per tabella, 3. Alternative scartate, 4. Fuori ambito (rischi residui, da tracciare), 5. Test di regressione, 6. Decisione da registrare (la scrive Codex in `.cantiere/DECISIONI.md`), 7. Prompt per Codex (una sessione), Progetto S-51d — cancellazioni nella sync (iOS + Android)

### Community 492 - "FontRegistrationTests"
Cohesion: 0.26
Nodes (11): Activating, Disabling, String, Locked, Off, On, Protection, Reason (+3 more)

### Community 493 - "AuditLogView"
Cohesion: 0.09
Nodes (26): AccountClosing, AccountRecord, AdvancedProtectionLocked, AdvancedProtectionTransitionInProgress, BackupMissing, BackupWriteFailed, BudgetRecord, CategoryRecord (+18 more)

### Community 495 - "Date"
Cohesion: 0.25
Nodes (8): Fmt, BigDecimal, List, LocalDate, Locale, Resources, String, YearMonth

### Community 496 - "ProgrammedRuleCard"
Cohesion: 0.32
Nodes (3): String, XCUIDevice, WhatIfUITests

### Community 497 - ".testLiveSync"
Cohesion: 0.38
Nodes (4): Calendar, Date, Int, TransactionDisplayOrderTests

### Community 498 - "RecurringSeriesDetailView"
Cohesion: 0.36
Nodes (3): BalanceTest, Boolean, String

### Community 499 - "1. Modello di minaccia"
Cohesion: 0.50
Nodes (4): 1.1 Cosa protegge, 1.2 Da chi, 1.3 Cosa NON protegge (va detto all'utente e sul sito), 1. Modello di minaccia

### Community 500 - "FilterChip"
Cohesion: 0.20
Nodes (10): SplitCreditsFilterView, Decimal, Int, LocalizedStringKey, SplitCreditSegment, SplitIndex, String, Transaction (+2 more)

### Community 501 - "Fixture"
Cohesion: 0.03
Nodes (29): AuthWelcomeUITests, BankAccountCatalogUITests, DemoShowcaseUITests, String, FutureTransactionPlannedUITests, Int, HabitsUITests, HideAmountsMovementsUITests (+21 more)

### Community 502 - "applyFileProtection"
Cohesion: 0.19
Nodes (8): ProjectionRules, Calendar, Date, Transaction, ProjectionRulesTests, Calendar, Date, Int

### Community 503 - ".isEnabled"
Cohesion: 0.11
Nodes (14): ImportUndoReplaceS71s6Test, InMemoryImportStore, Boolean, File, ImportFile, Int, List, Map (+6 more)

### Community 504 - "E2EOperation"
Cohesion: 0.15
Nodes (23): AccountCleanupPlan, AccountDeletionImpact, ExpenseDeletionChoice, Boolean, Int, List, Map, Set (+15 more)

### Community 505 - "DaysRemainingPluralTests.swift"
Cohesion: 0.09
Nodes (25): ASAuthorization, ASAuthorizationAppleIDProvider, ASAuthorizationController, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, ASPresentationAnchor, AppleCredentialCheckState, authorized (+17 more)

### Community 506 - "Row"
Cohesion: 0.20
Nodes (13): Occurrence, RecurrenceCalculator, RecurrenceException, RecurrenceExceptionCodec, RuleSnapshot, Calendar, Date, DateInterval (+5 more)

### Community 507 - "MoneyTrackerApp.swift"
Cohesion: 0.04
Nodes (38): String, OverduePlannedUiTest, String, PlannedExpenseSwipeUiTest, TransactionEntity, Boolean, List, Long (+30 more)

### Community 508 - "MoneyTrackerApp.swift"
Cohesion: 0.36
Nodes (9): esc(), main(), parse_strings(), Converte i segnaposto iOS e fa l'escape per strings.xml. Ritorna (testo, ha_segn, slug(), specs(), to_android(), unescape() (+1 more)

### Community 510 - "UploadMode"
Cohesion: 0.21
Nodes (7): SplitPaymentSnapshot, SplitExportTests, Date, SplitIndex, SplitSnapshot, String, Wrapper

### Community 511 - "Failure"
Cohesion: 0.31
Nodes (10): SplitReminderExpenseInfo, SplitReminderPlanner, SplitReminderRequest, Calendar, Date, Decimal, Int, SplitIndex (+2 more)

### Community 512 - "Scope"
Cohesion: 0.04
Nodes (111): Codable, Equatable, Identifiable, AppleCredentialAction, ignore, signOut, skipCheck, NoncePair (+103 more)

### Community 513 - ".sortedForDisplay"
Cohesion: 0.40
Nodes (3): Sequence, Calendar, Transaction

### Community 514 - "E2EMigratorGenerationTests.swift"
Cohesion: 0.06
Nodes (31): 1. How open-source / indie finance apps connect EU banks, and with whose credentials, 2. Enable Banking free "restricted mode" for personal use: exact terms, limits, Italian banks, 3. GoCardless Bank Account Data (ex-Nordigen): sign-up closure, 4. SimpleFIN Bridge: EU coverage and price, 5. Legality, ToS and app-store risks, 6. Technical feasibility on-device (iOS, no backend, E2E sync) and UX friction, Bring-your-own-key / user-owned aggregator accounts for EU bank connections (state as of Nov 2026), Cited Findings (+23 more)

### Community 515 - "E2EKeyStoreInstrumentedTest"
Cohesion: 0.32
Nodes (3): GoogleSignIn, GoogleSignInCoordinator, String

### Community 516 - ".exchange"
Cohesion: 0.29
Nodes (6): BankInboxLimitsAndDupTest, BankInboxStore, Int, Long, String, Unit

### Community 517 - ".owns"
Cohesion: 0.21
Nodes (9): ImportSyncCoordinating, LiveImportSyncCoordinator, SplitMutationResult, StoreMutationOutcome, ImportPlan, ModelContext, Set, SyncService (+1 more)

### Community 518 - "SyncAccountLinkHttpTest"
Cohesion: 0.20
Nodes (13): CSVLabels, ParticipantRecord, PaymentRecord, SplitExport, SplitRecord, Date, Decimal, Int (+5 more)

### Community 520 - ".nativeRows"
Cohesion: 0.19
Nodes (12): SplitReminderNotificationCenter, SplitReminderScheduler, Calendar, DateComponents, Never, SplitReminderRequest, String, Task (+4 more)

### Community 521 - "ObsoleteVaultURLProtocol"
Cohesion: 0.13
Nodes (18): ServerEntitlementResponse, ServerEntitlementsClient, ServerEntitlementsTransport, Data, HTTPURLResponse, Int, ServerGrantState, String (+10 more)

### Community 522 - "RecurringSeriesDetectorTests"
Cohesion: 0.38
Nodes (4): RecurringSeriesDetectorTests, Calendar, Date, Int

### Community 523 - ".forceReset"
Cohesion: 0.16
Nodes (19): EqualSharesResult, BigDecimal, Boolean, Instant, Int, JsonPrimitive, List, Map (+11 more)

### Community 524 - "e2e-vectors.py"
Cohesion: 0.13
Nodes (12): Fixture, ImportJournalHeaderTests, Data, Date, ImportApplier, ImportBackupStorage, ImportFlowModel, ImportJournal (+4 more)

### Community 525 - "AddTransactionView.swift"
Cohesion: 0.12
Nodes (15): Dataset, SeededRNG, SlowReminderCenter, SplitStressTests, DateComponents, Decimal, Int, Set (+7 more)

### Community 526 - "E2ECryptoTests.swift"
Cohesion: 0.07
Nodes (29): 0. Cose da sapere prima (valgono per molte banche), 10. Fineco, 11. Banca Mediolanum, 12. ING Italia, 13. Banca Widiba, 14. Mediobanca Premier (ex CheBanca!), 15. Revolut, 16. N26 (+21 more)

### Community 527 - "SchemaMigration.swift"
Cohesion: 0.10
Nodes (24): MovementDirection, NotificationChannel, ParsedAmount, Ambiguous, AmountExtractionResult, AmountParser, AmountRole, Fingerprint (+16 more)

### Community 530 - "Theme.kt"
Cohesion: 0.21
Nodes (12): AppSyncLifecycleCoordinator, FakeSyncRemote, ImportApplierRefinementTests, Data, Date, ImportBackupStorage, LiveImportSyncCoordinator, ModelContainer (+4 more)

### Community 532 - "CodingKeys"
Cohesion: 0.13
Nodes (15): Cache, MonthlyPlannedBalance, Account, Calendar, Date, Decimal, Int, PersistentIdentifier (+7 more)

### Community 533 - "AddTransactionView.swift"
Cohesion: 0.17
Nodes (7): HomeHeroFooterState, Decimal, HomeHeroFooterTests, Calendar, Date, Int, ModelContainer

### Community 534 - "6. Flussi UI (stile «Sentiero»)"
Cohesion: 0.22
Nodes (9): 6.1 Form movimento (`Views/AddTransactionView.swift`, Android `ui/forms/AddTransactionForm.kt`), 6.2 Righe in Movimenti e Ultimi movimenti (`Views/Components/MovementRow.swift`, `TransactionsView.swift`, `DashboardView.swift`; Android `ui/screens/TransactionRow.kt`), 6.3 Home (`DashboardView.swift`, Android `HomeScreen`), 6.4 Dettaglio credito (nuova `Views/Splits/SplitDetailView.swift`, Android `ui/screens/SplitDetailScreen.kt`), 6.5 Foglio «Registra incasso» (`Views/Splits/AddSplitPaymentSheet.swift`), 6.6 Riepilogo per persona (`Views/Splits/SplitPeopleView.swift`), 6.7 Promemoria e notifica, 6.8 Impostazioni (`SettingsView.swift`, Android impostazioni) (+1 more)

### Community 535 - "AuditLogView"
Cohesion: 0.10
Nodes (11): BackupV2SplitsS88Test, FixedStore, Boolean, ByteArray, E, File, List, Snapshot (+3 more)

### Community 536 - "RecurrenceCancelAndHomeUITests"
Cohesion: 0.13
Nodes (14): Flag, ImportCollaudoS71s4Tests, SaveFailure, Scenario, Decimal, ImportApplier, ImportApplyResult, ImportBackupStorage (+6 more)

### Community 537 - "CacheInvalidationTests"
Cohesion: 0.23
Nodes (7): RecurringMaterializerTests, Calendar, Date, Int, ModelContainer, String, RecurringMaterializer

### Community 538 - "ProjectionAndOverdueCacheTests"
Cohesion: 0.33
Nodes (5): ProjectionAndOverdueCacheTests, Calendar, Date, Int, ModelContainer

### Community 539 - "FuturePlannedRulesTest"
Cohesion: 0.36
Nodes (10): b64url(), check_nonce_calls(), crockford_format(), crockford_parse(), envelope_bytes(), hkdf(), main(), pbkdf2() (+2 more)

### Community 540 - ".testShowcaseScreens"
Cohesion: 0.15
Nodes (10): Fixture, ImportFlowModelTests, StubSyncCoordinator, Data, ImportFlowModel, MainActor, ModelContainer, Set (+2 more)

### Community 541 - "Phase"
Cohesion: 0.23
Nodes (6): SplitFlowUITests, Decimal, Int, String, TimeInterval, XCUIElement

### Community 543 - "NameSuggestionSource"
Cohesion: 0.25
Nodes (8): 4.1 Dovuto, 4.2 Validità (uno split non valido è ignorato nei conti e segnalato «Da sistemare»), 4.3 Ricevuto e applicato (per persona), 4.4 Stato e credito, 4.5 Statistiche (D2, D3), 4.6 Previsioni («a conti fatti», D1, A7, A8), 4.7 Esempio di riferimento (vettore V1), 4. Regole di calcolo (funzione pura, identica iOS/Android)

### Community 544 - "VaultRemote.swift"
Cohesion: 0.15
Nodes (11): RecurringSectionFilter, Calendar, Date, Decimal, Set, String, Transaction, RecurringSectionFilterTests (+3 more)

### Community 545 - ".habits"
Cohesion: 0.29
Nodes (5): List, RecurringSeries, SplitIndex, ZoneId, SplitConsumers

### Community 546 - "TransactionsSecondaryChips"
Cohesion: 0.11
Nodes (24): accessibilita(), AXE, BASE, cliccaTutto(), confrontaScreenshot(), controllaLink(), controllaPagina(), differenze (+16 more)

### Community 547 - "AddTransactionView.swift"
Cohesion: 0.15
Nodes (23): SplitValidationError, Boolean, List, LocalDate, String, ZoneId, MarkForReimbursementSheet(), BigDecimal (+15 more)

### Community 548 - "Appendice S-80d · SQL"
Cohesion: 0.29
Nodes (7): A.0 Scelte (cosa, perché, alternative scartate), A.1 Script (da incollare UNA volta; rieseguirlo non fa danni), A.2 Istruzioni per Matteo (S-80d2) — sono anche in `PER-MATTEO.md`, A.3 Script di ritorno (SOLO se Matteo lo chiede), A.4 Cosa vede ogni versione dell'app dopo lo script, A.5 Lavoro per le imprese, Appendice S-80d · SQL

### Community 549 - "E2EOperation"
Cohesion: 0.21
Nodes (10): AppLockCoverWindowController, AppLockGate, LockOverlay, View, Void, View, UIHostingController, UIViewController (+2 more)

### Community 550 - "MovementRow"
Cohesion: 0.09
Nodes (24): Kind, expense, income, transfer, MovementRow, Role, archived, invalid (+16 more)

### Community 551 - ".testLiveSync"
Cohesion: 0.20
Nodes (10): ImportAccountLinkS71s1Tests, RecordingSync, State, ImportApplier, ImportFile, Int, ModelContainer, Set (+2 more)

### Community 552 - "Fixture"
Cohesion: 0.13
Nodes (16): CategoryTint, amber, blue, green, violet, String, UInt32, HomeOpenCreditItem (+8 more)

### Community 553 - "UploadMode"
Cohesion: 0.25
Nodes (6): ImportJournal, Appendable, BigDecimal, ImportEntityCounts, ImportMode, JsonObject

### Community 554 - ".historyMovement"
Cohesion: 0.15
Nodes (8): ImportRecurrenceGate, ImportSyncCoordinator, Any, Boolean, Long, Set, Snapshot, LocalOnlyImportSyncCoordinator

### Community 555 - "Type.kt"
Cohesion: 0.25
Nodes (7): Plan, Self, Set, String, UserDefaults, UUID, SyncBaseline

### Community 556 - ".perform"
Cohesion: 0.12
Nodes (15): 0. Indice, 14. Legame con S-92, S-89 e il modello economico, 17. Task (ramo `feature-notifiche-banca` da `main` **dopo** la riunione S-92; S-83a/S-83b/S-83m/S-83h1 prima, in worktree), 19. Rischi, 1. Obiettivo e perimetro, 20. Decisioni da approvare da Matteo (S-83z), 21.1 Scopo e flusso utente, 21.2 Modello dati (riutilizzabile da PSD2) (+7 more)

### Community 557 - ".isEnabled"
Cohesion: 0.29
Nodes (5): Boolean, Int, List, String, PdfReportTest

### Community 558 - ".compute"
Cohesion: 0.18
Nodes (11): ImportPlanner, BigDecimal, Boolean, ImportAccountSnapshot, ImportBudgetSnapshot, ImportFormat, ImportGoalSnapshot, ImportRecurringRuleSnapshot (+3 more)

### Community 559 - "RecurringSeriesDetailView"
Cohesion: 0.11
Nodes (11): AndroidClockProvider, AndroidStorePersistence, CachedServerEntitlement, InMemoryStorePersistence, LocalTrialAnchor, Long, SecretKey, String (+3 more)

### Community 560 - "CategoryFlowUITests"
Cohesion: 0.08
Nodes (20): LiveStoreKitGateway, StoreEntitlementSnapshot, StoreProductInfo, StorePurchaseOutcome, failed, pending, productUnavailable, unverified (+12 more)

### Community 561 - "ExportsTest"
Cohesion: 0.11
Nodes (27): Snapshot, ModelContext, SyncRow, SBSplit, SBSplitPayment, Date, Decimal, Encoder (+19 more)

### Community 562 - "14. Invarianti e piano di test"
Cohesion: 0.40
Nodes (5): 14.1 Invarianti (devono valere sempre; test di proprietà con generatore a seme fisso, 1000 casi per piattaforma), 14.2 Unitari, 14.3 UI (XCUITest / Compose), 14.4 Stress test (skill `stress-test`, obbligatoria: soldi, sync, migrazione), 14. Invarianti e piano di test

### Community 563 - "2. Decisioni"
Cohesion: 0.50
Nodes (4): 2.1 Vincolanti (di Matteo, non si discutono), 2.2 Decisioni dell'architetto (con motivo e alternative scartate), 2.3 Confermate da Matteo il 2026-11-28 (S-80q): tutte come da raccomandazione, 2. Decisioni

### Community 564 - "3. Modello dati"
Cohesion: 0.50
Nodes (4): 3.1 iOS — SwiftData (nuovi file in `MoneyTracker/Models/`, nessun modello esistente cambia), 3.2 Android — Room, 3.3 Supabase (righe in chiaro) e vault (E2E), 3. Modello dati

### Community 565 - "CategoryClassifying"
Cohesion: 0.23
Nodes (9): Collection, Instant, Int, Long, PendingIntent, String, ZonedDateTime, ZoneId (+1 more)

### Community 566 - "start"
Cohesion: 0.20
Nodes (12): BalanceWidget, BalanceWidgetReceiver, hide(), BigDecimal, Boolean, Context, String, make() (+4 more)

### Community 567 - "ImportPlannerTests"
Cohesion: 0.17
Nodes (4): BankInboxStoreTests, BankProfile, BankTransferDraftTests, StoreReadOnlyGateTests

### Community 568 - "Aggregatori PSD2 / Open Banking (AIS) a basso costo per sviluppatore singolo in Italia (stato fine 2026)"
Cohesion: 0.09
Nodes (21): Aggregatori PSD2 / Open Banking (AIS) a basso costo per sviluppatore singolo in Italia (stato fine 2026), Cited Findings, Cited Findings, Cited Findings, Cited Findings, Copertura delle banche italiane, uso da app mobile, durata consenso e profondità storico, Gaps, Gaps (+13 more)

### Community 569 - ".writeAutomaticBackup"
Cohesion: 0.20
Nodes (13): BankNotificationEngine, InstrumentEvidence, BankProfile, DraftSnapshotForDedup, ExistingTxForDedup, Int, List, Long (+5 more)

### Community 570 - "ImportJournalCodec"
Cohesion: 0.40
Nodes (3): ImportJournalCodec, String, UUID

### Community 571 - "SplitReminderScheduler"
Cohesion: 0.25
Nodes (7): BankTransferDraft, BankDraftItem, Boolean, ByteArray, List, Long, String

### Community 572 - "ImportSyncCoordinating"
Cohesion: 0.04
Nodes (40): Selection, Dim, Fonts, Int, Typo, Font, AuthBrandColors, GoogleGMark (+32 more)

### Community 573 - "ImportFlowModel"
Cohesion: 0.30
Nodes (5): MonthlyStartNotificationTests, Calendar, Date, Int, ModelContainer

### Community 574 - "ImportReaderTests"
Cohesion: 0.20
Nodes (4): ImportReaderTests, Data, Decimal, String

### Community 575 - "SplitFilterPeopleUITests"
Cohesion: 0.10
Nodes (11): AuditRestoreUITests, DeleteAlertsR09UITests, SplitCreditsR12UITests, String, SplitFilterPeopleUITests, Int, String, TimeInterval (+3 more)

### Community 576 - "SplitCreditSegment"
Cohesion: 0.06
Nodes (36): vault, SyncTable, accounts, budgets, goals, recurringRules, splitPayments, splits (+28 more)

### Community 577 - ".put"
Cohesion: 0.40
Nodes (3): List, String, SplitStringsTest

### Community 578 - "SplitCreditList.kt"
Cohesion: 0.13
Nodes (20): canMarkForReimbursement(), creditList(), distinctSplitCount(), BigDecimal, Boolean, Int, List, Map (+12 more)

### Community 579 - ".assertParity"
Cohesion: 0.18
Nodes (11): AppIntent, IntentParameter, AddSpokenExpenseIntent, AddSpokenIncomeIntent, SpokenTransaction, IntentDialog, IntentResult, LocalizedStringResource (+3 more)

### Community 580 - "ImportSupport.kt"
Cohesion: 0.31
Nodes (3): OverdueEndOfMonthUITests, String, XCUIElement

### Community 581 - "LedgerFuzzTest"
Cohesion: 0.22
Nodes (6): Instant, Int, Long, String, LedgerFuzzTest, World

### Community 582 - "HomeOpenCreditsCard"
Cohesion: 0.15
Nodes (18): AccessEvaluation, AccessState, Days, EntitlementInputs, EntitlementPolicy, Expired, Full, FullAccessReason (+10 more)

### Community 583 - "Scenario"
Cohesion: 0.21
Nodes (12): ImportDirtyRollbackTests, SaveFailure, Scenario, ImportApplier, ImportBackupStorage, ImportFile, LiveImportSyncCoordinator, ModelContainer (+4 more)

### Community 584 - ".volumesAtRowLimitApplyReplaceUndoAndExpiredUndo"
Cohesion: 0.24
Nodes (7): ImportStressS71sTests, PeakMemory, Data, Int, String, T, UInt64

### Community 585 - "String"
Cohesion: 0.15
Nodes (14): BudgetDuplicateKey, GoalDuplicateKey, ImportConflictResolution, List, Map, Set, SplitPaymentSnapshot, SplitSnapshot (+6 more)

### Community 586 - ".planSplits"
Cohesion: 0.25
Nodes (8): Jdbc, Any, File, Int, List, Map, String, Migration3To4Test

### Community 587 - ".plan"
Cohesion: 0.20
Nodes (12): Boolean, Instant, Int, List, Map, SplitIndex, String, UUID (+4 more)

### Community 588 - ".post"
Cohesion: 0.24
Nodes (8): ISO8601DateFormatter, JSONDecoder, JSONEncoder, VaultJSON, E2ERowInteropTests, Data, Fixture, KeyPath

### Community 589 - "SplitReminderScheduler"
Cohesion: 0.18
Nodes (11): Context, Instant, Intent, List, PendingIntent, SplitReminderRequest, String, ZoneId (+3 more)

### Community 590 - ".makeDataset"
Cohesion: 0.47
Nodes (3): ImportStressS71sTest, ByteArray, String

### Community 591 - "SplitCreditsFilterView"
Cohesion: 0.18
Nodes (14): amountKey(), ImportDefaultCategories, ImportDeterministicUuid, ImportTextNormalizer, BigDecimal, Boolean, Int, Map (+6 more)

### Community 592 - ".planRounded"
Cohesion: 0.25
Nodes (8): Jdbc, Any, File, Int, List, Map, String, Migration4To5Test

### Community 593 - "SplitExportTest"
Cohesion: 0.19
Nodes (3): Boolean, String, SplitExportTest

### Community 594 - "SplitVectorSamples"
Cohesion: 0.21
Nodes (7): Case, Int, JsonElement, JsonObject, String, SplitVectorSamples, SplitVectorsTest

### Community 596 - "Call"
Cohesion: 0.23
Nodes (16): DayGroup, BigDecimal, Boolean, Instant, List, Long, Occurrence, SplitIndex (+8 more)

### Community 597 - "ImportFlowUITests"
Cohesion: 0.42
Nodes (3): ImportFlowUITests, String, XCUIElement

### Community 598 - ".schemaStatements"
Cohesion: 0.27
Nodes (6): BankInboxStressTest, BankInboxStore, File, Long, String, Unit

### Community 599 - ".api"
Cohesion: 0.22
Nodes (9): AuditClears, Fixture, ModelContainer, ModelContext, String, SyncService, UserDefaults, UUID (+1 more)

### Community 600 - ".plan"
Cohesion: 0.25
Nodes (8): Failure, authenticationRequired, concurrentActivation, invalidPassphrase, recoveryNotConfirmed, stateChanged, unavailable, verificationFailed

### Community 601 - "AuditLog"
Cohesion: 0.06
Nodes (29): Acc, AuditLog, AuditRestoreCodec, AuditTracker, Bud, Entry, G, Boolean (+21 more)

### Community 602 - ".evaluate"
Cohesion: 0.19
Nodes (9): BigDecimal, Boolean, List, LocalDate, SplitParticipantResult, String, UUID, SplitPaymentLogic (+1 more)

### Community 603 - ".provideGlance"
Cohesion: 0.26
Nodes (7): MovementListLayoutTests, Calendar, Date, Decimal, Int, Occurrence, String

### Community 604 - "FakeServer"
Cohesion: 0.22
Nodes (9): PianificaView, Budget, BudgetSortKey, Goal, GoalSortKey, Int, LocalizedStringKey, SortSpec (+1 more)

### Community 605 - "ImportJournal"
Cohesion: 0.11
Nodes (18): sha256Hex(), Array, SplitCreditList, SplitCreditSegment, archived, open, settled, SplitIndex (+10 more)

### Community 606 - "ImportApplyError"
Cohesion: 0.25
Nodes (8): Fixture, interrupted, locked, off, offline, priorAttempt, removed, transition

### Community 607 - ".planFromOpenCreditsMatchesFullScan"
Cohesion: 0.27
Nodes (5): RecurrenceCalculatorTests, Date, Int, RuleSnapshot, String

### Community 608 - ".demoBackupData"
Cohesion: 0.33
Nodes (4): BankAccountIdentityTest, Boolean, Long, String

### Community 609 - "PausingRemote"
Cohesion: 0.11
Nodes (19): RecurringRule, Date, Decimal, String, UUID, RecurrencePresentationCache, RuleKey, Date (+11 more)

### Community 610 - "GatedRemote"
Cohesion: 0.13
Nodes (17): RecurrenceOperationStatus, RecurringSeriesEditor, Calendar, ModelContext, RecurrenceCalculator, String, TimeZone, Void (+9 more)

### Community 611 - "AddTransactionForm.kt"
Cohesion: 0.20
Nodes (14): Actions, AutomationLink, AutomationLinks, AutomationPage, AutomationPhonePreview, AutomationPreviewSheet, AutomationRow, AutomationSettingsSection (+6 more)

### Community 612 - "SplitRowPresentation.kt"
Cohesion: 0.28
Nodes (12): Archived, Invalid, Resources, SplitIndex, String, make(), Open, ReadOnlyFuture (+4 more)

### Community 613 - ".buildV2"
Cohesion: 0.09
Nodes (27): BankInboxCodec, BankInboxSnapshot, String, BankCardLink, BankDraftItem, BankDraftStatus, BankInboxSnapshot, BankInboxStore (+19 more)

### Community 614 - "AddSplitPaymentSheet"
Cohesion: 0.20
Nodes (9): AddSplitPaymentSheet, Account, Date, Decimal, SplitParticipantResult, SplitResult, String, Transaction (+1 more)

### Community 615 - "SplitFormRegressionUITests"
Cohesion: 0.41
Nodes (4): SplitFormRegressionUITests, Int, String, XCUIElement

### Community 616 - ".from"
Cohesion: 0.20
Nodes (9): 0. Indice, 10. Logout e cambio utente (nessuna mescolanza), 16. Task (ramo `feature-login` da `main` **dopo** la riunione S-88), 17. Rischi, 18. Decisioni di Matteo — ✅ approvate il 2026-12-01 17:10 (S-89z), 1. Obiettivo, 2. Stato attuale (letto nel codice il 2026-12-01), 7. Email nascosta Apple (Private Email Relay) (+1 more)

### Community 617 - "QuietSync"
Cohesion: 0.21
Nodes (6): ImportS71sRegressionTests, QuietSync, Data, Set, String, UUID

### Community 618 - ".loadActiveJournal"
Cohesion: 0.29
Nodes (3): Instant, Int, MonthlyStartNotificationTest

### Community 619 - ".message"
Cohesion: 0.29
Nodes (8): Instant, List, Locale, String, ZoneId, Line, SplitShareText, Templates

### Community 620 - "WhatIfSheet"
Cohesion: 0.15
Nodes (12): BankEntry, BankListenerRuntime, BankNotificationListener, KnownBankApps, Boolean, Context, List, Set (+4 more)

### Community 621 - "SpyLiveSyncCoordinator"
Cohesion: 0.18
Nodes (9): FloatingTabBar, Item, CGFloat, Int, LocalizedStringKey, String, ContentView, LocalizedStringKey (+1 more)

### Community 622 - ".isDuplicate"
Cohesion: 0.08
Nodes (11): E2EDeadVaultKeyTest, Int, MigrationRemote, migrationSnapshot(), budget(), FixedAuth, goal(), T (+3 more)

### Community 623 - ".rows"
Cohesion: 0.21
Nodes (13): Cancelled, CredentialManagerGoogleSignInGateway, Generic, GoogleSignInFailure, GoogleSignInGateway, Activity, Boolean, String (+5 more)

### Community 624 - ".rows"
Cohesion: 0.22
Nodes (9): 7.0 Normalizzazione del testo (prima di tutto), 7.1 Filtro di scarto (`NoiseFilter`) — esito `drop`, nulla viene salvato, 7.2 Importi (`AmountParser`) — `Decimal`/`BigDecimal`, mai `Double`, 7.3 Direzione e tipo, 7.4 Ultime cifre, esercente, 7.5 Data, 7.6 Profili (`bank-profiles-v1.json`, dati inclusi nell'app), 7.7 Tabella di casi (minimo; i vettori completi ≥ 120 in S-83a) (+1 more)

### Community 625 - "ImportDateFastPathS71s1bTests"
Cohesion: 0.31
Nodes (5): ImportDateFastPathS71s1bTests, Date, Int, ISO8601DateFormatter, String

### Community 627 - "Collegare le banche senza pagare il canone"
Cohesion: 0.22
Nodes (8): Classifica consigliata e confronto, Collegare le banche senza pagare il canone, Conclusione, Copertura delle banche di Matteo, opzione per opzione, Gli aggregatori: nessun piano gratuito per un'app con molti utenti, Le vie senza PSD2: già quasi pronte in Bucktrail, Perché il canone esiste: la licenza la può avere solo una società, «Porta la tua chiave»: legale per l'utente, zona grigia per chi vende

### Community 628 - ".diff"
Cohesion: 0.12
Nodes (10): LocalizedError, EditorError, crossMonthOverride, invalidOccurrence, invalidValues, requiresMainContext, AccountSyncError, stillReferenced (+2 more)

### Community 629 - "SplitProgressBar"
Cohesion: 0.50
Nodes (3): BackupExportAccountOrderTests, Date, String

### Community 630 - ".world"
Cohesion: 0.33
Nodes (4): ExportRoundTripTest, Int, List, String

### Community 631 - "ProtectedDevice"
Cohesion: 0.23
Nodes (13): Applying, fromApply(), fromRead(), Idle, ImportFailure, ImportFileAccessError, ImportFlowPhase, ImportApplyError (+5 more)

### Community 632 - "RecurringMaterializer"
Cohesion: 0.15
Nodes (7): Boolean, E, List, Snapshot, T, MemoryStore, NoopSync

### Community 634 - "Phase"
Cohesion: 0.33
Nodes (5): BankTransferDraft, BankDraftItem, String, UInt8, UUID

### Community 635 - "CodingKeys"
Cohesion: 0.39
Nodes (11): AES, Crockford, Envelope, Fixture, FixtureBundle, HKDFVector, Negative, PBKDF2 (+3 more)

### Community 636 - "ImportColloadoRegressionTests"
Cohesion: 0.33
Nodes (4): ImportColloadoRegressionTests, Calendar, Data, String

### Community 637 - ".testGermanAXXLVerificationScreens"
Cohesion: 0.35
Nodes (5): ByteArray, Context, File, String, ShareFiles

### Community 638 - "SplitShareIntent"
Cohesion: 0.25
Nodes (5): Context, Resources, String, SplitShareIntent, SplitShareText

### Community 639 - "Commissione Suprema — import S-71, secondo giro (2026-11-30)"
Cohesion: 0.25
Nodes (7): Commissione Suprema — import S-71, secondo giro (2026-11-30), Correzioni fatte, Note non bloccanti (nessun task), Primo passaggio (prima delle correzioni), Secondo passaggio (dopo le correzioni), Verdetto, Verifiche

### Community 640 - "AddTransactionDoneToggleTests"
Cohesion: 0.28
Nodes (4): GermanAccessibilityUITests, Int, String, XCUIElement

### Community 641 - "IntentLocalizationTests"
Cohesion: 0.50
Nodes (3): IntentLocalizationTests, Set, String

### Community 642 - ".build"
Cohesion: 0.25
Nodes (7): Phase, applying, failed, idle, preview, reading, undoing

### Community 643 - "ImportLimits"
Cohesion: 0.23
Nodes (11): CategoryTint, AccountRow, AccountsView, AddAccountView, Account, AccountType, Decimal, Int (+3 more)

### Community 644 - ".failedJournalWriteClearsPreviousJournalAndWarnsNoUndo"
Cohesion: 0.18
Nodes (10): E2EMigrator, Operation, cancelEnable, changePhrase, disable, enable, restart, resume (+2 more)

### Community 646 - "QuietSync"
Cohesion: 0.25
Nodes (8): SplitReminderExpensesTests, Calendar, Date, Int, SplitIndex, SplitReminderExpenseInfo, SplitReminderRequest, UUID

### Community 647 - ".forceReset"
Cohesion: 0.22
Nodes (8): ImportAppSnapshot, ImportCategorySnapshot, ImportFile, ImportMode, ImportOptions, ImportPlan, LocalDate, ZoneId

### Community 648 - ".placeholderSignature"
Cohesion: 0.29
Nodes (7): 10.1 Cosa Apple permette (e cosa no), 10.2 Azione «Registra da notifica» (`MoneyTracker/BankNotifications/Intents/RegisterFromNotificationIntent.swift`), 10.3 Azione «Registra pagamento Wallet» (`RegisterWalletTransactionIntent.swift`), 10.4 Automazione Messaggi (SMS della banca), 10.5 Guida passo passo in app (iOS), 10.6 Riconciliazione (F8), 10. iOS: Comandi, App Intent, Wallet, Messaggi

### Community 649 - "OverduePlannedMovementsTest"
Cohesion: 0.29
Nodes (7): 8.1 Entrate vs uscite, 8.2 Doppioni tra sorgenti diverse (banca + Nexi + Wallet + SMS), 8.3 Doppioni con movimenti già nel database (manuali, ricorrenti, o arrivati da un altro dispositivo via sync), 8.4 Preautorizzazioni e storni, 8.5 Nexi «Pull» e notifiche senza importo, 8.6 Valute diverse dall'euro, 8. Entrate/uscite, doppioni, preautorizzazioni, storni, Nexi

### Community 650 - "9. Setup e Installazione"
Cohesion: 0.31
Nodes (3): ShortcutSetupR17UITests, String, XCUIElement

### Community 651 - ".readFileData"
Cohesion: 0.29
Nodes (7): 4.1 Nonce (uguale su iOS e Android), 4.2 iOS — Apple, 4.3 iOS — Google, 4.4 Android — Google (Credential Manager), 4.5 Android — Apple: **eliminato** (D1 b, 2026-12-01), 4.6 Cosa verifica Supabase (e cosa no), 4. Flussi tecnici

### Community 652 - "6. Collegamento con account esistenti (niente doppioni, niente furti)"
Cohesion: 0.29
Nodes (7): 6.1 Regola di Supabase usata, 6.2 Casi, 6.3 Perché non c'è rischio di «mescolare» dati col collegamento, 6.4 Utente nuovo creato per sbaglio (C3), 6.5 Account social che vuole anche la password, 6.6 Utente Apple che vuole usare Android (conseguenza di D1 b), 6. Collegamento con account esistenti (niente doppioni, niente furti)

### Community 653 - "Decisioni da approvare — lavoro notturno 2026-12-01"
Cohesion: 0.33
Nodes (5): Decisioni da approvare — lavoro notturno 2026-12-01, S-83 · Movimenti dalle notifiche delle banche, S-89 · Login con Apple e Google, S-91 · Tour della demo (DA APPROVARE PRIMA DI PROCEDERE), S-92 · 7 giorni di prova, poi 4,99 € una tantum

### Community 654 - ".roundTrip"
Cohesion: 0.33
Nodes (6): 11.1 Componenti (`com.bucktrail.android.banknotif`), 11.2 Permesso e avviso evidente (policy «User Data» di Google Play), 11.3 Scelta delle app (filtro per pacchetto), 11.4 Batteria e chiusure dei produttori, 11.5 Revisione Google Play (cosa dichiarare; lo fa Matteo in S-83q3), 11. Android: NotificationListenerService

### Community 655 - "StubSyncCoordinator"
Cohesion: 0.33
Nodes (6): 16.1 Automatici, 16.2 Corpus reale (la parte che conta), 16.3 Finte e avversarie (fuzz), 16.4 Piano di sicurezza (il collaudatore verifica ogni riga, S-83x), 16.5 Collaudo indipendente, stress test, Commissione, 16. Test, corpus, collaudo

### Community 656 - "OverduePlannedUiTest"
Cohesion: 0.24
Nodes (7): claims, dir, makePki(), optsFor(), ossl(), Pki, sha()

### Community 657 - "RecoveryKeyCard"
Cohesion: 0.33
Nodes (6): 19.1 Nomi nuovi, 19.2 Occorrenze trovate (grep reale del 2026-12-01, `main` @047cdc9), 19.3 S-89i · cosa fa l'impresa (worktree `../MoneyTracker-s89i`, ramo `s89i-identificativo` da `main` dopo la riunione S-88), 19.4 Verifiche di S-89i (tutte obbligatorie, esito in CONSEGNA), 19.5 S-89i2 · Come Matteo non perde i suoi dati (iPhone e Android), 19. Cambio identificativo app → `com.bucktrail.app` (D6 b · task S-89i e S-89i2)

### Community 658 - "8. Cancellazione account e revoca"
Cohesion: 0.33
Nodes (6): 8.1 iOS, utente con identità Apple (obbligo App Store 5.1.1(v) + TN3194), 8.2 Edge Function `apple-revoke` (`03_CODICE/supabase/functions/apple-revoke/index.ts`, Deno/TypeScript), 8.3 Android, account con identità Apple (entrato con email+password, §6.6), 8.4 Google, 8.5 Cosa si cancella, 8. Cancellazione account e revoca

### Community 660 - "SplitShareTextAndPaymentLogicTest"
Cohesion: 0.13
Nodes (15): ImportApplyError, accountClosing, advancedProtectionLocked, advancedProtectionTransitionInProgress, backupMissing, backupWriteFailed, demoModeNotAllowed, insufficientDiskSpace (+7 more)

### Community 663 - "1. Visione e Posizionamento"
Cohesion: 0.22
Nodes (9): 22.1 Cosa cambia alla luce delle fonti, 22.2 Come il filtro attribuisce un ruolo ai valori, 22.3 Una memoria condivisa dai flussi dell'app, 22.4 Come verificare la copertura, 22.5 Ordine di implementazione, 22.6 Memoria di sistema · architettura scelta per S-83, 22.7 Inventario di ciò che Bucktrail può ricordare, 22.8 Piano esecutivo · partire dai difetti della versione corrente (+1 more)

### Community 664 - "SplitStore"
Cohesion: 0.10
Nodes (17): BudgetHeroSide, accounts, categories, BudgetHeroSideTotals, BudgetHeroSummary, Budget, Decimal, Int (+9 more)

### Community 669 - "ModelContext"
Cohesion: 0.43
Nodes (5): constantTimeEqual(), GoogleVoidedSyncDeps, handleGoogleVoidedSync(), json(), VoidedPurchase

### Community 675 - "AuditLogView"
Cohesion: 0.33
Nodes (6): customTitle(), Index, List, Map, String, TransferPresentation

### Community 676 - "12. Privacy e sicurezza"
Cohesion: 0.40
Nodes (5): 12.1 Cosa si salva (e cosa mai), 12.2 Modello di minaccia, 12.3 Fonti rifiutate, 12.4 Limiti contro l'inondazione, 12. Privacy e sicurezza

### Community 677 - "18. Cosa serve a Matteo (passo passo)"
Cohesion: 0.40
Nodes (5): 18.1 S-83q1 · Raccogliere i testi veri dal tuo iPhone (subito, nessun codice) — 15 minuti + 2 settimane di vita normale, 18.2 S-83q2 · Testi da familiari e amici — 30 minuti, 18.3 S-83q3 · Google Play Console (dopo S-92q2 e S-83v) — 30 minuti, 18.4 S-83t · Prove reali (con il capocantiere) — 1,5 ore, 18. Cosa serve a Matteo (passo passo)

### Community 678 - "6. Pipeline e dati"
Cohesion: 0.40
Nodes (5): 6.1 Percorso di una notifica, 6.2 Tipi (identici sulle due piattaforme; nomi Swift, Kotlin uguale), 6.3 Cassetta (archivio locale), 6.4 Impronta (fingerprint) per i doppioni interni, 6. Pipeline e dati

### Community 679 - "11. Offline e casi d'errore"
Cohesion: 0.40
Nodes (5): 11.1 Tabella messaggi (chiavi nuove, 7 lingue in S-89j), 11.2 Sessione, 11.3 Revoca Apple dall'esterno (iOS), 11.4 Nome Apple, 11. Offline e casi d'errore

### Community 680 - "14. Configurazione: cosa serve a Matteo (passo passo)"
Cohesion: 0.40
Nodes (5): 14.1 S-89r · Apple Developer (solo dopo l'iscrizione a pagamento, gate S-92) — circa 15 minuti, 14.2 S-89q · Google Cloud (gratis, si può fare subito) — circa 25 minuti, 14.3 S-89s · Supabase (dopo S-89q; la parte Apple dopo S-89r) — circa 15 minuti, 14.4 Cosa si può fare senza account Apple pagato, 14. Configurazione: cosa serve a Matteo (passo passo)

### Community 681 - "UploadMode"
Cohesion: 0.29
Nodes (6): StoreHomeBannerView, StoreThankYouSheet, FullAccessReason, String, TimeInterval, Void

### Community 682 - "SplitFormUnitTests"
Cohesion: 0.09
Nodes (12): AppIntents, Auth, AuthenticationServices, RecoveryKeyCard, Binding, String, Void, EnvironmentValues (+4 more)

### Community 683 - "13. Messaggi non riconosciuti e apprendimento"
Cohesion: 0.50
Nodes (4): 13.1 Cassetta «Da insegnare», 13.2 «Insegna» (regole dell'utente, senza regex), 13.3 «Incolla notifica», 13. Messaggi non riconosciuti e apprendimento

### Community 684 - "15. Schermate, testi, accessibilità"
Cohesion: 0.50
Nodes (4): 15.1 Struttura (stile «Sentiero», stessi componenti delle righe vicine; colori `[?]` Matteo in S-83c dopo il mockup S-83m), 15.2 Testi (chiavi `bank_notif_*` uguali su iOS e Android, 7 lingue: it, en, de, es, fr, ja, zh-Hans), 15.3 Accessibilità, 15. Schermate, testi, accessibilità

### Community 685 - "9. Categoria, conto, conferma"
Cohesion: 0.50
Nodes (4): 9.1 Categoria proposta (prima risposta valida vince; sempre una categoria **esistente** dell'utente), 9.2 Abbinamento al conto, 9.3 Conferma dell'utente (scelta: **bozze da confermare**, N2), 9. Categoria, conto, conferma

### Community 686 - "12. Regole Apple/Google e grafica dei pulsanti"
Cohesion: 0.50
Nodes (4): 12.1 App Store, 12.2 Google, 12.3 Colori `[?]` (decisione di Matteo, S-89c), 12. Regole Apple/Google e grafica dei pulsanti

### Community 687 - "13. Privacy"
Cohesion: 0.50
Nodes (4): 13.1 Sito (`SOCIAL/landing/privacy.html` e `privacy-en.html`) — testi del redattore, approvazione di Matteo, pubblicazione come S-50v, 13.2 Termini, 13.3 App Store privacy label / Google Play Data safety (aggiornamento, compilato da Matteo con le istruzioni), 13. Privacy

### Community 688 - "15. Test e sicurezza"
Cohesion: 0.50
Nodes (4): 15.1 Automatici, 15.2 Piano di sicurezza (il collaudatore verifica ogni riga), 15.3 Prove reali S-89t (Matteo + capocantiere, account di prova, mai l'account vero dei dati), 15. Test e sicurezza

### Community 689 - "9. Protezione avanzata (E2E) senza password"
Cohesion: 0.50
Nodes (4): 9.1 Risposta alla domanda del PIANO («la chiave dipende dalla password?»), 9.2 Opzioni valutate, 9.3 Scenari (tutti invariati rispetto a oggi), 9. Protezione avanzata (E2E) senza password

### Community 690 - "BankNotificationModels.kt"
Cohesion: 0.36
Nodes (3): OverdueR10UITests, Int, String

### Community 691 - "3. Vincoli e decisioni"
Cohesion: 0.67
Nodes (3): 3.1 Vincolanti (di Matteo, PIANO S-89), 3.2 Dell'architetto, 3. Vincoli e decisioni

### Community 692 - "5. Schermata e badge"
Cohesion: 0.67
Nodes (3): 5.1 Struttura (colori `[?]`, §12.3), 5.2 Badge «Ultimo usato», 5. Schermata e badge

### Community 693 - "RecurrenceException"
Cohesion: 0.33
Nodes (5): Instant, List, RecurrenceCalculator, Plan, RecurringMaterializer

### Community 695 - "RecurrenceCalculator"
Cohesion: 0.23
Nodes (8): IdTokenNonceValidator, NonceError, emptyInput, randomGenerationFailed, NonceFactory, Data, OSStatus, String

### Community 696 - "StorePaywallContent"
Cohesion: 0.42
Nodes (4): BankInboxStressTests, BankInboxStore, Int64, String

### Community 697 - "StorePolicyTest"
Cohesion: 0.21
Nodes (6): FullAccessReason, ServerGrantState, StorePurchaseState, String, TrialRemainingDisplay, StorePolicyTest

### Community 698 - "HttpHostileServerTest"
Cohesion: 0.24
Nodes (4): SpyLiveSyncCoordinator, MainActor, Set, Void

### Community 699 - "AuthSafariSheet"
Cohesion: 0.33
Nodes (6): PdfReport, Float, List, PdfRenderer, Paint, Typeface

### Community 700 - "SocialAuthLogicTests.swift"
Cohesion: 0.38
Nodes (3): AccessState, StoreReadOnlyAndroidTest, FullAccessGate

### Community 701 - "MovementSectionTotalsTest"
Cohesion: 0.40
Nodes (10): ExpectedParticipant, ExpectedSplit, String, VectorCase, VectorExpected, VectorFile, VectorPayment, VectorSplit (+2 more)

### Community 702 - "PlayBillingGateway"
Cohesion: 0.07
Nodes (22): PlainRemote, KeyPath, Row, Set, SupabaseClient, UUID, SyncRemote, LifecycleURLProtocol (+14 more)

### Community 703 - ".now"
Cohesion: 0.34
Nodes (7): Boolean, Long, String, LocalTrialAnchor, TrustedClock, TrustedClockReading, TrustedClockState

### Community 704 - "RelayHintStore"
Cohesion: 0.24
Nodes (4): E2EController, E2EDeadVaultCleanupRetryTest, Boolean, E2EFlagOffTest

### Community 705 - "TrustedClockState"
Cohesion: 0.41
Nodes (6): LocalTrialAnchor, String, TimeInterval, TrustedClock, TrustedClockReading, TrustedClockState

### Community 706 - "LoginMethod"
Cohesion: 0.25
Nodes (8): Calendario, approvazione e consegna, Comunicazione sul lancio, Direttive social Bucktrail, Grafica e controllo prima della consegna, Prima di preparare ogni nuovo post, Regole dal 25/11/2026 (prevalgono su tutto quanto segue), Stile v2 (dal 23/11/2026, Post-5 in poi), Tre rubriche

### Community 707 - "SocialAuthAndroidTest"
Cohesion: 0.38
Nodes (3): RecurringRuleSyncTests, Date, ModelContainer

### Community 709 - "StoreErrorMessage"
Cohesion: 0.14
Nodes (13): PaywallContext, expired, onboarding, settingsUpgrade, writeAttempt, StoreErrorMessage, genericPurchaseError, offlinePurchase (+5 more)

### Community 710 - "SettingsView"
Cohesion: 0.11
Nodes (13): UserDefaults, FormatterCache, DateFormatter, String, CSVFile, CurrencyConfirmSheet, SettingsView, Bundle (+5 more)

### Community 711 - "StorePolicyTests.swift"
Cohesion: 0.23
Nodes (6): AddCategoryView, CategoryManagementView, CategoryRow, Int, String, Transaction

### Community 712 - "NotificationEnvelope"
Cohesion: 0.10
Nodes (15): BankProfile, DraftSnapshotForDedup, ExistingTxForDedup, MerchantMemoryRule, MovementKind, NotificationEnvelope, ParseOutcome, ParseResult (+7 more)

### Community 713 - "TransactionOps"
Cohesion: 0.25
Nodes (6): CGSize, GraphicsContext, BalanceTrail, CGFloat, Date, TrailView

### Community 714 - "ScriptedApi"
Cohesion: 0.29
Nodes (10): Device, AnyCancellable, InMemoryRemote, ModelContainer, ModelContext, SyncService, Transaction, UserDefaults (+2 more)

### Community 715 - ".rows"
Cohesion: 0.33
Nodes (6): Jdbc, Any, List, Map, String, Migration2To3Test

### Community 716 - "StubStoreGateway"
Cohesion: 0.36
Nodes (3): OverduePlannedUITests, Int, String

### Community 717 - "BankNotificationEngineTests.swift"
Cohesion: 0.20
Nodes (20): Decodable, VaultKey, IDRow, CorpusFile, CorpusSample, Expected, FingerprintParity, Int (+12 more)

### Community 718 - "StubEntitlementsTransport"
Cohesion: 0.27
Nodes (7): ServerEntitlementsTests, StubEntitlementsTransport, Data, HTTPURLResponse, Int, URLRequest, throws

### Community 719 - ".capture"
Cohesion: 0.27
Nodes (3): SentieroStatisticsUITests, Int, String

### Community 721 - "RequiresFullAccessModifier"
Cohesion: 0.24
Nodes (7): FullAccessGate, RequiresFullAccessModifier, PaywallContext, String, View, Void, View

### Community 722 - ".parseDecimal"
Cohesion: 0.24
Nodes (4): E2EProtectionRemovedUITests, String, XCUIDevice, XCUIElement

### Community 723 - ".write"
Cohesion: 0.33
Nodes (6): ImportLimits, BigDecimal, Duration, Instant, Set, String

### Community 726 - ".matches"
Cohesion: 0.29
Nodes (5): IdTokenNonceValidator, Boolean, String, NonceFactory, NoncePair

### Community 727 - "SplitMix64"
Cohesion: 0.32
Nodes (6): BankDraftAccounts, Account, BankAccountEvidence, BankDraftItem, BankInboxSnapshot, UUID

### Community 728 - "Decimal"
Cohesion: 0.36
Nodes (3): Decimal, String, AccountBalanceTests

### Community 729 - "StoreHomeBannerView"
Cohesion: 0.36
Nodes (4): AuthField, LoginView, String, UIKeyboardType

### Community 731 - "FullAccessGate"
Cohesion: 0.44
Nodes (4): FullAccessGate, Boolean, StateFlow, PaywallContext

### Community 732 - "AndroidClockProvider"
Cohesion: 0.18
Nodes (9): Entry, IdTokenNonceCheckTests, LastLoginMethodStoreTests, NonceFactoryTests, NonceFixtureBundleMarker, RelayHintPolicyTests, Any, String (+1 more)

### Community 733 - "RowInteropTest"
Cohesion: 0.34
Nodes (12): ClockCase, HashCase, HttpDateCase, PolicyCase, RawAnchor, RawClockState, RemainingCase, Int (+4 more)

### Community 734 - "GoogleSignInCoordinator.swift"
Cohesion: 0.29
Nodes (7): 4. Modelli Dati, Account, Budget, Category, FormatterCache (performance), Goal (Obiettivo di risparmio), Transaction

### Community 735 - "CodingKeys"
Cohesion: 0.36
Nodes (5): ServerTimeFetching, SupabaseServerTimeClient, String, TimeInterval, URLSession

### Community 736 - "CodingKeys"
Cohesion: 0.37
Nodes (3): BankInboxSheet, BankDraftItem, Transaction

### Community 738 - "MovementSectionTest"
Cohesion: 0.32
Nodes (4): Int, Long, ZoneId, MovementSectionTest

### Community 739 - "MoneyTrackerApp.swift"
Cohesion: 0.29
Nodes (6): Commissione Suprema — ramo notte-lancio — 2026-12-02 (notte), Difetti trovati e corretti dal collaudatore, Esiti della suite (numeri veri), Ricollaudo dei difetti del primo collaudo, Rischi noti, Voti finali (dopo 1 giro di correzioni)

### Community 742 - "BankInboxStoreAndroidTest"
Cohesion: 0.29
Nodes (4): ImportCommissioneGiro2Tests, JournalFailure, ImportFile, String

### Community 744 - "FilterChip"
Cohesion: 0.33
Nodes (5): RecurringSeriesDetailView, RecurringSeries, SplitDeletion, String, Transaction

### Community 745 - ".makeGate"
Cohesion: 0.32
Nodes (3): PlannedExpenseSwipeUITests, String, XCUIDevice

### Community 746 - "RegisterWalletTransactionIntent"
Cohesion: 0.43
Nodes (4): AccountBalanceCache, Account, Decimal, PersistentIdentifier

### Community 747 - "StubSyncCoordinator"
Cohesion: 0.33
Nodes (6): Jdbc, Any, List, Map, String, MigrationStressTest

### Community 748 - ".parseJson"
Cohesion: 0.33
Nodes (4): BankProfilesLoader, BankProfile, List, String

### Community 749 - "HttpServerTimeFetcher"
Cohesion: 0.47
Nodes (3): HttpServerTimeFetcher, Long, ServerTimeFetcher

### Community 750 - "WhatIfSheet"
Cohesion: 0.29
Nodes (3): QuietSync, Set, UUID

### Community 752 - "OverduePlannedUiTest"
Cohesion: 0.33
Nodes (5): CacheInvalidationTests, Calendar, Date, Int, ModelContainer

### Community 753 - "StoreConfig"
Cohesion: 0.40
Nodes (4): Boolean, Long, String, StoreConfig

### Community 754 - ".buildMonthlyStart"
Cohesion: 0.57
Nodes (4): LocalDate, Locale, YearMonth, NotificationTexts

### Community 757 - "TransactionFormKind"
Cohesion: 0.20
Nodes (5): Boolean, ImportTransactionSnapshot, Instant, transactionDigest(), TransactionRecord

### Community 760 - "21. S-83n · Memoria esercenti (nome personalizzato + categoria)"
Cohesion: 0.33
Nodes (5): RegisterWalletTransactionIntent, IntentAuthenticationPolicy, IntentResult, LocalizedStringResource, String

### Community 761 - "Type.kt"
Cohesion: 0.21
Nodes (10): Boolean, List, Modifier, Occurrence, SplitIndex, String, MovementSectionTotals, MovementTotalsBlock() (+2 more)

### Community 769 - "AccountBalanceCache"
Cohesion: 0.15
Nodes (9): DecimalPersistenceTests, Decimal, String, DemoDataSeederTests, Schema, OverduePlannedMovementsTests, Calendar, Date (+1 more)

### Community 770 - "RevealableSecureFieldTests.swift"
Cohesion: 0.33
Nodes (3): ScenePhase, RevealableSecureFieldTests, String

### Community 771 - "SignUpView"
Cohesion: 0.39
Nodes (5): List, String, ZoneId, RecurringSeries, RecurringSeriesDetector

### Community 772 - "RegisterWalletTransactionIntent"
Cohesion: 0.17
Nodes (8): Issue, concurrentActivation, failed, incorrectSecret, offline, LocalizedStringKey, PolishR16LocalizationTests, SiriAndAccountNotifR13Tests

### Community 773 - "MarkForReimbursementSheet"
Cohesion: 0.27
Nodes (6): BankExistingTransactionMatcher, BankDraftItem, Decimal, ExistingTxForDedup, Int64, Transaction

### Community 774 - "MarkForReimbursementSheet"
Cohesion: 0.18
Nodes (10): Action, delete, edit, skipMonth, terminate, Scope, all, following (+2 more)

### Community 776 - "TransactionsSecondaryChips"
Cohesion: 0.40
Nodes (5): 0.1 Filtro generico · revisione del 2026-12-04, Casi di accettazione aggiuntivi, Doppioni, aggiornamenti e storni, Interpretazione ed esiti, Regole per i campi

### Community 777 - "OverdueEndOfMonthTests"
Cohesion: 0.12
Nodes (15): OverdueConfirmDelay, endOfMonth, nextDay, nextMonth, oneWeek, threeDays, RescheduleDateSheet, Calendar (+7 more)

### Community 778 - "UploadMode"
Cohesion: 0.33
Nodes (6): 5. Design System (Theme.swift), App Icon (Assets.xcassets/AppIcon.appiconset), Componenti riutilizzabili, Modalità chiara e scura, Palette colori — «Sentiero», Spacing

### Community 780 - ".checkFixedExpenseSwipe"
Cohesion: 0.25
Nodes (4): ImportReadOnlyGuardTests, StubCoordinator, Set, UUID

### Community 781 - "SplitFormUnitTests"
Cohesion: 0.32
Nodes (4): Instant, Int, ZoneId, RecurringSeriesDetectorTest

### Community 782 - "OverduePlannedMovementsTest"
Cohesion: 0.18
Nodes (10): CodingKeys, cases, keyHex, nonceHex, plaintext, rows, sealed, splitRows (+2 more)

### Community 783 - "HabitsView"
Cohesion: 0.33
Nodes (6): HabitsView, SeriesCache, Int, RecurringSeries, String, Transaction

### Community 784 - "OverduePlannedUiTest"
Cohesion: 0.29
Nodes (3): StorePolicyTests, LocalTrialAnchor, TrialRemainingDisplay

### Community 785 - "AccountOrderingR14Test"
Cohesion: 0.22
Nodes (7): BackupEntry, ImportStorageConstants, Context, Int, List, Long, parseBackupTimestampMillis()

### Community 786 - "SocialLogin"
Cohesion: 0.36
Nodes (3): JsonObject, List, RowInteropTest

### Community 788 - ".migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData"
Cohesion: 0.10
Nodes (14): Migration3To4InstrumentedTest, SplitParticipantSnapshot, SplitPaymentSnapshot, SplitSnapshot, SplitTxSnapshot, SplitConsumersTest, SplitCreditListTest, SplitDeletionTest (+6 more)

### Community 789 - "TrailView"
Cohesion: 0.19
Nodes (19): AuthActions, AuthButton(), AuthErrorText(), AuthField(), AuthFlow(), AuthStep, Boolean, KeyboardType (+11 more)

### Community 790 - "AddGoalView"
Cohesion: 0.53
Nodes (4): AccountOrderConfig, Date, String, UUID

### Community 791 - ".buildMonthlyStart"
Cohesion: 0.24
Nodes (8): BootReceiver, Kind, Boolean, Context, Intent, Notifier, ReminderReceiver, BroadcastReceiver

### Community 794 - "Type.kt"
Cohesion: 0.20
Nodes (10): 23.1 Mandato e stato di partenza, 23.2 Divisione del lavoro, 23.3 Confini e condizioni di arresto, 23.4 Comandi di verifica e consegna alla prossima IA, 23.5 Stato implementato · identità, autorizzazioni e conferma ripetuta, 23.6 Stato implementato · valuta, strumento e dati da oscurare, 23.7 Prerequisito · giroconti manuali, 23.8 Stato implementato · giroconti dalla cassetta bancaria (+2 more)

### Community 795 - "UploadMode"
Cohesion: 0.40
Nodes (5): UploadMode, incremental, migrationCopy, migrationPreflight, migrationReconcile

### Community 796 - "E2EMigrationTransportInstrumentedTest"
Cohesion: 0.25
Nodes (5): UserDefaults, BiometricAuthenticating, DeferredAuthenticator, CheckedContinuation, Never

### Community 798 - "acquire"
Cohesion: 0.67
Nodes (3): acquire(), Window, Owners

### Community 799 - "StoreSettingsSection"
Cohesion: 0.33
Nodes (9): AccountMismatch, AlreadyLinked, Rejected, RetryableError, ServerEntitlementResponse, StoreHttpTransport, UrlConnectionStoreTransport, Verified (+1 more)

### Community 800 - ".exchange"
Cohesion: 0.20
Nodes (7): BankHomeBannerView, BankMerchantMemorySheet, BankSettingsSection, BankSetupGuideSheet, Int, LocalizedStringKey, Void

### Community 801 - "FuturePlannedRulesTest"
Cohesion: 0.33
Nodes (4): AccountNotificationLinkStore, String, UserDefaults, UUID

### Community 802 - "ListSortingTests"
Cohesion: 0.18
Nodes (7): IntentContainer, ModelContainer, CheckBalanceIntentTests, ModelConfiguration, ListSortingTests, SchemaMigrationTests, UUID

### Community 803 - "KeychainStoreCache"
Cohesion: 0.24
Nodes (4): KeychainStoreCache, LiveSystemClockProvider, String, TimeInterval

### Community 806 - "AddTransferView"
Cohesion: 0.24
Nodes (6): AddTransferView, Account, Binding, Date, String, Transaction

### Community 807 - "SplitPersistenceTests"
Cohesion: 0.40
Nodes (3): SplitPersistenceTests, Decimal, String

### Community 810 - ".expectPaywall"
Cohesion: 0.50
Nodes (4): 2026-12-03 · Dialoghi guidati e saldo conti in Siri (S-83siri), 2026-12-04 16:50 · S-83 include la memoria di sistema, 2026-12-04 · Conferma esplicita dei giroconti bancari (S-83), 2026-12-04 · Giroconti come un solo movimento (S-83)

### Community 811 - "OverdueEndOfMonthTests"
Cohesion: 0.28
Nodes (5): OverdueEndOfMonthTests, Calendar, Date, Int, String

### Community 812 - "AddTransactionDoneToggleTests"
Cohesion: 0.36
Nodes (4): AddTransactionDoneToggleTests, Calendar, Date, Int

### Community 814 - "SplitFormUnitTests"
Cohesion: 0.16
Nodes (13): Split, SplitParticipant, Date, Decimal, Int, SplitParticipantSnapshot, String, UUID (+5 more)

### Community 815 - ".hasActiveVaultKey"
Cohesion: 0.40
Nodes (3): InMemoryRemote, String, UUID

### Community 816 - ".cleanupLegacyMonthlyReportIfNeeded"
Cohesion: 0.09
Nodes (21): App, AppShortcut, AppShortcutsProvider, FileProtectionType, MoneyTrackerShortcuts, applyFileProtection(), MoneyTrackerApp, RootView (+13 more)

### Community 817 - "Fixture"
Cohesion: 0.36
Nodes (7): Fixture, InMemoryRemote, ModelContainer, ModelContext, String, SyncService, UserDefaults

### Community 818 - "Scalar"
Cohesion: 0.25
Nodes (7): Scalar, bool, null, number, text, Decimal, Decoder

### Community 819 - ".seed"
Cohesion: 0.48
Nodes (3): refund, DemoDataSeeder, ModelContext

### Community 820 - "FilterChip"
Cohesion: 0.33
Nodes (6): FilterChip, Style, advanced, primary, secondary, Void

### Community 821 - "AddGoalView"
Cohesion: 0.36
Nodes (5): AddGoalView, GoalRow, Date, Goal, String

### Community 823 - ".fullExportMatchesFixtureAndSurvivesJsonRoundTrip"
Cohesion: 0.43
Nodes (4): BackupExportTests, Date, Decimal, String

### Community 824 - ".forceReset"
Cohesion: 0.53
Nodes (3): DemoSeeder, Instant, ZoneId

### Community 825 - ".loadFromUri"
Cohesion: 0.60
Nodes (3): ByteArray, Context, Uri

### Community 826 - "MarkForReimbursementSheet"
Cohesion: 0.33
Nodes (4): MarkForReimbursementSheet, SplitEditorEvaluation, String, Transaction

### Community 830 - ".observeTransactionUpdates"
Cohesion: 0.40
Nodes (4): MainActor, Never, Task, Void

### Community 835 - "Failure"
Cohesion: 0.67
Nodes (3): Failure, decodedOnMainThread, encodedOnMainThread

## Knowledge Gaps
- **1991 isolated node(s):** `backup.sh script`, `esegui.sh script`, `CHROME_PATH`, `require`, `AXE` (+1986 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **233 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Bool` connect `Community 102` to `Scope`, `CategoryManagementView & AddTransactionView`, `Ricorrenze — motore backfill & Intents dirty-tracking`, `E2EKeyStoreInstrumentedTest`, `.owns`, `SyncAccountLinkHttpTest`, `Community 5`, `Community 8`, `ObsoleteVaultURLProtocol`, `Community 10`, `Community 9`, `e2e-vectors.py`, `AddTransactionView.swift`, `Theme.kt`, `AddTransactionView.swift`, `RecurrenceCancelAndHomeUITests`, `Community 27`, `.testShowcaseScreens`, `Phase`, `VaultRemote.swift`, `E2EOperation`, `MovementRow`, `.testLiveSync`, `Fixture`, `RecurrenceOperationStatus`, `Type.kt`, `CategoryFlowUITests`, `ExportsTest`, `ImportSyncCoordinating`, `Community 61`, `SplitFilterPeopleUITests`, `SplitCreditSegment`, `ImportSupport.kt`, `Community 69`, `AccountType`, `.post`, `AuditLogger`, `.api`, `FakeServer`, `ImportJournal`, `PausingRemote`, `GatedRemote`, `AddTransactionForm.kt`, `AddSplitPaymentSheet`, `Community 103`, `Community 105`, `Community 106`, `QuietSync`, `Community 108`, `SpyLiveSyncCoordinator`, `Community 109`, `Community 111`, `Schema`, `Community 114`, `Community 119`, `.applySplitWrites`, `Phase`, `Community 123`, `Community 125`, `Community 126`, `Community 128`, `Community 129`, `ImportLimits`, `.failedJournalWriteClearsPreviousJournalAndWarnsNoUndo`, `Community 133`, `Community 134`, `Community 135`, `Community 136`, `QuietSync`, `MoneyTrackerApp.swift`, `9. Setup e Installazione`, `Community 140`, `SplitStore`, `Community 154`, `Community 159`, `UploadMode`, `SplitFormUnitTests`, `Community 170`, `BankNotificationModels.kt`, `Community 180`, `RecurrenceCalculator`, `HttpHostileServerTest`, `MovementSectionTotalsTest`, `FontRegistrationTests`, `PlayBillingGateway`, `TrustedClockState`, `SettingsView`, `.capture`, `StorePolicyTests.swift`, `TransactionsAdvancedFilterSheet`, `ScriptedApi`, `.dao`, `BankNotificationEngineTests.swift`, `.capture`, `RequiresFullAccessModifier`, `.parseDecimal`, `RecurringSeriesDetailView`, `MonthlyPlannedBalanceTests`, `SplitMix64`, `FormatterCache`, `StoreHomeBannerView`, `BankNotificationEngineTests.swift`, `AndroidClockProvider`, `RowInteropTest`, `CodingKeys`, `FilterChip`, `.makeGate`, `WhatIfSheet`, `21. S-83n · Memoria esercenti (nome personalizzato + categoria)`, `RevealableSecureFieldTests.swift`, `MarkForReimbursementSheet`, `OverdueEndOfMonthTests`, `.checkFixedExpenseSwipe`, `.isEnabled`, `UploadMode`, `E2EMigrationTransportInstrumentedTest`, `.exchange`, `FuturePlannedRulesTest`, `AddTransferView`, `SplitFormUnitTests`, `.hasActiveVaultKey`, `Decimal`, `.cleanupLegacyMonthlyReportIfNeeded`, `Scalar`, `.seed`, `README.md`, `MarkForReimbursementSheet`, `.resolve`, `StubSyncCoordinator`, `.canTogglePlanned`, `ShareSheet`, `AccountBalanceCache`, `HttpSupabaseApiTest`, `Row`, `RecurrenceEditorSheet`, `RecurringRuleEntity`, `categoryLabel`, `RecurringMaterializerTests`, `.rule`, `SyncMapperTest`, `SupabaseManager`, `9. Setup e Installazione`, `.ledger`, `HomeAccountOrder`, `1. Visione e Posizionamento`, `.tx`, `Type.kt`, `RecurringSeriesEditor`, `.rule`, `ExportsTest`, `riassunto.mjs`, `Mode`, `TxFilter`, `RecoveryKey`, `ApiException`, `FilterChip`, `MovementRow`, `RecurringSeriesDetailView`, `.plan`, `AuditLogView`, `.loginAndBothPushAndPullUseOnlyOriginalPlainCalls`, `Selection`, `SyncEngine.kt`, `SupabaseConfig.swift`, `.movement`, `FilterChip`, `MovementRow`, `CodingKeys`, `ios-strings-to-android.py`, `MoneyTrackerApp.swift`, `.bothClientsDecodeAllVaultRows`, `DaysRemainingPluralTests.swift`, `FilterChip`, `Fixture`, `applyFileProtection`, `DaysRemainingPluralTests.swift`, `Row`, `UploadMode`, `Failure`?**
  _High betweenness centrality (0.290) - this node is a cross-community bridge._
- **Why does `Text` connect `Community 164` to `Community 128`, `.rule`, `Community 11`, `TrailView`, `Community 154`, `Community 34`, `AddTransactionView.swift`, `Error`, `Community 48`, `FilterChip`, `start`, `FloatingTabBar`, `Color`, `ImportSyncCoordinating`, `Action`, `ShareSheet`, `ModelConfiguration`, `Community 67`, `.resolve`, `AddAccountView`, `Content`, `RecurringSeriesDetailView`, `Community 115`, `Community 116`, `Community 117`, `Community 119`, `Community 126`?**
  _High betweenness centrality (0.164) - this node is a cross-community bridge._
- **Why does `Double` connect `9. Setup e Installazione` to `Community 128`, `Community 136`, `Community 9`, `e2e-vectors.py`, `AddTransactionView.swift`, `SplitStore`, `Type.kt`, `.rule`, `MovementRow`, `Fixture`, `Error`, `Decimal`, `TxFilter`, `Color`, `FontRegistrationTests`, `.assertParity`, `Community 69`, `AddAccountView`, `ShareSheet`, `Selection`, `.dao`, `.movement`, `Decimal`, `QuickAdd.kt`, `FakeServer`, `Option`, `MoneyTrackerApp.swift`, `String`, `Community 102`, `.decode`, `Community 105`, `Community 107`, `Date`, `Community 116`, `Community 119`?**
  _High betweenness centrality (0.097) - this node is a cross-community bridge._
- **Are the 3 inferred relationships involving `Bool` (e.g. with `.groupID()` and `.select()`) actually correct?**
  _`Bool` has 3 INFERRED edges - model-reasoned connections that need verification._
- **Are the 165 inferred relationships involving `Text` (e.g. with `.pageHeaderStacksTitleAndActionsAtLargeFont()` and `.swipingRevealsBothActionsAndInvokesOnlyTheTappedButton()`) actually correct?**
  _`Text` has 165 INFERRED edges - model-reasoned connections that need verification._
- **What connects `backup.sh script`, `Cartella servita come "/" del sito: quella con index.html più vicina alla radice`, `(lingua dalla cartella, percorso senza cartella della lingua).` to the rest of the system?**
  _2039 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `CategoryManagementView & AddTransactionView` be split into smaller, more focused modules?**
  _Cohesion score 0.08194905869324474 - nodes in this community are weakly interconnected._