# Graph Report - MoneyTracker  (2026-12-30)

## Corpus Check
- 1149 files · ~1,356,644 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 17490 nodes · 43763 edges · 958 communities (683 shown, 275 thin omitted)
- Extraction: 90% EXTRACTED · 10% INFERRED · 0% AMBIGUOUS · INFERRED: 4268 edges (avg confidence: 0.8)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `985dc7f9`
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
- BankNotificationEngineTests
- .encodesAndDecodesEveryBatchOffMainThread
- BankInboxStoreAndroidTest
- .plan
- FilterChip
- .makeGate
- RegisterWalletTransactionIntent
- CacheInvalidationTests
- .parseJson
- HttpServerTimeFetcher
- WhatIfSheet
- HabitsView
- OverduePlannedUiTest
- ProjectionAndOverdueCacheTests
- .classify
- E2EMigratorGenerationTests.swift
- TrailView
- Phase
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
- .migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData
- .cleanupLegacyMonthlyReportIfNeeded
- MarkForReimbursementSheet
- SchemaMigration.swift
- TransactionsSecondaryChips
- OverdueEndOfMonthTests
- UploadMode
- SignUpView
- .checkFixedExpenseSwipe
- PlanningBudgetCard
- OverduePlannedMovementsTest
- FontRegistrationTests
- BankInboxStore.kt
- AccountOrderingR14Test
- SocialLogin
- movementOrderOnSameDay
- .migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData
- TrailView
- PrefsState
- .optionalDateEqual
- .world
- RecurrenceConfirmationStringsTest
- Type.kt
- IdTokenNonceValidator
- AccountOrderConfig
- SecureWindowProtectionTest
- acquire
- impresa.sh
- LoginView
- FuturePlannedRulesTest
- .plan
- KeychainStoreCache
- E2EMigratorGenerationTests.swift
- BudgetHeroFlipR11Test
- .tx
- SplitPersistenceTests
- AppVersionTest
- SplitCreditsActionsR12Test
- .expectPaywall
- Fixture
- fromParticipants
- Categories
- SplitFormUnitTests
- .loadFromUri
- NewFlowsR15UITests
- CodingKeys
- HomeHeroFooterStateTest
- .monthlyStartContent
- Phase
- .isAppleOnly
- installa-coci.sh
- SyncBaseline
- BankClassificationVectorsTests.swift
- .makeGate
- MarkForReimbursementSheet
- Categories
- TransferPresentationTest
- AccountSwipeRulesTest
- Phase
- FuturePlannedRulesTest
- CodingKeys
- .fallbackAccountName
- MemoryPanelTests
- .exchange
- .match
- SupabaseServerTimeClient
- HapticStyle
- E2EProtectionRemovedUiTest
- CategoryFlowUITests
- SQLite3
- .confirmAllButton
- .isAppleOnly
- .matches
- .confirmAllButton
- SplitMix64
- .roundTrip
- StoreConfig
- .isEnabled
- SplitProgressBar
- MonthlyStartNotificationTest
- .bankDraftsBlockSave
- .loadFromUri
- FuturePlannedRulesTest
- .make
- .seed
- .loadActiveJournal
- S-91 · Inventario completo di ciò che l'app fa (per impostare il tour)
- WalletOnlyModeAndMemoryTests
- Screen
- .parseDecimal
- BankNotificationConnectionTests
- .tokens
- OverdueEndOfMonthUiTest
- ShortcutSetupUiTest
- WhatIfHypothesis
- E2EProtectionRemovedUITests
- apple-jws.test.ts
- from
- .tokens
- AppIntent
- HomeHeroFooterStateTest
- .format
- BudgetHeroFlipR11UITests
- .seed
- handler.ts
- .loadActiveJournal
- ImportLimits
- WalletAssociationsUITests
- DeferredAuthenticator
- .measure
- Failure
- OverdueEndOfMonthTests
- StorePolicyTests
- Fixture
- QuietSync
- ImportEncodingTests
- .costs
- Movement
- BankClassificationVectorsTests
- QuietSync
- ImportPlanner.kt
- .authed
- S-91 · Tour e guida — SPECIFICA FINALE (approvata da Matteo il 2026-12-09)
- Categories
- .tx
- open
- QA / STATO — missione «app impeccabile» (iniziata 2026-12-10 22:12)
- MemoryStoreError
- TrailRefresh
- .seed
- CodingKeys
- Plan
- .loadFromUri
- STRESS TEST TOTALE 360° — 2026-12-10 (mandato di Matteo, lavoro autonomo)
- DisplayRoundingTest
- installa-coci-android.sh
- FuturePlannedRulesTest
- .plan
- StubSyncCoordinator
- TransactionsAdvancedFilterSheet
- 9. Setup e Installazione
- ExportsTest
- QuietSync
- BUGS.md
- matrix.sh
- AppOpenMonthTest
- OutsideTapUITests
- .forceReset
- .migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData
- Failure
- SplitReminderPlannerTest
- CategoryFlowUITests
- BudgetHeroFlipR11UITests
- GuidePrimiPassiPanel
- UploadMode
- AccountOrderConfig
- MoneyRoundingTests
- toSnapshot
- .evaluate
- StoreConfig
- BankNotificationConnectionTests
- .fade
- FabMenuState.swift
- CategoryClassifying
- BankFeatureFlags.swift
- README.md
- BlockReason
- Decimal
- OverduePlannedMovementsTests
- BudgetHeroFlipR11UITests
- OutsideTapUITests
- MemoryEvidenceKind
- ExportsTest
- .isAppleOnly
- .confirmAllButton
- AddBudgetView
- MemoryHistoryReader
- .isEnabled
- BankNotificationConnectionTests
- GoalRecord
- SplitConsumersTest
- SplitStore
- README.md

## God Nodes (most connected - your core abstractions)
1. `String` - 2938 edges
2. `Bool` - 830 edges
3. `Foundation` - 296 edges
4. `Text` - 244 edges
5. `Row` - 167 edges
6. `SwiftData` - 161 edges
7. `Testing` - 157 edges
8. `MoneyTracker` - 157 edges
9. `TransactionEntity` - 145 edges
10. `URL` - 143 edges

## Surprising Connections (you probably didn't know these)
- `BankInboxModal()` --references--> `linkAccountToSource`  [EXTRACTED]
  03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/banknotif/ui/BankNotifUi.kt → MoneyTrackerTests/BankAssociationVectorsTests.swift
- `ChangePasswordFixture` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/Auth/ChangePasswordView.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt
- `BankFeatureFlags` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/BankNotifications/BankFeatureFlags.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt
- `pauseE2ESync()` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/Sync/SyncService+E2E.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt
- `Motion` --references--> `Bool`  [EXTRACTED]
  MoneyTracker/Views/Components/Motion.swift → 03_CODICE/bucktrail-android/app/src/main/java/com/bucktrail/android/data/importer/ExactJsonParser.kt

## Import Cycles
- None detected.

## Communities (958 total, 275 thin omitted)

### Community 0 - "CategoryManagementView & AddTransactionView"
Cohesion: 0.10
Nodes (21): AmountMatch, approx, exact, BankSingleTransferHint, cardSettlement, learnedPair, BankTransferAmbiguousChoice, BankTransferDraft (+13 more)

### Community 1 - "Ricorrenze — motore backfill & Intents dirty-tracking"
Cohesion: 0.05
Nodes (44): Bool, MemoryAccountSuggestion, LAContextAuthenticator, Date, MemoryEdgePayload, MemoryEdgeState, assumed, observed (+36 more)

### Community 2 - "Sync/ricorrenze — file sorgente del checkpoint settembre 2026"
Cohesion: 0.05
Nodes (43): 0. Regole comuni a tutti i task, Cosa cambia per l'utente, Cosa cambia per l'utente, Cosa cambia per l'utente, Cosa cambia per l'utente, Cosa cambia per l'utente, Decisioni tecniche, Domande per Matteo (non decise dall'architetto) (+35 more)

### Community 3 - "Schema Migration V1→V2 (Decimal precision)"
Cohesion: 0.12
Nodes (28): SplitInvalidReason, duplicateParticipantId, duplicateSplitForExpense, ineligibleExpense, invalidExpenseAmount, invalidMode, invalidOwedSum, invalidParticipantOwed (+20 more)

### Community 4 - "Supabase DTOs (SBAccount/SBBudget/SBGoal/SBTransaction)"
Cohesion: 0.08
Nodes (35): BankIdentifier, BankInboxCodec, BankAccountLink, BankInboxSnapshot, JsonObject, BankCardLink, BankDraftStatus, BankIgnoreHit (+27 more)

### Community 5 - "Community 5"
Cohesion: 0.08
Nodes (16): FutureTransactionPlannedUITests, Int, NavigationStressUITests, PlannedExpenseSwipeUITests, XCUIDevice, XCUIElement, PersonaUITests, RecurrenceCancelAndHomeUITests (+8 more)

### Community 6 - "AppIntents — Tocco posteriore/Siri (AddExpenseIntent)"
Cohesion: 0.09
Nodes (17): ImportStreamingS71s2Test, InMemoryImportStore, Any, Boolean, ByteArray, File, ImportApplier, ImportJournal (+9 more)

### Community 7 - "Supabase CodingKeys (snake_case mapping)"
Cohesion: 0.07
Nodes (11): SessionStore, KeystoreSessionStore, SecretKey, ErrorKind, fromJson(), Long, Unit, Response (+3 more)

### Community 8 - "Community 8"
Cohesion: 0.14
Nodes (7): MemoryStore, Int, Int32, Int64, T, Void, OpaquePointer

### Community 9 - "Community 9"
Cohesion: 0.09
Nodes (28): RecurrenceContextMenu, RecurrenceSelection, Occurrence, Self, Transaction, Void, View, TransactionsSearchField (+20 more)

### Community 10 - "Community 10"
Cohesion: 0.08
Nodes (28): HomeAccountSortMode, DashboardView, HomeAccountOrderSheet, ProjectionCache, Account, BalanceTrail, Binding, Calendar (+20 more)

### Community 11 - "Community 11"
Cohesion: 0.09
Nodes (13): ImportAppSnapshot, Boolean, ImportSplitsS88bTest, Boolean, ByteArray, E, File, ImportFile (+5 more)

### Community 12 - "Community 12"
Cohesion: 0.04
Nodes (47): 0. Indice, 10.1 Tabella, 10.2 `TrustedClock` (logica pura + adattatori), 10. Anti-frode, 11. Offline, acquisti in sospeso, Ask to Buy, 12. Utenti già esistenti al lancio, 13. Prezzi, tasse, quanto incassa Matteo, 14.1 Schermate (iOS `MoneyTracker/Store/Views/`, Android `store/ui/`; mockup S-92m, colori `[?]` Matteo S-92c) (+39 more)

### Community 15 - "Community 15"
Cohesion: 0.20
Nodes (9): a) Diagnosi: perché oggi le ricorrenti "non compaiono", b) Modello dati, c) Algoritmi, d) Eccezioni (`Domain/RecurringSeriesEditor.swift`, `@MainActor`), Domande per Matteo, e) Viste (solo interfaccia dati, la grafica la fa l'impresa grafica sul mockup), f) Test (Swift Testing, `@Suite`, container in memoria `SchemaV3`), g) Sotto-task (ordine obbligato) (+1 more)

### Community 16 - "SettingsView — biometria, export, GDPR"
Cohesion: 0.04
Nodes (55): UUID, parseUuidOrNull(), accountSnapshot(), budgetSnapshot(), byUuid(), categorySnapshot(), goalSnapshot(), ImportApplyResult (+47 more)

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
Nodes (37): data, Codable, DiskSpaceProvider, AccountRecord, BackupEntry, BudgetRecord, CategoryRecord, GoalRecord (+29 more)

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
Cohesion: 0.07
Nodes (32): AccessEvaluation, AccessState, expired, full, loading, notStarted, trial, EntitlementInputs (+24 more)

### Community 35 - "RecurrenceCalculator"
Cohesion: 0.06
Nodes (43): Action, delete, edit, skipMonth, terminate, RecurrenceOperationStatus, RecurringSeriesEditor, Scope (+35 more)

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
Cohesion: 0.03
Nodes (61): 10. Changelog, v1 (inverno 2025) — Base, v2 (primavera 2026) — Feature complete, v3.10 (settembre 2026) — Tre bug critici: Tocco posteriore che "sparisce", perdita dati al login, ricorrenze arretrate, v3.11 (novembre 2026) — Redesign «Sentiero», step 0: rimozione del tour, v3.12 (novembre 2026) — Redesign «Sentiero», step 1: token, font, dark mode, v3.13 (novembre 2026) — Redesign «Sentiero», step 2–12: componenti, tab bar, Home, Movimenti, Impostazioni (S-2…S-5, S-9, S-12), v3.14 (novembre 2026) — Ricorrenze a serie virtuali (S-13) — cambio di schema, sync e modello dati (+53 more)

### Community 40 - "Community 40"
Cohesion: 0.09
Nodes (22): 6. Funzionalità Implementate, Aggiunta Transazione (AddTransactionView), Android (`03_CODICE/bucktrail-android`), Biometria (Auth/), Budget (BudgetView), Conti (AccountsView), Haptic Feedback, Home (DashboardView) (+14 more)

### Community 42 - "RecurrenceOperationStatus"
Cohesion: 0.12
Nodes (23): JVal, array, bool, null, number, object, string, MiniJSONParser (+15 more)

### Community 43 - "Community 43"
Cohesion: 0.11
Nodes (17): 1. Profili (@bucktrailapp), 2. Caption per format (primo blocco), 3. Scheda App Store, 4. Landing, Aggiornamento lancio mobile · testi approvati il 20/11, Bucktrail — testi social, App Store, landing (v1), Dubbi per Matteo, English (+9 more)

### Community 44 - "Community 44"
Cohesion: 0.14
Nodes (13): ByteArray, RecoveryKey, CryptoException, Failure, ByteArray, Int, T, UUID (+5 more)

### Community 45 - "AddTransactionView"
Cohesion: 0.36
Nodes (5): hero(), html(), Prima slide / copertina: scura, di impatto. alto=1350 (carosello 4:5) o 1920 (co, slide_app(), slide_fine()

### Community 46 - "Community 46"
Cohesion: 0.17
Nodes (11): dependencies, axe-core, gremlins.js, lighthouse, pixelmatch, playwright, pngjs, description (+3 more)

### Community 48 - "Community 48"
Cohesion: 0.04
Nodes (74): BankDraftEditorDialog(), DraftTransferAccount(), BankAccountAssociation, BankDraftItem, Boolean, List, Set, RecordedBankTransfer (+66 more)

### Community 49 - "Community 49"
Cohesion: 0.12
Nodes (15): IDRow, PlainRemote, Encoder, KeyPath, Row, Set, SupabaseClient, UUID (+7 more)

### Community 50 - "Community 50"
Cohesion: 0.38
Nodes (9): esegui_json(), limita(), main(), peso_locale_kb(), Path, radice(), Interpolazione lineare a tratti: punti = [(x, voto), ...] con x crescente., Peso della home: HTML + risorse locali che richiama (stima senza browser). (+1 more)

### Community 51 - "Community 51"
Cohesion: 0.11
Nodes (18): 11. Workflow Checkpoint, 1. Visione e Posizionamento, 2. Stack Tecnico e Architettura, 3. Struttura del Progetto, 7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»), 8. Roadmap, Bug risolti (sessioni precedenti), Cosa funziona bene (+10 more)

### Community 55 - "Community 55"
Cohesion: 0.22
Nodes (8): 1. Il progetto, 2. La squadra, 3. Frasi-comando (uguali con ogni IA: le skill sono in `.agents/skills/`), 4. Turni e lavoro in parallelo (reparti + «riunione»), 5. Lettura a strati (per risparmiare crediti), 6. Regole ferree, 7. Cartelle e nomi, REGOLAMENTO DI CANTIERE — MoneyTracker

### Community 56 - "Community 56"
Cohesion: 0.02
Nodes (86): 2026-11-16 · Riferimenti S-6/S-7/S-8 (Matteo), 2026-11-17 · Nessun premium in abbonamento, 2026-11-17 · Nome utente dei profili social: @bucktrailapp, 2026-11-17 · Regola permanente del progetto SOCIAL, 2026-11-17 · Social prima di Apple Developer Program, 2026-11-17 · Social senza elementi personali; video in IA in valutazione, 2026-11-17 · Soglie del segnale di interesse (✅ CONFERMATE da Matteo il 2026-11-17, cifre comprese: 40 iscritti, 200 visite, 5%, 5 commenti — non si spostano più) — SC-1b, 2026-11-17 · TikTok: account personale, senza musica (+78 more)

### Community 58 - "PianificaView"
Cohesion: 0.12
Nodes (14): EvidenceKind, MemoryEvent, MemoryHistoryEntry, MemoryLink, MemoryService, MemoryPanelTest, Boolean, ByteArray (+6 more)

### Community 59 - "Community 59"
Cohesion: 0.50
Nodes (7): candidati(), impronta(), leggi_fonti(), magazzino(), main(), Path, scrivi_fonti()

### Community 61 - "Community 61"
Cohesion: 0.13
Nodes (27): add(), app_frame(), blink(), build_audio(), camera(), covered(), flying_note(), font() (+19 more)

### Community 63 - "Community 63"
Cohesion: 0.09
Nodes (19): Backoff, Idle, ImportSyncStateRollback, Boolean, E2EController, Flow, Int, Job (+11 more)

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
Cohesion: 0.05
Nodes (12): PlannedExpenseSwipeUiTest, BucktrailDao, Boolean, com, Flow, List, Long, AccountOrderConfigEntity (+4 more)

### Community 68 - "Community 68"
Cohesion: 0.12
Nodes (42): bars(), before_after(), cards(), chips(), col(), concept(), cover_founder(), curve() (+34 more)

### Community 69 - "Community 69"
Cohesion: 0.17
Nodes (20): BankDraftConfirmationService, BankTransferConversionUndoToken, Account, BankDraftAccounts, BankDraftItem, BankTransferPair, Category, Date (+12 more)

### Community 70 - "AccountType"
Cohesion: 0.13
Nodes (18): E2EMigratorTests, Fixture, Interrupted, Remote, E2EMigrationMarker, E2EMigrator, E2EVerifier, Int (+10 more)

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
Cohesion: 0.22
Nodes (13): Bar, BigDecimal, List, SplitIndex, YearMonth, ZoneId, Labels, Line (+5 more)

### Community 77 - "Community 77"
Cohesion: 0.04
Nodes (55): GuideAnchorID, accountsFirstRow, accountsHeroCard, accountsOrderButton, addTxAmountField, addTxCategoryRow, addTxDateRow, addTxFixedToggle (+47 more)

### Community 78 - "Community 78"
Cohesion: 0.40
Nodes (4): Come si costruisce, Dettaglio, MAPPA DEL CANTIERE — dove sta tutto, Social · backup novembre 2026

### Community 79 - "Community 79"
Cohesion: 0.11
Nodes (18): ✅ 2026-12-15 13:43 · App provata e sito pubblicato (Matteo), ANDROID: card Sentiero compatta — in pausa (Matteo, 2026-12-11: ora non gli importa), BUCKTRAIL PERSONALE (2026-12-03), Bucktrail sull'iPhone di Marta (installata il 2026-12-12 10:14), Comando Siri «Bilancio Sentiero» (nome vecchio, quando vuoi), Da fare, DECISIONE: accesso con Apple e Google (S-89), E2E · Protezione avanzata: promemoria (2026-11-27) (+10 more)

### Community 81 - "AuditLogger"
Cohesion: 0.07
Nodes (47): BankAccountAssociation, BankAccountAssociationResolver, BankAccountEvidence, BankAccountIdentifierKind, account, alias, card, sourceOnly (+39 more)

### Community 82 - "Community 82"
Cohesion: 0.50
Nodes (3): Dettaglio tentativi, Modifiche automatiche, Report notturno MoneyTracker — 25/07/2026

### Community 85 - "Community 85"
Cohesion: 0.11
Nodes (17): APPROVAZIONI DEL COMMITTENTE, S-14 · confronto mese su mese · ritirate — Matteo 2026-11-16 (S-31), S-14 · formulazione percentuali italiana · ritirate — Matteo 2026-11-16 (S-31), S-30 · Categoria dall’ultima volta · ✅ traduzioni approvate da Matteo 2026-11-16, S-50p · Sito: FAQ sicurezza (IT/EN) e informativa privacy con la Protezione avanzata · ✅ Matteo 2026-11-26 18:23 (operaio, 2026-11-26), S-50v · Privacy dell'app (it/en) · ✅ Matteo 2026-11-26 18:23 (redattore, 2026-11-26), S-50x · Privacy: email dell'account inviate tramite Brevo · ✅ Matteo 2026-11-26 18:54 (capocantiere, 2026-11-26 18:52), S-50y · Meta description e hreflang del sito · ✅ Matteo 2026-11-26 18:54 (redattore, 2026-11-26) (+9 more)

### Community 99 - "Community 99"
Cohesion: 0.04
Nodes (6): Foundation, MoneyTracker, MoneyTrackerTestsBundleToken, StoreKitTest, SwiftData, Testing

### Community 100 - "Community 100"
Cohesion: 0.15
Nodes (19): BudgetHeroSide, accounts, categories, BudgetHeroSideTotals, BudgetHeroSummary, Budget, Decimal, Int (+11 more)

### Community 101 - "Community 101"
Cohesion: 0.14
Nodes (13): Issue, concurrentActivation, failed, incorrectSecret, offline, LocalizedStringKey, E2EGateTests, E2EGate (+5 more)

### Community 102 - "Community 102"
Cohesion: 0.10
Nodes (29): BudgetDuplicateKey, DayKey, GoalDuplicateKey, ImportPlanner, RuleDuplicateKey, SplitPlan, Calendar, Date (+21 more)

### Community 103 - "Community 103"
Cohesion: 0.10
Nodes (16): DeleteConfirmationAlertModifier, DeleteConfirmationItem, Account, Binding, Budget, Category, Date, Decimal (+8 more)

### Community 104 - "Community 104"
Cohesion: 0.17
Nodes (11): BigDecimal, Boolean, java, List, Map, SplitIndex, WhatIfBaseline, WhatIfHypothesis (+3 more)

### Community 105 - "Community 105"
Cohesion: 0.10
Nodes (28): accountGroupDotColor(), accountGroupLabel(), AccountOrderPreviewRow(), AccountsOrderSheet(), CustomSortChip(), AccountCategoryGroup, BigDecimal, Boolean (+20 more)

### Community 106 - "Community 106"
Cohesion: 0.15
Nodes (13): Device, E2EDeadVaultKeyTests, E2EMigrationMarker, E2EMigrator, InMemoryRemote, ModelContainer, ModelContext, SyncService (+5 more)

### Community 107 - "Community 107"
Cohesion: 0.09
Nodes (18): BudgetData, Budgeting, GoalData, HeroSideTotals, HeroSummary, BigDecimal, Boolean, Collection (+10 more)

### Community 108 - "Community 108"
Cohesion: 0.14
Nodes (16): BankHomeBannerView, BankInboxSheet, BankMemoryProposal, MemoryRefreshInput, Account, BankDraftAccounts, BankDraftItem, BankTransferConversionUndoToken (+8 more)

### Community 109 - "Community 109"
Cohesion: 0.11
Nodes (18): Split, SplitParticipant, Date, Decimal, Int, SplitParticipantSnapshot, UUID, SplitIndex (+10 more)

### Community 110 - "Community 110"
Cohesion: 0.07
Nodes (27): 0. Indice, 10. Impatti per modulo, 11. Privacy e sicurezza, 12. Test, 13. Task (ramo `feature-valute` da `main`, dopo S-80 unito), 14. Rischi, 15. Domande per Matteo (con raccomandazione), 1. Obiettivo (+19 more)

### Community 111 - "Community 111"
Cohesion: 0.14
Nodes (13): E2ESettingsOffUITests, E2EUITests, Fixture, interrupted, locked, off, offline, priorAttempt (+5 more)

### Community 112 - "TxFilter"
Cohesion: 0.11
Nodes (9): E2EMigrationTransportInstrumentedTest, HttpSupabaseApi, Boolean, Int, java, JsonObject, List, Map (+1 more)

### Community 113 - "Schema"
Cohesion: 0.05
Nodes (38): BankLexicon, BankMovementKind, BankNotificationClassifier, BankMovementKind, Int, Set, UInt8, BankNotificationEngine (+30 more)

### Community 114 - "Community 114"
Cohesion: 0.06
Nodes (42): ComparisonResult, Key, BudgetSortKey, limit, name, usage, GoalSortKey, deadline (+34 more)

### Community 115 - "Community 115"
Cohesion: 0.08
Nodes (23): SplitIndex, SplitIndexCache, SplitPreferences, SplitSnapshotAdapter, Decimal, Int, Set, SplitPaymentSnapshot (+15 more)

### Community 116 - "Community 116"
Cohesion: 0.17
Nodes (10): ImportApplier, Date, Duration, ImportBackupStorage, ImportFile, ImportJournal, MainActor, ModelContainer (+2 more)

### Community 117 - "Community 117"
Cohesion: 0.04
Nodes (70): GuideBubblePlacement, above, auto, below, GuideCatalog, GuideChapterID, accounts, automations (+62 more)

### Community 118 - "Community 118"
Cohesion: 0.22
Nodes (12): AppleRevokeDeps, AppleRevokeEnv, AuthenticatedUser, decodeJwtPayload(), extractAppleSub(), handleAppleRevoke(), jsonResponse(), readBoundedText() (+4 more)

### Community 119 - "Community 119"
Cohesion: 0.06
Nodes (42): Dim, Fonts, Int, Typo, Font, Decimal, DSIcon, DSTransactionRow (+34 more)

### Community 121 - "Community 121"
Cohesion: 0.19
Nodes (11): Data, Int, SymmetricKey, UInt32, UUID, VaultCrypto, WrapPurpose, passphrase (+3 more)

### Community 122 - "Community 122"
Cohesion: 0.13
Nodes (12): BigDecimal, Boolean, Instant, Int, MutableList, SplitResult, SplitSnapshot, T (+4 more)

### Community 123 - "Community 123"
Cohesion: 0.04
Nodes (21): AmountScrambleTests, CJKDateFormatTests, Date, TrailSeriesIsolationTests, AuthWelcomeUITests, BankAccountCatalogUITests, E2EProtectionRemovedUITests, XCUIDevice (+13 more)

### Community 124 - "Community 124"
Cohesion: 0.12
Nodes (21): build(), deduplicateAndSortSplits(), foldNameCharacter(), isGraphemeExtend(), BigDecimal, Boolean, Int, List (+13 more)

### Community 125 - "Community 125"
Cohesion: 0.15
Nodes (14): SplitIndex, SplitPersonCreditItem, SplitPersonSummary, Calendar, Date, Decimal, Int, Set (+6 more)

### Community 126 - "Community 126"
Cohesion: 0.22
Nodes (11): Line, SplitPeopleView, SplitShareText, Date, Decimal, Int, SplitPersonCreditItem, SplitPersonSummary (+3 more)

### Community 127 - "Community 127"
Cohesion: 0.10
Nodes (14): E2EMigratorTest, expectError(), InterruptedMigration, E2EController, Int, MigrationRows, Snapshot, SyncService (+6 more)

### Community 128 - "Community 128"
Cohesion: 0.03
Nodes (70): Actions, BankConnectionControls, BankConnectionStatusLabel, BankNotificationConnection, Void, BankMerchantMemorySheet, BankReceptionToggle, BankSettingsSection (+62 more)

### Community 129 - "Community 129"
Cohesion: 0.09
Nodes (11): BankNotificationEnvelope, InMemoryStoreCache, AgedDataVolumeStressTests, BankInboxStoreTests, BankProfile, BankTransferDraftTests, BudgetHeroFlipR11Tests, DemoDataSeederTests (+3 more)

### Community 130 - "Community 130"
Cohesion: 0.13
Nodes (5): ImportInvalidRow, ImportReaderTest, BigDecimal, ByteArray, ImportReadError

### Community 131 - "Community 131"
Cohesion: 0.11
Nodes (19): RecurringRule, Date, Decimal, UUID, RecurrencePresentationCache, RuleKey, Date, DateInterval (+11 more)

### Community 132 - "Community 132"
Cohesion: 0.08
Nodes (30): BankCardLink, BankDraftItem, BankDraftStatus, confirmed, dismissed, incomplete, pending, BankIgnoreHit (+22 more)

### Community 133 - "Community 133"
Cohesion: 0.08
Nodes (36): ExactJSONParser, ExactJSONValue, array, bool, null, number, object, Data (+28 more)

### Community 134 - "Community 134"
Cohesion: 0.11
Nodes (17): Device, Server, SplitSyncTests, Decimal, Device, Int, ModelContainer, ModelContext (+9 more)

### Community 135 - "Community 135"
Cohesion: 0.12
Nodes (13): E2EMigratorCleanupTests, Fixture, Remote, E2EMigrationMarker, E2EMigrator, E2EVerifier, ModelContainer, ModelContext (+5 more)

### Community 136 - "Community 136"
Cohesion: 0.13
Nodes (13): AppCacheCleaner, CacheCleanupResult, CacheSizeFormatter, deduplicate(), forContext(), Boolean, Context, File (+5 more)

### Community 137 - "StatisticsView.swift"
Cohesion: 0.21
Nodes (9): ImportAccountLinkS71s1Tests, RecordingSync, State, ImportApplier, ImportFile, Int, ModelContainer, Set (+1 more)

### Community 138 - "MoneyTrackerApp.swift"
Cohesion: 0.09
Nodes (13): E2EDeadVaultCleanupRetryTest, Boolean, E2EDeadVaultKeyTest, OldClientTest, FixedAuth, Boolean, Collection, Int (+5 more)

### Community 139 - "Community 139"
Cohesion: 0.09
Nodes (18): Env, ImportSplitsS88Test, Boolean, ByteArray, E, File, ImportApplyResult, ImportAppSnapshot (+10 more)

### Community 140 - "Community 140"
Cohesion: 0.09
Nodes (19): AppEntity, AppEnum, DisplayRepresentation, EntityQuery, AddMovementIntent, IntentCategoryChoice, IntentCategoryChoiceQuery, MovementKind (+11 more)

### Community 144 - "Community 144"
Cohesion: 0.04
Nodes (46): 1. AISP registration in Italy (Banca d'Italia, art. 114-septies co. 2-bis TUB / D.Lgs. 11/2010), 2. Agent of a licensed AISP / "licence-as-a-service" / partner models, 3. eIDAS QWAC/QSealC certificates for direct PSD2 access, 4. Is an app that lets users access their OWN data an AIS? Technical-service-provider exclusion, on-device processing, 5. Screen scraping after the PSD2 RTS (Sept 2019), 6. PSD3 / PSR status (2026), 7. FiDA (Financial Data Access Regulation) status (2026), 8. CBI Globe and Italian bank API gateways — can individuals use them? (+38 more)

### Community 152 - "Community 152"
Cohesion: 0.08
Nodes (33): acceptsAppUnlock(), AppLockGate(), fragmentActivity(), Boolean, Int, LockOverlay(), Bundle, QuickAddActivity (+25 more)

### Community 154 - "Community 154"
Cohesion: 0.06
Nodes (37): BankExistingSingleSideTransferMatch, BankSingleTransferHint, BankInboxSheet, Account, BankDraftAccounts, BankDraftItem, BankTransferConversionUndoToken, BankTransferPair (+29 more)

### Community 157 - "Community 157"
Cohesion: 0.10
Nodes (13): BankInboxSnapshot, BankTransferPair, Boolean, List, Set, ownsDraft(), StoredMerchantMemory, MemoryService (+5 more)

### Community 159 - "Community 159"
Cohesion: 0.15
Nodes (12): FakeSyncRemote, ImportApplierTests, MockSyncCoordinator, Data, Date, Decimal, ImportBackupStorage, ModelContainer (+4 more)

### Community 161 - "Community 161"
Cohesion: 0.10
Nodes (29): BudgetSortKey, defaultBudgets(), defaultGoals(), defaultMovements(), GoalSortKey, BigDecimal, Boolean, K (+21 more)

### Community 164 - "Community 164"
Cohesion: 0.10
Nodes (46): ImportScreenUiTest, ImportMode, ImportEntityCounts, ImportFile, Text, ImportFlowState, Boolean, ImportAccountChoices() (+38 more)

### Community 165 - ".invalidateAll"
Cohesion: 0.29
Nodes (6): Caption, Instagram, Musica, Post 1 — Carosello «Ogni conto al suo posto» (v2), Slide (ordine di pubblicazione), TikTok

### Community 170 - "Community 170"
Cohesion: 0.07
Nodes (25): ImportSplitsS88cTests, NoopSync, Calendar, ImportFile, Int, Set, SplitSnapshot, UUID (+17 more)

### Community 172 - "Community 172"
Cohesion: 0.12
Nodes (32): Boolean, Flow, List, SplitIndex, LedgerState, Repository, Source, Card() (+24 more)

### Community 180 - "Community 180"
Cohesion: 0.07
Nodes (17): E2EKeyStoreInstrumentedTest, E2EKeyStore, E2ESecrets, ByteArray, E2EMigrationMarker, SecretKey, LocalDek, MigrationSecrets (+9 more)

### Community 181 - "ModelConfiguration"
Cohesion: 0.13
Nodes (14): Account, Budget, Category, Goal, ImportAccountSnapshot, ImportBudgetSnapshot, ImportCategorySnapshot, ImportGoalSnapshot (+6 more)

### Community 182 - "FloatingTabBar"
Cohesion: 0.08
Nodes (31): Long, SemanticsMatcher, MovementListLoadUiTest, categoryLabel(), android, androidxClick(), android, Boolean (+23 more)

### Community 184 - "7. Audit Qualità (Score: 7.2 / 10)"
Cohesion: 0.15
Nodes (12): 0. Indice, 10. Sync, 11. Android (parità), 12. i18n (7 lingue: it, en, de, es, fr, ja, zh-Hans), 13. Sicurezza (OWASP mobile, integrità dati), 15. Task (dopo Sentiero, ramo separato `feature-split`), 1. Obiettivo, 5. Stati e transizioni (+4 more)

### Community 185 - ".init"
Cohesion: 0.08
Nodes (24): Progetto SOCIAL (avviato 2026-11-17), S-10 [x] (2026-11-16: Commissione S-10, nessun difetto bloccante; 92 unit verdi; UI 42/45 nel run completo, i 3 falliti rilanciati singolarmente verdi; 2 voti 9 per commento obsoleto e sentence() lunga, corretti in 1748ef5 senza nuova valutazione) Verifica finale + Commissione Suprema, S-14 [x] Statistiche: confronto mese su mese — rimosso su richiesta di Matteo 2026-11-16, S-15 [x] Diagnosticare due test UI che non trovano il movimento appena salvato, S-38 [x] Commissione — pacchetto A (Codex): virtuali che ignorano filtri avanzati, date filtro personalizzato non salvate, conferma per «Salta mese/Termina…», «•••• €» fisso, detector ricalcolato a ogni render, set di ID regole in `movementList`, force-unwrap (RecurrenceControls:69, RecurringSeriesDetector:58-66), `RecurringMaterializer` duplica `snapshot`, tipo/selected ridondanti in `typeChips`., S-39 [x] Commissione — traduzioni (redattore): ~40 stringhe visibili in italiano in tutte le lingue (Settings, notifiche, Login/SignUp, AuditLog, Budget, filtri…), frasi composte a pezzi, chiavi doppie «Fine»/«Tipo». Poi approvazione Matteo., S-40 [x] Commissione — font fissi (Codex): ~200 `.font(.system(size:))` → token `DS.Typo.*` (Dynamic Type), `SectionLabel` incluso., S-41 [x] Home — spesa fissa singola nel mese di competenza (Matteo, 2026-11-20) (+16 more)

### Community 186 - "Color"
Cohesion: 0.13
Nodes (41): BudgetStatus(), CategoryIconBox(), CompactSplitRowBar(), dashedBorder(), defaultMinSize18(), DemoBanner(), EmptyState(), FilterChip() (+33 more)

### Community 188 - "Schema"
Cohesion: 0.10
Nodes (15): EntitlementRepository, AccessState, Activity, Boolean, FullAccessReason, Job, List, LocalTrialAnchor (+7 more)

### Community 189 - "Action"
Cohesion: 0.15
Nodes (25): add(), ActionBanner(), ActionTile(), BottomActionsRow(), HeaderCard(), InfoBanner(), KpiTile(), android (+17 more)

### Community 190 - "FontRegistrationTests"
Cohesion: 0.10
Nodes (29): Hasher, FilteredCache, ListCache, OverdueCardBorderShape, OverduePlannedCardBackground, OverduePlannedHeader, OverduePlannedMovements, OverduePlannedRow (+21 more)

### Community 191 - "SupabaseManager"
Cohesion: 0.38
Nodes (9): AUTH_PAGES, cacheHeader(), fetch(), handle(), json(), secure(), SECURITY, subscribe() (+1 more)

### Community 192 - "ShareSheet"
Cohesion: 0.22
Nodes (16): Conflict, DuplicateSame, Failed, Invalid, BankInboxSnapshot, BankInboxStore, Boolean, Int (+8 more)

### Community 193 - "MaterializationError"
Cohesion: 0.18
Nodes (8): Boolean, Int, JsonElement, JsonObject, Long, SyncFormatException, SyncMapper, DateTimeFormatter

### Community 194 - "LoginView"
Cohesion: 0.22
Nodes (8): attribution, button, campaign, fields, form, localPreview, msg, status

### Community 195 - "make"
Cohesion: 0.07
Nodes (29): 0. Richieste di Matteo (testo vincolante), 1. Sintesi e fattibilità, 2.1 Autorizzazione (primo passo della sessione), 2.2 File, 2.3 Decisioni tecniche (motivate), 2.4 Forma del tipo puro (indicativa, Codex può adattare i nomi), 2.5 Casi limite, 2.6 Localizzazione (chiave = testo italiano, come da convenzione; aggiungere in tutti e 7 i `.lproj`, incluso `it`) (+21 more)

### Community 196 - "HapticStyle"
Cohesion: 0.10
Nodes (11): ImportSplitsS88cTest, Boolean, E, File, ImportFile, Int, List, Snapshot (+3 more)

### Community 197 - ".invalidateAll"
Cohesion: 0.22
Nodes (9): ImportAccountSnapshot, ImportTransactionSnapshot, ImportPlannerTest, BigDecimal, ImportAppSnapshot, ImportFile, ImportOptions, Instant (+1 more)

### Community 198 - "RecurringRule"
Cohesion: 0.18
Nodes (10): Calcolo settimanale, Colonne dal 25/11/2026, Decisione sui format, Diario delle metriche social, Engagement rate, Post 1 · Instagram, Post 1 · TikTok, Post 2 · Instagram (+2 more)

### Community 199 - ".capture"
Cohesion: 0.11
Nodes (20): AccountDeletionFlow, AccountDeletionOutcome, completed, revocationFailedNeedsChoice, AccountProviderFormatter, AppleRevocationClient, AppleRevocationClientError, httpError (+12 more)

### Community 201 - "TransactionsAdvancedFilterSheet"
Cohesion: 0.03
Nodes (38): AppIntents, Auth, AuthenticationServices, GoogleSignIn, L(), GuideHelpButton, GuidePrimiPassiPanel, Account (+30 more)

### Community 202 - "DaysRemainingPluralTests.swift"
Cohesion: 0.06
Nodes (67): Hashable, EntityKind, account, budget, category, goal, recurringRule, split (+59 more)

### Community 204 - "MemorySyncState"
Cohesion: 0.31
Nodes (6): java, rollingMoney(), Char, Int, List, RecoveryKeyInputFormatter

### Community 205 - ".dao"
Cohesion: 0.18
Nodes (11): AddBudgetView, BudgetHistorySheet, BudgetRow, Account, Budget, Category, Date, Decimal (+3 more)

### Community 206 - ".materializeDue"
Cohesion: 0.12
Nodes (17): 10.3 Task, S-50a · Server finto e test del server finto (≈ 1 h), S-50b · Nucleo crittografico iOS + vettori (≈ 2 h), S-50c · Nucleo crittografico Android + vettori (≈ 1,5 h), S-50d · iOS: trasporto `SyncRemote` senza cambiare comportamento (≈ 2 h) → poi COLLAUDO BLOCCO 1, S-50e · iOS: vault, Keychain, server `mt_e2e`, gate (≈ 2 h), S-50f · Android: `VaultApi`, decoratore, Keystore, gate (≈ 2 h), S-50g · Interoperabilità delle righe iOS↔Android (≈ 1 h) (+9 more)

### Community 207 - "ProgrammedRuleCard"
Cohesion: 0.06
Nodes (53): LayoutRegressionTest, SemanticsMatcher, StressLedgerUiTest, AppData, budgetColor(), FitText(), Float, GuideEmptyStateView() (+45 more)

### Community 208 - ".build"
Cohesion: 0.08
Nodes (25): 0. Indice, 10. Impatti per modulo, 11.1 Unitari (iOS `ImportPlannerTests`, `ImportReaderTests`, `BackupExportTests`; Android equivalenti), 11.2 UI (XCUITest / Compose), 11.3 Sync, 11.4 Stress test (skill `stress-test`: dati e sync), 11. Test, 12. Task (ramo `feature-import` da `main`) (+17 more)

### Community 209 - "FilterChip"
Cohesion: 0.10
Nodes (25): accountEdge(), associationEdge(), bankLink(), BankLinkActivity, BankMemoryAdapter, BankMemoryLearning, jsonObject(), BankAccountLink (+17 more)

### Community 210 - "S-44 · Sicurezza dei dati — verifica sul codice (2026-11-24)"
Cohesion: 0.33
Nodes (5): Android, Cloud (Supabase, comune a iOS e Android), iOS, Lacune e decisione, S-44 · Sicurezza dei dati — verifica sul codice (2026-11-24)

### Community 211 - "AuditLogView"
Cohesion: 0.08
Nodes (48): account(), baseline(), category(), compact(), compactedEvents(), edgePayload(), EvidencePosition, EvidenceTotal (+40 more)

### Community 212 - "RecurringSeriesDetailView"
Cohesion: 0.05
Nodes (40): CaseIterable, Identifiable, BankTransferConfirmationError, conversionRolledBack, existingTransferInboxUpdateFailed, inboxUpdatePending, rolledBack, Bundle (+32 more)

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
Cohesion: 0.17
Nodes (14): E2EVerifier, Boolean, JsonElement, JsonObject, List, Map, Set, Snapshot (+6 more)

### Community 217 - "DaysRemainingPluralTests.swift"
Cohesion: 0.16
Nodes (8): E2EMigrationMarker, Boolean, JsonObject, E2EGateTest, ByteArray, E2EGate, JsonObject, CoroutineContext

### Community 219 - "SupabaseConfig.swift"
Cohesion: 0.22
Nodes (11): keyId, E2EKeyStore, Entry, Failure, invalidEntry, keychain, StoredEntry, Any (+3 more)

### Community 220 - "3. Architettura tecnica"
Cohesion: 0.18
Nodes (11): 3.1 Componenti, 3.2 Segreti (mai nell'app, mai nel repository, mai nei log), 3.3 Interfaccia interna `BankProvider`, 3.4.1 Azioni, 3.4.2 Sigilli (`session_token`, `account_token`), 3.4.3 Errori (HTTP + `{"error":"<codice>"}`, nient'altro), 3.4 Contratto v1 tra app e funzione (unico, uguale per iOS e Android), 3.5 Flusso di collegamento (con protezione tipo PKCE) (+3 more)

### Community 221 - "KeywordCategoryClassifier"
Cohesion: 0.08
Nodes (20): AndroidSql, CorruptMemoryFile, File, List, Long, T, MemoryDatabase, memoryScope() (+12 more)

### Community 222 - "4. Modello dati"
Cohesion: 0.22
Nodes (9): 4.1 Principio, 4.2 Entità nuove, 4.3 Identificativi stabili e deduplica idempotente, 4.4 Riconciliazione con i movimenti manuali (soglie esatte), 4.5 Schema server (SQL completo, idempotente, additivo, reversibile), 4.6 Migrazioni locali (senza perdita di dati, retrocompatibili), 4.7 Codice puro aggiunto (Domain, solo file nuovi, motivati: logica testabile senza UI né rete, condivisa nei vettori), 4.8 Sincronizzazione delle entità nuove (+1 more)

### Community 223 - "7. Migrazione"
Cohesion: 0.22
Nodes (9): 7.1 Stati, 7.2 Modalità decisa a ogni operazione di sync — `E2EGate.resolve()`, 7.3 Attivazione (dispositivo A), 7.4 Disattivazione (dispositivo con DEK), 7.5 Prova che nessuna riga si perde (verifica), 7.6 Cambi di modalità e conflitti, 7.7 Rollback dell'attivazione (automatico dopo 2 verifiche fallite, o pulsante K44 finché lo stato è `migrating`), 7.8 «Ricomincia da questo dispositivo» (frase e chiave perse) (+1 more)

### Community 226 - "Option"
Cohesion: 0.16
Nodes (10): ChangeWatcher, com, List, Map, Set, Boolean, com, Int (+2 more)

### Community 303 - "8. Roadmap"
Cohesion: 0.15
Nodes (13): «2.0 COCI» è la versione di lavoro (decisione di Matteo, 2026-12-03), Chi riesegue i test nel collaudo (decisione di Matteo, 2026-11-29), Commissione Suprema (controllo qualità pre-checkpoint), Graphify, graphify, Lavoro in parallelo: reparti separati e «riunione» (decisione di Matteo, 2026-11-29), Progetto SOCIAL, REGOLE DEL PROGETTO — MoneyTracker (+5 more)

### Community 304 - "Decimal"
Cohesion: 0.11
Nodes (11): IntentItem, IntentItemCollection, IntentCategoryMenu, Bundle, Int, IntentItemCollection, LastUsedCategory, MemoryService (+3 more)

### Community 307 - "PIANO DEI LAVORI"
Cohesion: 0.14
Nodes (14): Richieste di Matteo · 2026-11-24 sera, 🚀 ROADMAP DI LANCIO (Matteo 2026-11-30), S-52 · Movimenti scollegati dal conto sull'account vero (incidente 2026-11-26, PRIMA di S-50 e S-70), S-53 · Attivazione Protezione avanzata fallisce sul Supabase vero (prova S-50 di Matteo, 2026-11-27, PRIMA di S-70), S-54 [x] (2026-11-27 18:26, collaudo ok con 1 correzione del collaudatore: `MovementsScreen.kt:252` Android riordinava i pianificati con `sortedByDescending { it.date }` scavalcando `sortedForDisplay`; tolto. Saldi/totali indipendenti dall'ordine; query `localtime` coerente col fuso di sistema e comunque riordinata in UI) Ordine dei movimenti uniforme (giorno di calendario DESC, poi createdAt DESC), S-55 [x] (2026-11-27 18:26, collaudo ok: nessun campo segreto rimasto senza occhio, Auth/ solo UI, 7 lingue; screenshot «dark» E2E chiari anche nella barra di stato → il test non applica lo scuro, non è un bug della sheet; resta prova su telefono) Occhio mostra/nascondi su tutti i campi nascosti (iOS e Android), S-56 [x] (2026-11-27 18:26, collaudo ok: solo campi chiave, 32 caratteri = formato RecoveryKey, parse invariato; iOS 211/211 + XCTest verdi, Android 343/343 + lint verdi) Formattatore chiave di recupero (trattini ogni 4 caratteri), S-70 · Doppio tap con categorie + simulazione «E se…?» (idee di Matteo, 2026-11-26) (+6 more)

### Community 309 - "README.md"
Cohesion: 0.05
Nodes (39): QuickAddTileService, filling(), Float, Int, Modifier, Motion, popIn(), cascadeIn() (+31 more)

### Community 310 - ".centsSurviveSwiftDataAndDTOJSON"
Cohesion: 0.83
Nodes (3): gradlew script, die(), warn()

### Community 311 - "README.md"
Cohesion: 0.14
Nodes (7): Calendario social Bucktrail · v2 (23/11/2026), Mappa vecchi post → nuovi, Note di verifica, Nuovo elenco, Guida alle schermate di Bucktrail, Master social Bucktrail, Screen app 100%

### Community 312 - "7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)"
Cohesion: 0.12
Nodes (18): ActionKind, cancel, destructive, outline, Appearance, Confirmation, delete, forget (+10 more)

### Community 313 - "build.py"
Cohesion: 0.35
Nodes (11): calculation(), editorial(), inset(), laptop(), left(), phone(), right_phone(), save() (+3 more)

### Community 314 - "FormatterCache"
Cohesion: 0.16
Nodes (4): Int, LedgerCrudUiTest, RefinementMenusUiTest, captureStressScreen()

### Community 315 - ".resolve"
Cohesion: 0.19
Nodes (9): E2EServerTests, E2EURLProtocol, Fixture, State, Data, Int, SupabaseClient, URLRequest (+1 more)

### Community 316 - "README.md"
Cohesion: 0.40
Nodes (4): Account, sync e prove senza toccare il cloud, Bucktrail per Android, Prova release Android minificata (R8, S-50w / S-50z), Prova S-51b su Supabase reale

### Community 317 - "ProgrammedRuleCard"
Cohesion: 0.17
Nodes (13): Any, List, LocalDate, Long, Map, ZoneId, migrate(), Migration2To3 (+5 more)

### Community 318 - "build.gradle.kts"
Cohesion: 0.08
Nodes (28): E2EController, E2EMigrator, Operation, cancelEnable, changePhrase, disable, enable, restart (+20 more)

### Community 319 - "script.js"
Cohesion: 0.40
Nodes (4): bento, shots, siteTop, steps

### Community 322 - "ModelConfiguration"
Cohesion: 0.09
Nodes (22): GuideTipID, t01Sentiero, t02WhatIf, t03Overdue, t04Movements, t05Category, t06FutureDate, t07Split (+14 more)

### Community 323 - "Proposte in ordine"
Cohesion: 0.11
Nodes (18): Calendario social Bucktrail, Consegna prima serie, Consegna seconda serie, Gate · dom 06/12, Già pubblicati, Mappa di copertura, Orari di partenza · Europe/Rome, Post-10 · Sequenza approvata (+10 more)

### Community 324 - "Decimal"
Cohesion: 0.25
Nodes (8): 3.1 Primitive (decisioni), 3.2 Gerarchia delle chiavi, 3.3 Formato dell'involucro (identico per payload e chiavi avvolte), 3.4 AAD (dati associati, in UTF-8, tutto minuscolo), 3.5 Contenuto in chiaro del payload, 3.6 Riga `mt_e2e` (una per utente), 3.7 Vettori di test condivisi, 3. Crittografia

### Community 326 - ".rule"
Cohesion: 0.05
Nodes (35): ImportApplier, LiveImportSyncCoordinator, BackupEntry, defaultAvailableDiskSpace(), ImportBackupStorage, ByteArray, File, IOException (+27 more)

### Community 327 - "AddAccountView"
Cohesion: 0.06
Nodes (34): BankNotificationConnectionUiTest, Int, HomeHeroCreditsUiTest, Boolean, RecurrenceConfirmationUiTest, android, Bundle, MainActivity (+26 more)

### Community 328 - "11. Piano di lavoro"
Cohesion: 0.29
Nodes (7): 11.1 Regole comuni (R1–R12) — fanno parte di ogni prompt, 11.2 Ordine e dipendenze, 11.4 Passi di Matteo (3 in tutto, istruzioni complete AGENTS §6.13), 11. Piano di lavoro, S-60r · [?] Matteo · Banco di prova tecnico + prova guidata in sandbox (dopo S-60m, ~40 minuti, una sola seduta), S-60t · [?] Matteo · Verifiche commerciali e legali (si può fare SUBITO, in parallelo; ~30 minuti + attese), S-60u · [?] Matteo · Produzione e dichiarazioni (dopo S-60q, S-60s, S-60t; ~30 minuti)

### Community 329 - "ShareSheet"
Cohesion: 0.07
Nodes (31): Encodable, E2EMigrator, GenerationGuardedRemote, Data, E2EKeyStore, E2EMigrationMarker, Int, Row (+23 more)

### Community 330 - "AccountBalanceCache"
Cohesion: 0.08
Nodes (35): CVarArg, GeometryProxy, GuideAnchorRecord, GuideBubblePlacement, GuideMapPin, GuideL10n, ArrowEdge, bottom (+27 more)

### Community 331 - "SyncStatus"
Cohesion: 0.13
Nodes (15): BalanceTrail, Entry, Any, BigDecimal, Boolean, Instant, List, ZoneId (+7 more)

### Community 332 - "Option"
Cohesion: 0.18
Nodes (11): 6.10 Istruzioni per Matteo — passo S-50q.1, 6.1 Perché una modifica SQL è inevitabile (e perché è sicura), 6.2 Lo script (da incollare UNA volta; rieseguirlo non fa danni), 6.3 Istruzioni per Matteo (AGENTS.md §6.13) — passo S-50n, 6.4 Script di ritorno (SOLO se Matteo lo chiede; cancella i dati cifrati di chi ha attivato la protezione), 6.5 Cosa vede un client vecchio, 6.6 Server finto (`03_CODICE/bucktrail-android/scripts/fake-supabase.py`) — estensioni richieste, 6.7 S-50q · Guardia atomica sul vault (secondo script, dopo il §6.2) (+3 more)

### Community 333 - ".centsSurviveSwiftDataAndDTOJSON"
Cohesion: 0.12
Nodes (8): AuthManager, Boolean, StateFlow, T, PasswordChangeException, AuthManagerTest, Long, MemorySessionStore

### Community 334 - "7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)"
Cohesion: 0.23
Nodes (6): BankAntiDuplicateTests, BankInboxStore, BankProfile, Int, Int64, ModelContainer

### Community 335 - "FormatterCache"
Cohesion: 0.10
Nodes (7): AppPrefs, K, Boolean, Flow, Int, List, PrefsState

### Community 336 - "HttpSupabaseApiTest"
Cohesion: 0.05
Nodes (46): Arr, decodeUtf8(), ExactJsonParser, ExactJsonValue, Boolean, ByteArray, Int, List (+38 more)

### Community 337 - "Row"
Cohesion: 0.15
Nodes (21): SplitValidationError, Boolean, List, LocalDate, ZoneId, MarkForReimbursementSheet(), BigDecimal, Boolean (+13 more)

### Community 338 - "FakeLocalStore"
Cohesion: 0.09
Nodes (15): SyncBaseline, VaultSupabaseApiTest, SyncAccountLinkHttpTest, Int, SyncEngineTest, account(), budget(), FakeLocalStore (+7 more)

### Community 339 - "Statistics"
Cohesion: 0.23
Nodes (11): CategoryStat, BigDecimal, Int, List, Map, SplitIndex, YearMonth, ZoneId (+3 more)

### Community 340 - "NotificationScheduler"
Cohesion: 0.06
Nodes (35): AuditLog, AuditTracker, Entry, Boolean, CoroutineScope, Flow, List, Long (+27 more)

### Community 341 - "RecurrenceEditorSheet"
Cohesion: 0.18
Nodes (11): AppLockGate, AppLockSceneProbe, LockOverlay, SceneView, Context, View, Void, View (+3 more)

### Community 342 - "RecurringRuleEntity"
Cohesion: 0.22
Nodes (10): Fixture, Account, ModelContainer, ModelContext, Set, SyncBaseline, SyncService, UserDefaults (+2 more)

### Community 343 - "AuthManager.kt"
Cohesion: 0.13
Nodes (6): BucktrailApplication, Boolean, com, kotlinx, Unit, Application

### Community 344 - "NotificationRules"
Cohesion: 0.08
Nodes (30): NotSignedInException, AuthGateway, Decoded, DeletionGuard, Done, Failed, Boolean, Collection (+22 more)

### Community 345 - "QuickAdd.kt"
Cohesion: 0.20
Nodes (11): Add, Balance, BalanceLine, BalanceSummary, Draft, Home, Kind, List (+3 more)

### Community 346 - "Snapshot"
Cohesion: 0.15
Nodes (18): ImportAccountChoices, ImportCountRow, ImportCountsSection, ImportDeletionSection, ImportFailureView, ImportModeRow, ImportPreviewSheet, ImportWarningBox (+10 more)

### Community 347 - "categoryLabel"
Cohesion: 0.25
Nodes (11): Device, income(), Any, Device, Int, Map, SplitIndex, payment() (+3 more)

### Community 348 - "Content"
Cohesion: 0.11
Nodes (15): AnyObject, AuthWelcomeView, LoginMethod, Void, GoogleSignInCoordinating, LastLoginMethodStore, LoginMethod, apple (+7 more)

### Community 349 - "10. Piano di prova"
Cohesion: 0.33
Nodes (6): 10.1 Principi, 10.2 Strumenti, 10.3 Test, 10.4 Sandbox vera e banca vera (mai senza Matteo), 10.5 Comandi, 10. Piano di prova

### Community 350 - "RecurringMaterializerTests"
Cohesion: 0.13
Nodes (10): E2EServerLookup, absent, row, unavailable, RacingServer, CheckedContinuation, InMemoryRemote, Never (+2 more)

### Community 351 - "12. Rischi, costi, decisioni"
Cohesion: 0.33
Nodes (6): 12.1 Rischi residui, 12.2 Costi, 12.3 Decisioni (riportate in `.cantiere/DECISIONI.md`), 12.4 Stima, 12.5 Cosa NON fare, 12. Rischi, costi, decisioni

### Community 352 - "Budgeting"
Cohesion: 0.12
Nodes (14): BudgetAlert, BigDecimal, Boolean, Instant, Int, List, RuleSnapshot, SplitIndex (+6 more)

### Community 353 - "QuickAddTest"
Cohesion: 0.17
Nodes (3): Boolean, Long, QuickAddTest

### Community 354 - ".rule"
Cohesion: 0.24
Nodes (9): BankInboxSheet, Account, BankAccountAssociation, BankDraftAccounts, BankDraftItem, BankInlineCardQuestion, BankWalletPairMatch, Transaction (+1 more)

### Community 355 - "SyncMapperTest"
Cohesion: 0.06
Nodes (33): CodingKeys, accept, accountId, allowOverrideVerified, at, bankAlias, channel, customLast4 (+25 more)

### Community 356 - "String"
Cohesion: 0.36
Nodes (7): Failed, Invalid, Boolean, Context, Outcome, QuickAddOps, Saved

### Community 357 - "StatisticsScreen"
Cohesion: 0.09
Nodes (27): BankAccountAssociation, BankAccountAssociationResolver, BankAccountEvidence, BankAccountIdentity, BankAccountLink, BankAccountMatch, BankAccountMatchState, BankAssociationEdge (+19 more)

### Community 358 - "AccountEditingTest"
Cohesion: 0.17
Nodes (3): AccountEditingTest, CategoryEditingTest, SwipeRulesTest

### Community 359 - "NotificationRulesTest"
Cohesion: 0.24
Nodes (3): Boolean, Int, NotificationRulesTest

### Community 360 - "HttpHostileServerTest"
Cohesion: 0.12
Nodes (8): MemoryHistoryExtractor, MemoryHistoryReader, Category, MemoryHistoryEntry, Transaction, MemoryServiceTests, Data, UUID

### Community 361 - "TransactionData"
Cohesion: 0.35
Nodes (6): Instant, Int, List, LocalDate, Long, RecurrenceCalculator

### Community 362 - "SupabaseManager"
Cohesion: 0.19
Nodes (20): box(), Canvas, character(), _cone(), curls(), fade(), finish(), legs() (+12 more)

### Community 363 - "4. Schermata per schermata"
Cohesion: 0.12
Nodes (16): 4.0 Struttura app e navigazione (`ContentView`, `MoneyTrackerApp`), 4.10 Auth (`Auth/LoginView.swift`, `SignUpView.swift`), 4.11 Audit log (`V/AuditLogView.swift`), 4.12 Modalità demo e dati demo (`Debug/DemoDataSeeder.swift`), 4.13 Notifiche e permessi — vedi §5.5. Banner sync/demo — vedi §1.4., 4.1 Home (`V/DashboardView.swift`), 4.2 Movimenti (`V/TransactionsView.swift` + `TransactionsTypeChips/SecondaryChips/SearchField/AdvancedFilterSheet`), 4.3 Aggiungi / modifica movimento (`V/AddTransactionView.swift`) (+8 more)

### Community 364 - "AccountEditing"
Cohesion: 0.15
Nodes (16): Absent, clearDeadVaultKeys(), E2ERowLookup, e2eStateChanged(), generation(), Boolean, Int, JsonObject (+8 more)

### Community 365 - "7. Interfaccia"
Cohesion: 0.33
Nodes (6): 7.1 Dove (design «Sentiero», stessi componenti delle righe vicine), 7.2 Schermate e flusso passo passo, 7.3 Stati (ogni stato ha una schermata o una riga; nessun dialogo bloccante), 7.4 Testi (chiavi `bank_*` identiche su iOS e Android, come `e2e_*` di S-50; in iOS anche in `it.lproj`), 7.5 Verifica visiva senza l'ok di Matteo (libertà data da Matteo), 7. Interfaccia

### Community 366 - "TransactionEntity"
Cohesion: 0.33
Nodes (6): 8.1 Modello di minaccia, 8.2 Cosa si conserva e per quanto, 8.3 Cancellazione, 8.4 Testi per il sito (da inserire in S-60v; l'approvazione dei testi del sito resta di Matteo, AGENTS §6.6), 8.5 Store, 8. Sicurezza e privacy

### Community 367 - ".build"
Cohesion: 0.18
Nodes (11): CsvExport, Any, Appendable, Int, List, Map, SplitIndex, ZoneId (+3 more)

### Community 368 - "9. Setup e Installazione"
Cohesion: 0.11
Nodes (26): MigrationStage, Double, Account, Budget, decimalFromLegacyDouble(), DecimalMigrationBuffer, Goal, MoneyTrackerMigrationPlan (+18 more)

### Community 369 - "HomeScreen"
Cohesion: 0.05
Nodes (37): 1. Android NotificationListenerService (notifiche di banca e pagamenti) e lettura SMS, 2. iOS: notifiche di altre app, automazione «Transazione» di Comandi, trigger SMS, App Intents, 3. Apple FinanceKit, 4. Google Wallet: API dei dati di transazione per app di terzi, 5. Export dalle banche italiane, estratti conto via email, parsing delle email (Gmail API), 6. API o webhook personali di Revolut, N26, Wise, PayPal e Trade Republic, 7. OCR di screenshot, Live Text, foglio di condivisione, altre vie creative, Alternative non-PSD2 per importare i movimenti bancari (iOS + Android, sviluppatore singolo in Italia, stato 2026) (+29 more)

### Community 370 - ".ledger"
Cohesion: 0.06
Nodes (38): AdvancedProtectionView, E2EAction, E2EMessage, E2EPage, E2EProgress, E2ESettingsRow, E2ESheet, Sheet (+30 more)

### Community 371 - "SchemaMigration.swift"
Cohesion: 0.05
Nodes (38): 0. Indice, 10. Fonti, 1. Sintesi e consiglio, 2.1 Sei tipi di onboarding: «spingere» o «tirare» l'aiuto, 2.2 Le cifre su completamento e abbandono, 2.3 Cosa fanno le app di finanza e produttività fatte bene, 2.4 Come si costruisce: iPhone (SwiftUI), 2.5 Come si costruisce: Android (Compose) (+30 more)

### Community 372 - "MoneyTrackerApp.swift"
Cohesion: 0.24
Nodes (4): HttpHostileServerTest, Int, ServerSocket, Socket

### Community 373 - "ScriptedApi"
Cohesion: 0.13
Nodes (20): Action, Changes, Delete, Edit, BigDecimal, Instant, List, RecurrenceCalculator (+12 more)

### Community 374 - "PianificaView"
Cohesion: 0.15
Nodes (12): Aggiunte dal capocantiere (servono solo per vendere; Matteo può rimetterle fra i lavori), ARCHIVIO PUBBLICAZIONE — RIAPERTO il 2026-12-07 18:01, BANCA · modello economico — cosa resta a te (tutto spiegato in `.cantiere/banca-modello-economico.md`, copia su Drive `02_RISORSE/lavorate/banca-modello-economico-2026-11-25.md`), BANCA · S-60t — tre verifiche prima del collegamento bancario (si può fare quando vuoi, non blocca il lavoro dell'IA), Collegamento bancario diretto (S-60) — aggiunto dal capocantiere, LANCIO · prima di tutto (2026-12-03), S-89 · Login Apple/Google (codice già in main, spento in Release), S-91 · Tour nuovo della demo (+4 more)

### Community 376 - "H"
Cohesion: 0.11
Nodes (18): decode_jwt_payload(), e2e_error(), e2e_state(), eq_filter(), FakeServer, H, has_rows(), known_kinds() (+10 more)

### Community 377 - "6. Coerenza con S-50"
Cohesion: 0.40
Nodes (5): 6.1 Decisione, 6.2 Dove stanno i segreti e cosa vede chi, 6.3 Più dispositivi con Protezione avanzata, 6.4 Cosa si promette (e cosa no), 6. Coerenza con S-50

### Community 378 - "HomeAccountOrder"
Cohesion: 0.10
Nodes (12): GuideChapterId, GuideController, Boolean, GuideGettingStartedProgress, GuideTipContext, GuideTourGesture, GuideTourStep, kotlinx (+4 more)

### Community 379 - "SessionStore"
Cohesion: 0.12
Nodes (18): CSVLabels, ParticipantRecord, PaymentRecord, SplitExport, SplitRecord, Date, Decimal, Int (+10 more)

### Community 381 - "3. Logica di dominio da portare identica"
Cohesion: 0.17
Nodes (12): 3.10 Ordinamenti, 3.11 Spese divise e crediti da recuperare (S-80n), 3.1 Importi e valuta (`Formatting/`), 3.2 Saldo (`AccountBalanceCache`), 3.3 «Saldo atteso» e curva (BalanceTrail, `D/BalanceTrail.swift`) — competenza mensile S-41, 3.4 Ricorrenze (serie virtuali, D-008/D-009) — `D/RecurrenceCalculator.swift`, `RecurringMaterializer`, `RecurringSeriesEditor`, 3.5 Budget (`PianificaView`, notifiche), 3.6 Obiettivi (+4 more)

### Community 382 - "11. Rischi e decisioni"
Cohesion: 0.40
Nodes (5): 11.1 Rischi residui, 11.2 Decisioni (riportate in `.cantiere/DECISIONI.md`), 11.3 Stima di tempo e quota, 11.4 Cosa NON fare, 11. Rischi e decisioni

### Community 383 - "Theme.kt"
Cohesion: 0.15
Nodes (13): AccountCategoryGroup, AccountGroupSortMode, AccountOrdering, AccountsDisplayMode, AccountsTabOrderState, decode(), HomeAccountSortMode, Int (+5 more)

### Community 384 - "5. Interfaccia"
Cohesion: 0.40
Nodes (5): 5.1 Dove e come (design «Sentiero»), 5.2 Schermate, 5.3 Testi (chiavi e 7 lingue), 5.4 D-014 (prima il mockup), 5. Interfaccia

### Community 385 - "SupabaseManager"
Cohesion: 0.50
Nodes (4): 8.1 Interruttore, 8.2 Percorsi esistenti toccati e come restano identici a interruttore spento, 8.3 File nuovi, 8. Compatibilità

### Community 386 - ".rule"
Cohesion: 0.22
Nodes (6): Calendar, Date, Decimal, Int, TrailRisk, TrailRiskTests

### Community 387 - "10. Piano di lavoro"
Cohesion: 0.09
Nodes (36): EditorException, AmbiguousAccountName, AttachmentsNotIncluded, CreateNew, DifferentAccount, DifferentCurrency, EmptyFile, EntityKind (+28 more)

### Community 388 - "1. Visione e Posizionamento"
Cohesion: 0.12
Nodes (18): Work, build(), background(), _blank(), _clean_legacy(), header(), laptop(), Cancella il capsula «MODALITÀ DEMO» (arancio, in alto al centro) copiando il col (+10 more)

### Community 389 - "SfIcons"
Cohesion: 0.26
Nodes (6): Boolean, Float, ImageVector, Map, Set, SfIcons

### Community 392 - "SyncStatus"
Cohesion: 0.15
Nodes (10): SplitCreditsFilterView, Decimal, Int, LocalizedStringKey, SplitCreditSegment, SplitIndex, Transaction, UUID (+2 more)

### Community 393 - "FontRegistrationTests.swift"
Cohesion: 0.06
Nodes (33): 1. Sintesi in 10 righe, 2. Tabella riassuntiva, 3. Note per banca, 4. Rischi trasversali, 5. Indicazioni utili per l'architetto, 6. Fonti, Affidabilità del trigger iOS 27, Apple Wallet e Google Wallet: canali strutturati ma fragili (+25 more)

### Community 394 - ".suggest"
Cohesion: 0.38
Nodes (4): List, Set, LastUsedCategory, Movement

### Community 395 - "e2e-vectors.py"
Cohesion: 0.26
Nodes (4): Amounts, BigDecimal, Boolean, Long

### Community 396 - ".authenticate"
Cohesion: 0.12
Nodes (17): SplitEditor, SplitEditorDraft, SplitEditorEvaluation, SplitEditorParticipant, Binding, Date, Decimal, Int (+9 more)

### Community 398 - ".tx"
Cohesion: 0.13
Nodes (18): E2EVerifier, Failure, count, duplicateID, fields, ids, Field, bool (+10 more)

### Community 399 - "TrailView"
Cohesion: 0.11
Nodes (22): GenericInvalidQuote, InvalidQuoteForPerson, BigDecimal, Boolean, Instant, Int, List, SplitParticipantSnapshot (+14 more)

### Community 401 - "ClassifierProvider"
Cohesion: 0.53
Nodes (3): ClassifierProvider, Context, KeywordCategoryClassifier

### Community 402 - "Categories"
Cohesion: 0.14
Nodes (17): BankExistingSingleSideTransferMatch, BankExistingTransactionMatcher, BlockReason, attachments, modifiedRemotely, recurring, split, BankDraftAccounts (+9 more)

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
Cohesion: 0.23
Nodes (14): countsInMonth(), ForecastAdjustment, forecastWithCredits(), HomeProjection, BigDecimal, Boolean, java, List (+6 more)

### Community 409 - "DaysRemainingPluralTests.swift"
Cohesion: 0.20
Nodes (28): E2EBackend, applyGateEffects(), clearE2ESession(), continueWithoutE2EProtection(), downloadE2E(), e2eRemote(), initialE2ESync(), makeMigrator() (+20 more)

### Community 410 - "Type.kt"
Cohesion: 0.08
Nodes (30): CodingKeys, activationGeneration, direction, generation, keyId, phase, startedAt, userId (+22 more)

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
Cohesion: 0.30
Nodes (8): DeleteConfirmation, DeleteConfirmationBuilder, DeleteConfirmationDialog(), Boolean, List, Long, Resources, ZoneId

### Community 416 - "RecurringSeriesEditor"
Cohesion: 0.07
Nodes (34): CustomTestStringConvertible, BalanceTrail, Entry, Point, Calendar, Date, Decimal, Int (+26 more)

### Community 417 - ".rule"
Cohesion: 0.16
Nodes (10): AccountsDisplayMode, AccountsTabOrderState, AccountsOrderSheet, RotatingAmountSortButton, Account, AccountCategoryGroup, Int, LocalizedStringKey (+2 more)

### Community 419 - "ExportsTest"
Cohesion: 0.14
Nodes (8): ImportRecurrenceGate, ImportSyncCoordinator, Any, Boolean, Long, Set, Snapshot, LocalOnlyImportSyncCoordinator

### Community 421 - "7. Checklist funzioni (F-xxx)"
Cohesion: 0.40
Nodes (5): 7. Checklist funzioni (F-xxx), Auth, sync, piattaforma, Dati e dominio, Fondamenta e design, Schermate

### Community 422 - "Stress test Android Bucktrail (2026-11-23)"
Cohesion: 0.40
Nodes (4): Esiti e correzioni, Non completato / rischi residui, Scenari superati senza difetti, Stress test Android Bucktrail (2026-11-23)

### Community 423 - "SwipeRules"
Cohesion: 0.19
Nodes (11): SplitMathTests, SplitMix64, Calendar, Date, Decimal, Int, SplitResult, SplitSnapshot (+3 more)

### Community 425 - "Sendable"
Cohesion: 0.10
Nodes (15): GuideTipEngine, GuideStore, CGFloat, Date, GuideMapDefinition, GuideTipContext, GuideTourGesture, GuideTourStep (+7 more)

### Community 426 - "CategoryEntity"
Cohesion: 0.14
Nodes (14): BankMerchantNameCleaner, NSRegularExpression, Category, CategoryChoice, Credit, MemoryReuse, Date, Decimal (+6 more)

### Community 430 - "RecurringOps.kt"
Cohesion: 0.18
Nodes (12): toData(), Balance, BigDecimal, List, LocalDate, ZoneId, AccountData, AccountType (+4 more)

### Community 431 - "Error"
Cohesion: 0.33
Nodes (5): BankInboxLimitsAndDupTest, BankInboxStore, Int, Long, Unit

### Community 432 - "riassunto.mjs"
Cohesion: 0.09
Nodes (31): SplitPayment, Date, Decimal, UUID, AccountDeletionImpact, ExpenseDeletionChoice, deleteReimbursements, keepReimbursements (+23 more)

### Community 433 - "Mode"
Cohesion: 0.13
Nodes (23): GuideInlineTipSlot(), GuideTipCard(), Boolean, GuideTipDefinition, Modifier, Unit, accountTypeCategoryProxy(), accountTypeIcon() (+15 more)

### Community 434 - "AddGoalView"
Cohesion: 0.09
Nodes (15): ImportFlowModelTest, InMemoryImportStore, Boolean, ByteArray, CoroutineScope, File, ImportApplyError, ImportBackupStorage (+7 more)

### Community 435 - "AuditLogger"
Cohesion: 0.17
Nodes (17): AccountBanned, AlreadyExists, AuthErrors, AuthMessage, EmailNotConfirmed, Generic, GoogleNotConfigured, GoogleUnavailable (+9 more)

### Community 436 - "TxFilter"
Cohesion: 0.36
Nodes (8): ImportAppliedCounts, ImportApplyResult, ImportUndoPreview, ImportUndoResult, SplitMutationResult, StoreMutationOutcome, ImportMode, Int

### Community 437 - "Movement"
Cohesion: 0.16
Nodes (9): Entry, IdTokenNonceCheckTests, LastLoginMethodStoreTests, NonceFactoryTests, NonceFixtureBundleMarker, RelayHintPolicyTests, SocialAuthErrorMapperTests, Any (+1 more)

### Community 438 - "RecoveryKey"
Cohesion: 0.25
Nodes (5): AutomationSettingsUITests, Int, StaticString, UInt, XCUIElement

### Community 439 - "ApiException"
Cohesion: 0.06
Nodes (38): ArraySlice, keyId, SupabaseVaultAccess, KeyPath, Row, Set, SupabaseClient, SymmetricKey (+30 more)

### Community 440 - "esporta.py"
Cohesion: 0.10
Nodes (22): AppSyncLifecycleCoordinator, RootView, MainActor, ModelContext, Notification, ScenePhase, SyncService, Void (+14 more)

### Community 441 - "FilterChip"
Cohesion: 0.06
Nodes (32): AddTransactionView, AddTxFocus, importo, nome, CategoryPickerView, Account, Calendar, Category (+24 more)

### Community 442 - "MovementRow"
Cohesion: 0.03
Nodes (121): Equatable, GoogleSignInResult, BankTransferPair, BankTransferPairState, confirmed, fused, proposed, rejected (+113 more)

### Community 443 - "TransactionsSecondaryChips"
Cohesion: 0.20
Nodes (8): Boolean, Collection, Int, Long, Map, Set, SyncBaseline, SharedPrefsSyncState

### Community 444 - "ProgrammedRuleCard"
Cohesion: 0.19
Nodes (4): BankAssociationVectorsTest, Boolean, File, Long

### Community 445 - "RecurringSeriesDetailView"
Cohesion: 0.07
Nodes (13): BankDraftItem, BankFormatConfirmation, BankFormatFeedback, Long, BankAccountIdentityTest, Boolean, Long, BankTransferDraftTest (+5 more)

### Community 446 - "Date"
Cohesion: 0.11
Nodes (23): b64url(), check_nonce_calls(), crockford_format(), crockford_parse(), envelope_bytes(), hkdf(), main(), pbkdf2() (+15 more)

### Community 447 - ".format"
Cohesion: 0.25
Nodes (4): Instant, Int, RuleSnapshot, RecurrenceCalculatorTest

### Community 448 - "Fixture"
Cohesion: 0.25
Nodes (7): ImportPlannerTests, Calendar, Data, Date, Decimal, ImportAppSnapshot, UUID

### Community 449 - "Type.kt"
Cohesion: 0.23
Nodes (5): ImportSplitsS88bTests, Calendar, Data, ImportFile, UUID

### Community 450 - ".plan"
Cohesion: 0.31
Nodes (3): SplitFormUITests, Int, XCUIElement

### Community 451 - "AuditLogView"
Cohesion: 0.13
Nodes (19): MigrationDirection, E2EMigrator, Failure, Boolean, ByteArray, E2EMigrationMarker, JsonObject, JsonPrimitive (+11 more)

### Community 452 - ".tx"
Cohesion: 0.29
Nodes (11): CGContext, string, PDFReportGenerator, PDFTxSnapshot, CGFloat, CGPoint, Date, DateFormatter (+3 more)

### Community 453 - ".resolve"
Cohesion: 0.17
Nodes (10): AuthBrandColors, AuthSafariSheet, GoogleGMark, Context, SFSafariViewController, StoreSafariSheet, Context, SFSafariViewController (+2 more)

### Community 454 - "4. Modelli Dati"
Cohesion: 0.15
Nodes (20): BankInboxStore, BankAccountIdentifierKind, BankWalletPairMatch, Int64, Set, UUID, WalletAccountConfig, WalletDigitMutationResult (+12 more)

### Community 455 - "CodingKeys"
Cohesion: 0.07
Nodes (52): Row, ThinDivider(), GuideGettingStartedCard(), Boolean, GuideGettingStartedProgress, Modifier, Unit, GuideE2EInfoSubPage() (+44 more)

### Community 456 - ".forceReset"
Cohesion: 0.15
Nodes (10): from(), ImportFlowModel, ByteArray, Context, ImportJournal, ImportPlan, Job, StateFlow (+2 more)

### Community 457 - ".build"
Cohesion: 0.11
Nodes (16): BucktrailDatabase, Snapshot, RoomLocalStore, IgnoredIds, Boolean, Int, List, Set (+8 more)

### Community 458 - ".loginAndBothPushAndPullUseOnlyOriginalPlainCalls"
Cohesion: 0.13
Nodes (20): HorizontalEdge, AccountSwipeAction, delete, MovementSwipeAction, confirm, delete, markForReimbursement, markPlanned (+12 more)

### Community 459 - "Selection"
Cohesion: 0.09
Nodes (27): Logger, E2EOperation, foreground, login, pull, push, refresh, runE2ESync() (+19 more)

### Community 460 - ".dateFormatter"
Cohesion: 0.12
Nodes (12): AccountNotificationLinkStore, BankInboxSnapshot, BankNotificationConnectionStatus, connected, off, waiting, BankAccountLink, BankAssociationEdge (+4 more)

### Community 461 - ".dateFormatter"
Cohesion: 0.16
Nodes (17): HomeCreditRowCard(), HomeOpenCreditItem, HomeOpenCreditsCard(), android, BigDecimal, Boolean, Int, List (+9 more)

### Community 462 - "SyncEngine.kt"
Cohesion: 0.06
Nodes (44): BankAccountObservation, BankInboxStore, BankInboxCommitFailure, ioFailed, preconditionFailed, BankInboxCommitResult, committed, failed (+36 more)

### Community 463 - "SupabaseConfig.swift"
Cohesion: 0.06
Nodes (16): BankInboxPendingValidation, stale, unavailable, valid, BankInboxViewModel, Account, BankAccountIdentifierKind, BankAccountLink (+8 more)

### Community 464 - "CodingKeys"
Cohesion: 0.07
Nodes (30): BootReceiver, Kind, Boolean, Collection, Context, Instant, Int, Intent (+22 more)

### Community 465 - "categoryLabel"
Cohesion: 0.18
Nodes (17): byCategory, CategoryAmount, FixedTotals, ForecastAdjustment, MonthlyTrendPoint, MonthStatisticsSummary, SplitConsumers, Budget (+9 more)

### Community 466 - ".isDuplicate"
Cohesion: 0.25
Nodes (7): Causa, Copertura S-51, Diagnosi · movimenti scollegati dal conto (account vero) · architetto 2026-11-27, Divieti (fino a riparazione verificata), Fatti misurati sulle due esportazioni, Riparazione (S-52a, dopo l'esito della query), Verifica server (Matteo, SQL Editor di Supabase, sola lettura)

### Community 468 - "AdvancedFilterSheet"
Cohesion: 0.19
Nodes (14): formatEntry(), fromJson(), ignoreEntry(), Kind, Boolean, Int, List, Long (+6 more)

### Community 469 - ".movement"
Cohesion: 0.38
Nodes (3): LastUsedCategoryTests, LastUsedCategory, Set

### Community 470 - "Failure"
Cohesion: 0.31
Nodes (9): BankAccountDirectoryTests, Fixture, BankAccountIdentifierKind, BankAccountLink, BankDraftItem, BankInboxStore, Int64, Set (+1 more)

### Community 472 - ".saveTransaction"
Cohesion: 0.13
Nodes (12): Criteria, BigDecimal, Boolean, Int, List, T, ZoneId, SummaryKind (+4 more)

### Community 473 - "FilterChip"
Cohesion: 0.08
Nodes (29): AppIntent, DynamicOptionsProvider, IntentParameter, AccountOptionsProvider, AddExpenseIntent, AddIncomeIntent, BalanceReportSnippet, CategoryOptionsProvider (+21 more)

### Community 474 - "MovementRow"
Cohesion: 0.21
Nodes (12): Cancelled, CredentialManagerGoogleSignInGateway, Generic, GoogleSignInFailure, GoogleSignInGateway, Activity, Boolean, Network (+4 more)

### Community 475 - "FormatterCache"
Cohesion: 0.13
Nodes (12): ImportCollaudoS71s4Test, InMemoryImportStore, Boolean, File, ImportApplier, ImportBackupStorage, InMemoryImportStore, Snapshot (+4 more)

### Community 476 - "TransactionsAdvancedFilterSheet"
Cohesion: 0.16
Nodes (9): expense(), iosPaymentRow(), iosSplitRow(), JsonObject, List, Long, likePostgres(), split() (+1 more)

### Community 477 - "CodingKeys"
Cohesion: 0.13
Nodes (17): BankAccountCatalogSheet, BankAccountIdentifierKind, BankAccountLinkDetail, BankAccountLinkEditor, BankWalletAccountToggleCard, Account, BankAccountLink, BankAssociationEdge (+9 more)

### Community 478 - "Scope"
Cohesion: 0.12
Nodes (12): RegisterFromNotificationIntent, BankDraftItem, BankInboxStore, IntentAuthenticationPolicy, IntentResult, LocalizedStringResource, RegisterWalletTransactionIntent, BankDraftItem (+4 more)

### Community 479 - "ios-strings-to-android.py"
Cohesion: 0.15
Nodes (15): FakeReminderCenter, Fixture, SplitFilterReminderTests, Calendar, Date, DateComponents, Int, ModelContainer (+7 more)

### Community 480 - "E2EOperation"
Cohesion: 0.18
Nodes (10): Cache (rischio dati vecchi), Commissione Suprema — checkpoint 2026-11-28, Correzioni fatte, Correzioni fatte, Rinvii, Secondo giro — 2026-11-28 12:05, Verifiche, Verifiche (+2 more)

### Community 481 - "SyncStatus"
Cohesion: 0.19
Nodes (14): AppleNotificationsDeps, DecodedAppleNotification, handleAppleNotification(), json(), verifySignedPayload(), AppleJwsOptions, b64urlToBuf(), OID_INTERMEDIATE (+6 more)

### Community 482 - "ExportsTest"
Cohesion: 0.38
Nodes (4): RuleState, Instant, Int, RecurringMaterializerTest

### Community 483 - "MoneyTrackerApp.swift"
Cohesion: 0.11
Nodes (15): BillingGateway, BillingLaunchResult, BillingProductInfo, BillingPurchaseState, BillingQueryResult, Activity, Boolean, Flow (+7 more)

### Community 484 - "RecurringSeriesDetailView"
Cohesion: 0.13
Nodes (14): CategoryTint, amber, blue, green, violet, UInt32, HomeOpenCreditItem, HomeOpenCreditsCard (+6 more)

### Community 485 - "RecoveryKeyCard"
Cohesion: 0.12
Nodes (17): ServerEntitlementResponse, ServerEntitlementsClient, ServerEntitlementsTransport, Data, HTTPURLResponse, Int, ServerGrantState, TimeInterval (+9 more)

### Community 486 - ".bothClientsDecodeAllVaultRows"
Cohesion: 0.06
Nodes (28): EmptyTrail, GuideEmptyStateView, CGRect, Path, Void, TrailCurve, GuideDownPointer, GuideInlineTipSlot (+20 more)

### Community 487 - "DaysRemainingPluralTests.swift"
Cohesion: 0.10
Nodes (7): LastLoginMethodStorage, LoginMethod, MemoryLastLoginMethodStore, SharedPrefsLastLoginMethodStore, Activity, SocialSignInCoordinator, SocialAuthAndroidTest

### Community 488 - "E2EMigratorGenerationTests.swift"
Cohesion: 0.14
Nodes (16): VerifiedGooglePurchase, AccountMismatch, AlreadyLinked, Boolean, Int, Long, Map, Rejected (+8 more)

### Community 489 - ".decode"
Cohesion: 0.15
Nodes (9): ApiException, FakeVaultSupabase, Boolean, E2EMigrationMarker, Int, JsonObject, List, Map (+1 more)

### Community 490 - "OldClientURLProtocol"
Cohesion: 0.20
Nodes (7): BillingPurchaseRecord, EntitlementRepositoryTest, FakeBillingGateway, FixedAndroidClock, Boolean, Long, PrivateKey

### Community 491 - "ObsoleteVaultFilterTest"
Cohesion: 0.22
Nodes (8): 1. Causa, 2. Scelta: merge a tre vie sugli ID con «base» persistita per tabella, 3. Alternative scartate, 4. Fuori ambito (rischi residui, da tracciare), 5. Test di regressione, 6. Decisione da registrare (la scrive Codex in `.cantiere/DECISIONI.md`), 7. Prompt per Codex (una sessione), Progetto S-51d — cancellazioni nella sync (iOS + Android)

### Community 492 - "FontRegistrationTests"
Cohesion: 0.23
Nodes (10): account_values(), checked(), Cloud, Devices, free_emulator_port(), main(), ProbeError, run_probe() (+2 more)

### Community 493 - "AuditLogView"
Cohesion: 0.07
Nodes (29): AccountClosing, AccountRecord, AdvancedProtectionLocked, AdvancedProtectionTransitionInProgress, BackupMissing, BackupWriteFailed, BudgetRecord, CategoryRecord (+21 more)

### Community 495 - "Date"
Cohesion: 0.10
Nodes (16): LiveStoreKitGateway, StoreEntitlementSnapshot, StorePurchaseOutcome, failed, pending, productUnavailable, unverified, userCancelled (+8 more)

### Community 497 - ".testLiveSync"
Cohesion: 0.38
Nodes (4): Calendar, Date, Int, TransactionDisplayOrderTests

### Community 498 - "RecurringSeriesDetailView"
Cohesion: 0.06
Nodes (47): SplitCreditSwipeUiTest, Unit, rememberNotificationPermission(), LocalDate, PostponeOverdueDialog(), RescheduleDateSheet(), BarAction(), BtAlert() (+39 more)

### Community 499 - "1. Modello di minaccia"
Cohesion: 0.50
Nodes (4): 1.1 Cosa protegge, 1.2 Da chi, 1.3 Cosa NON protegge (va detto all'utente e sul sito), 1. Modello di minaccia

### Community 500 - "FilterChip"
Cohesion: 0.12
Nodes (25): BankConnectionControls(), BankConnectionStatusLabel(), BankInboxSnapshot, BankInboxStore, BankNotificationConnection, Boolean, BankAccountLinkEditor(), BankLinkedAccountsModal() (+17 more)

### Community 501 - "Fixture"
Cohesion: 0.04
Nodes (18): DemoShowcaseUITests, HabitsUITests, HideAmountsMovementsUITests, HideAmountsStatisticsUITests, XCUIElementQuery, HomeCompactSplitUITests, OverdueEndOfMonthUITests, XCUIElement (+10 more)

### Community 502 - "applyFileProtection"
Cohesion: 0.14
Nodes (14): BankMessageClass, balance, declined, document, `internal`, learnedIgnore, marketing, movement (+6 more)

### Community 503 - ".isEnabled"
Cohesion: 0.11
Nodes (13): ImportUndoReplaceS71s6Test, InMemoryImportStore, Boolean, File, ImportFile, Int, List, Map (+5 more)

### Community 504 - "E2EOperation"
Cohesion: 0.15
Nodes (22): AccountCleanupPlan, AccountDeletionImpact, ExpenseDeletionChoice, Boolean, Int, List, Map, Set (+14 more)

### Community 505 - "DaysRemainingPluralTests.swift"
Cohesion: 0.11
Nodes (14): ASAuthorizationAppleIDProvider, AppleCredentialAction, ignore, signOut, skipCheck, AppleCredentialCheckState, authorized, error (+6 more)

### Community 506 - "Row"
Cohesion: 0.20
Nodes (12): Occurrence, RecurrenceCalculator, RecurrenceException, RecurrenceExceptionCodec, RuleSnapshot, Calendar, Date, DateInterval (+4 more)

### Community 507 - "MoneyTrackerApp.swift"
Cohesion: 0.07
Nodes (26): MemoryNodeKind, category, counterparty, identifier, ledgerAccount, person, phrase, recurring (+18 more)

### Community 508 - "MoneyTrackerApp.swift"
Cohesion: 0.10
Nodes (17): CategoryStat, ChartProxy, CategoryStat, MonthStat, StatisticsView, CGFloat, Date, Decimal (+9 more)

### Community 511 - "Failure"
Cohesion: 0.32
Nodes (9): SplitReminderExpenseInfo, SplitReminderPlanner, SplitReminderRequest, Calendar, Date, Decimal, Int, SplitIndex (+1 more)

### Community 512 - "Scope"
Cohesion: 0.11
Nodes (14): ChangePasswordFixture, ChangePasswordView, CheckShape, DrawnCheck, Fake, Phase, done, form (+6 more)

### Community 513 - ".sortedForDisplay"
Cohesion: 0.24
Nodes (8): ISO8601DateFormatter, JSONDecoder, JSONEncoder, VaultJSON, E2ERowInteropTests, Data, Fixture, KeyPath

### Community 514 - "E2EMigratorGenerationTests.swift"
Cohesion: 0.06
Nodes (31): 1. How open-source / indie finance apps connect EU banks, and with whose credentials, 2. Enable Banking free "restricted mode" for personal use: exact terms, limits, Italian banks, 3. GoCardless Bank Account Data (ex-Nordigen): sign-up closure, 4. SimpleFIN Bridge: EU coverage and price, 5. Legality, ToS and app-store risks, 6. Technical feasibility on-device (iOS, no backend, E2E sync) and UX friction, Bring-your-own-key / user-owned aggregator accounts for EU bank connections (state as of Nov 2026), Cited Findings (+23 more)

### Community 515 - "E2EKeyStoreInstrumentedTest"
Cohesion: 0.09
Nodes (19): HorizontalAlignment, AddTransferView, Account, Binding, Date, TrailRisk, Transaction, DrawnCheckShape (+11 more)

### Community 516 - ".exchange"
Cohesion: 0.19
Nodes (9): Card, Binding, Decimal, Int, LocalizedStringKey, UUID, WhatIfBaseline, WhatIfHypothesis (+1 more)

### Community 517 - ".owns"
Cohesion: 0.12
Nodes (9): MemoryAccessMode, readOnly, readWrite, MemoryLimits, MemoryScopeDefaults, Int32, MemoryService, Int (+1 more)

### Community 518 - "SyncAccountLinkHttpTest"
Cohesion: 0.18
Nodes (21): AdvancedProtectionRow(), AdvancedProtectionSheet(), clearClipboardLater(), findActivity(), Activity, Boolean, Context, E2EController (+13 more)

### Community 519 - "GoldenURLProtocol"
Cohesion: 0.18
Nodes (18): background(), coin(), draw_coin(), fall_time(), font(), frame(), jar_layer(), label() (+10 more)

### Community 520 - ".nativeRows"
Cohesion: 0.21
Nodes (10): SplitReminderNotificationCenter, SplitReminderScheduler, Calendar, DateComponents, Never, SplitReminderRequest, Task, Void (+2 more)

### Community 521 - "ObsoleteVaultURLProtocol"
Cohesion: 0.08
Nodes (18): FileManager, URL, GoogleSignInCoordinator, SocialLogin, Locale, ActiveStagingRegistry, Set, AppCacheCleaner (+10 more)

### Community 522 - "RecurringSeriesDetectorTests"
Cohesion: 0.38
Nodes (4): RecurringSeriesDetectorTests, Calendar, Date, Int

### Community 523 - ".forceReset"
Cohesion: 0.13
Nodes (19): EqualSharesResult, BigDecimal, Boolean, Instant, Int, JsonPrimitive, List, Map (+11 more)

### Community 524 - "e2e-vectors.py"
Cohesion: 0.15
Nodes (11): Fixture, ImportJournalHeaderTests, Data, Date, ImportApplier, ImportBackupStorage, ImportFlowModel, ImportJournal (+3 more)

### Community 525 - "AddTransactionView.swift"
Cohesion: 0.16
Nodes (12): people, Dataset, SeededRNG, SplitStressTests, Decimal, Int, SplitPaymentSnapshot, SplitResult (+4 more)

### Community 526 - "E2ECryptoTests.swift"
Cohesion: 0.07
Nodes (29): 0. Cose da sapere prima (valgono per molte banche), 10. Fineco, 11. Banca Mediolanum, 12. ING Italia, 13. Banca Widiba, 14. Mediobanca Premier (ex CheBanca!), 15. Revolut, 16. N26 (+21 more)

### Community 527 - "SchemaMigration.swift"
Cohesion: 0.12
Nodes (17): Ambiguous, AmountExtractionResult, AmountParser, AmountRole, Found, InvalidValue, Boolean, Int (+9 more)

### Community 529 - "MonthlyPlannedBalanceTests"
Cohesion: 0.29
Nodes (8): Fixture, ModelContainer, ModelContext, Set, SyncService, UserDefaults, UUID, SyncLostTransactionTests

### Community 530 - "Theme.kt"
Cohesion: 0.23
Nodes (15): BuyNowButton(), errorMessage(), android, Boolean, FullAccessReason, Modifier, PaywallContext, openUrl() (+7 more)

### Community 532 - "CodingKeys"
Cohesion: 0.11
Nodes (18): Step, a0, a1, a2, a3, a4, a5, a6 (+10 more)

### Community 533 - "AddTransactionView.swift"
Cohesion: 0.15
Nodes (5): HomeHeroFooterTests, Calendar, Date, Int, ModelContainer

### Community 534 - "6. Flussi UI (stile «Sentiero»)"
Cohesion: 0.22
Nodes (9): 6.1 Form movimento (`Views/AddTransactionView.swift`, Android `ui/forms/AddTransactionForm.kt`), 6.2 Righe in Movimenti e Ultimi movimenti (`Views/Components/MovementRow.swift`, `TransactionsView.swift`, `DashboardView.swift`; Android `ui/screens/TransactionRow.kt`), 6.3 Home (`DashboardView.swift`, Android `HomeScreen`), 6.4 Dettaglio credito (nuova `Views/Splits/SplitDetailView.swift`, Android `ui/screens/SplitDetailScreen.kt`), 6.5 Foglio «Registra incasso» (`Views/Splits/AddSplitPaymentSheet.swift`), 6.6 Riepilogo per persona (`Views/Splits/SplitPeopleView.swift`), 6.7 Promemoria e notifica, 6.8 Impostazioni (`SettingsView.swift`, Android impostazioni) (+1 more)

### Community 535 - "AuditLogView"
Cohesion: 0.10
Nodes (10): BackupV2SplitsS88Test, FixedStore, Boolean, ByteArray, E, File, List, Snapshot (+2 more)

### Community 536 - "RecurrenceCancelAndHomeUITests"
Cohesion: 0.14
Nodes (13): Flag, ImportCollaudoS71s4Tests, SaveFailure, Scenario, Decimal, ImportApplier, ImportApplyResult, ImportBackupStorage (+5 more)

### Community 537 - "CacheInvalidationTests"
Cohesion: 0.21
Nodes (14): Applying, fromApply(), fromRead(), Idle, ImportFailure, ImportFileAccessError, ImportFlowPhase, ImportApplyError (+6 more)

### Community 538 - "ProjectionAndOverdueCacheTests"
Cohesion: 0.07
Nodes (19): BankDraftItem, BankProfile, DraftSnapshotForDedup, ExistingTxForDedup, MerchantMemoryRule, MovementKind, NotificationEnvelope, ParseOutcome (+11 more)

### Community 539 - "FuturePlannedRulesTest"
Cohesion: 0.14
Nodes (13): amountKey(), ImportDefaultCategories, ImportDeterministicUuid, ImportTextNormalizer, BigDecimal, Boolean, Int, Map (+5 more)

### Community 540 - ".testShowcaseScreens"
Cohesion: 0.16
Nodes (9): Fixture, ImportFlowModelTests, StubSyncCoordinator, Data, ImportFlowModel, MainActor, ModelContainer, Set (+1 more)

### Community 541 - "Phase"
Cohesion: 0.22
Nodes (5): SplitFlowUITests, Decimal, Int, TimeInterval, XCUIElement

### Community 542 - "PIANO DEI LAVORI"
Cohesion: 0.50
Nodes (3): Aperti dal giro del 15/12 sera, PIANO DEI LAVORI, Proposte prodotto · Android e collegamento bancario

### Community 543 - "NameSuggestionSource"
Cohesion: 0.25
Nodes (8): 4.1 Dovuto, 4.2 Validità (uno split non valido è ignorato nei conti e segnalato «Da sistemare»), 4.3 Ricevuto e applicato (per persona), 4.4 Stato e credito, 4.5 Statistiche (D2, D3), 4.6 Previsioni («a conti fatti», D1, A7, A8), 4.7 Esempio di riferimento (vettore V1), 4. Regole di calcolo (funzione pura, identica iOS/Android)

### Community 544 - "VaultRemote.swift"
Cohesion: 0.31
Nodes (4): Boolean, Int, List, PdfReportTest

### Community 545 - ".habits"
Cohesion: 0.29
Nodes (5): List, RecurringSeries, SplitIndex, ZoneId, SplitConsumers

### Community 546 - "TransactionsSecondaryChips"
Cohesion: 0.11
Nodes (24): accessibilita(), AXE, BASE, cliccaTutto(), confrontaScreenshot(), controllaLink(), controllaPagina(), differenze (+16 more)

### Community 547 - "AddTransactionView.swift"
Cohesion: 0.32
Nodes (4): ImportJournalCodec, ImportMode, Instant, UUID

### Community 548 - "Appendice S-80d · SQL"
Cohesion: 0.29
Nodes (7): A.0 Scelte (cosa, perché, alternative scartate), A.1 Script (da incollare UNA volta; rieseguirlo non fa danni), A.2 Istruzioni per Matteo (S-80d2) — sono anche in `PER-MATTEO.md`, A.3 Script di ritorno (SOLO se Matteo lo chiede), A.4 Cosa vede ogni versione dell'app dopo lo script, A.5 Lavoro per le imprese, Appendice S-80d · SQL

### Community 549 - "E2EOperation"
Cohesion: 0.26
Nodes (5): E2EProtectionUiTest, Boolean, Int, Long, Set

### Community 550 - "MovementRow"
Cohesion: 0.09
Nodes (24): FreshRow, Kind, expense, income, transfer, MovementRow, Role, archived (+16 more)

### Community 551 - ".testLiveSync"
Cohesion: 0.25
Nodes (5): ImportStoreActor, ImportTransactionSnapshot, SplitPaymentSnapshot, SplitSnapshot, Transaction

### Community 552 - "Fixture"
Cohesion: 0.20
Nodes (5): BankClassificationVectorsTest, BankProfile, File, List, Long

### Community 553 - "UploadMode"
Cohesion: 0.22
Nodes (9): CodingKeys, accounts, budgets, categories, goals, recurringRules, splitPayments, splits (+1 more)

### Community 554 - ".historyMovement"
Cohesion: 0.15
Nodes (12): JSONExportFile, TransferRepresentation, CSVFile, CurrencyConfirmSheet, SettingsView, Int, Int64, Never (+4 more)

### Community 555 - "Type.kt"
Cohesion: 0.11
Nodes (18): CodingKeys, amount, archivedAt, createdAt, date, direction, expenseTransactionId, id (+10 more)

### Community 556 - ".perform"
Cohesion: 0.09
Nodes (22): 0. Indice, 14. Legame con S-92, S-89 e il modello economico, 17. Task (ramo `feature-notifiche-banca` da `main` **dopo** la riunione S-92; S-83a/S-83b/S-83m/S-83h1 prima, in worktree), 19. Rischi, 1. Obiettivo e perimetro, 20. Decisioni da approvare da Matteo (S-83z), 21.1 Scopo e flusso utente, 21.2 Modello dati (riutilizzabile da PSD2) (+14 more)

### Community 557 - ".isEnabled"
Cohesion: 0.18
Nodes (10): ModelContext, SBSplit, SBSplitPayment, SplitSyncMerge, Date, Decimal, Encoder, Int (+2 more)

### Community 558 - ".compute"
Cohesion: 0.08
Nodes (33): BudgetDuplicateKey, GoalDuplicateKey, ImportPlanner, BigDecimal, Boolean, ImportAccountSnapshot, ImportAppSnapshot, ImportBudgetSnapshot (+25 more)

### Community 559 - "RecurringSeriesDetailView"
Cohesion: 0.15
Nodes (7): AndroidStorePersistence, CachedServerEntitlement, InMemoryStorePersistence, LocalTrialAnchor, SecretKey, StorePersistence, StoreSecureState

### Community 560 - "CategoryFlowUITests"
Cohesion: 0.27
Nodes (7): ImportSyncCoordinating, LiveImportSyncCoordinator, ImportPlan, ModelContext, Set, SyncService, UUID

### Community 561 - "ExportsTest"
Cohesion: 0.24
Nodes (12): android, Boolean, Int, List, LocalDate, Set, Unit, ZoneId (+4 more)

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
Cohesion: 0.32
Nodes (4): Instant, Int, ZoneId, RecurringSeriesDetectorTest

### Community 566 - "start"
Cohesion: 0.26
Nodes (9): Cache, MonthlyPlannedBalance, Account, Calendar, Date, Decimal, Int, PersistentIdentifier (+1 more)

### Community 567 - "ImportPlannerTests"
Cohesion: 0.26
Nodes (11): E2EGate, Boolean, Int, JsonObject, Locked, LockReason, Mode, Plain (+3 more)

### Community 568 - "Aggregatori PSD2 / Open Banking (AIS) a basso costo per sviluppatore singolo in Italia (stato fine 2026)"
Cohesion: 0.09
Nodes (21): Aggregatori PSD2 / Open Banking (AIS) a basso costo per sviluppatore singolo in Italia (stato fine 2026), Cited Findings, Cited Findings, Cited Findings, Cited Findings, Copertura delle banche italiane, uso da app mobile, durata consenso e profondità storico, Gaps, Gaps (+13 more)

### Community 569 - ".writeAutomaticBackup"
Cohesion: 0.22
Nodes (8): BigDecimal, Instant, Int, LocalDate, Long, Occurrence, ZoneId, MovementListLayoutTest

### Community 570 - "ImportJournalCodec"
Cohesion: 0.16
Nodes (10): RecurringSectionFilter, Calendar, Date, Decimal, Set, Transaction, RecurringSectionFilterTests, Calendar (+2 more)

### Community 571 - "SplitReminderScheduler"
Cohesion: 0.24
Nodes (11): ConditionalGuideAnchor, GuideAnchorModifier, GuideAnchorRecord, GuideAnchorRegistry, CGFloat, CGRect, UUID, View (+3 more)

### Community 572 - "ImportSyncCoordinating"
Cohesion: 0.14
Nodes (6): AppleNativeUserStore, UserDefaults, SupabaseManager, Date, SupabaseClient, UUID

### Community 573 - "ImportFlowModel"
Cohesion: 0.20
Nodes (5): FullAccessReason, ServerGrantState, StorePurchaseState, TrialRemainingDisplay, StorePolicyTest

### Community 574 - "ImportReaderTests"
Cohesion: 0.21
Nodes (3): ImportReaderTests, Data, Decimal

### Community 575 - "SplitFilterPeopleUITests"
Cohesion: 0.09
Nodes (34): Boolean, List, Modifier, Occurrence, SplitIndex, MovementSectionTotals, MovementTotalsBlock(), MovementTotalsKind (+26 more)

### Community 576 - "SplitCreditSegment"
Cohesion: 0.05
Nodes (44): vault, SyncTable, accounts, budgets, goals, recurringRules, splitPayments, splits (+36 more)

### Community 577 - ".put"
Cohesion: 0.20
Nodes (7): AddSpokenExpenseIntent, AddSpokenIncomeIntent, SpokenTransaction, IntentResult, LocalizedStringResource, ProvidesDialog, SpokenTransactionTests

### Community 578 - "SplitCreditList.kt"
Cohesion: 0.15
Nodes (17): canMarkForReimbursement(), creditList(), distinctSplitCount(), Boolean, Int, List, Map, Set (+9 more)

### Community 579 - ".assertParity"
Cohesion: 0.08
Nodes (31): AccountRecord, BackupExport, BudgetRecord, CategoryRecord, GoalRecord, RecurringRuleRecord, Account, Budget (+23 more)

### Community 580 - "ImportSupport.kt"
Cohesion: 0.03
Nodes (47): iosSupabase(), supabaseValue(), appleAuthorizeUrl(), refreshTokenFrom(), ImportLocalization, ImportMode, ImportOptions, Resources (+39 more)

### Community 581 - "LedgerFuzzTest"
Cohesion: 0.23
Nodes (5): Instant, Int, Long, LedgerFuzzTest, World

### Community 582 - "HomeOpenCreditsCard"
Cohesion: 0.16
Nodes (17): AccessEvaluation, AccessState, Days, EntitlementInputs, EntitlementPolicy, Expired, Full, FullAccessReason (+9 more)

### Community 583 - "Scenario"
Cohesion: 0.20
Nodes (12): ImportDirtyRollbackTests, SaveFailure, Scenario, ImportApplier, ImportBackupStorage, ImportFile, LiveImportSyncCoordinator, ModelContainer (+4 more)

### Community 584 - ".volumesAtRowLimitApplyReplaceUndoAndExpiredUndo"
Cohesion: 0.13
Nodes (10): ImportStressS71sTest, ByteArray, Dataset, Instant, Int, SplitStressTest, ExportRoundTripTest, Int (+2 more)

### Community 585 - "String"
Cohesion: 0.28
Nodes (5): BigDecimal, Boolean, List, SplitIndex, SplitHabitsConsumersTest

### Community 586 - ".planSplits"
Cohesion: 0.18
Nodes (8): GuideTipId, GuideGettingStartedProgress, GuideTipEngine, Boolean, Float, GuideTipAction, Int, Long

### Community 587 - ".plan"
Cohesion: 0.20
Nodes (11): LocalizedStringKey, SyncNotice, backOnline, failed, offline, recovered, SyncNoticeBanner, SyncNoticeTracker (+3 more)

### Community 588 - ".post"
Cohesion: 0.18
Nodes (13): BudgetAlert, MonthlyExpense, MonthlyStartSummary, Calendar, Date, DateInterval, Decimal, Int (+5 more)

### Community 589 - "SplitReminderScheduler"
Cohesion: 0.20
Nodes (9): AppLockState, UserDefaults, BiometricAuthenticating, AppLockStateTests, DeferredAuthenticator, StubAuthenticator, CheckedContinuation, Never (+1 more)

### Community 590 - ".makeDataset"
Cohesion: 0.16
Nodes (7): GuideTipContext, GuideTipSnapshot, GuideTipStorage, InMemoryGuideTipStorage, GuideTourAndTipsTest, File, Map

### Community 591 - "SplitCreditsFilterView"
Cohesion: 0.23
Nodes (6): ExportFilesUiTest, Float, List, PdfRenderer, Paint, Typeface

### Community 592 - ".planRounded"
Cohesion: 0.05
Nodes (23): Combine, CommonCrypto, CryptoKit, LocalAuthentication, Secret, passphrase, recovery, Failure (+15 more)

### Community 594 - "SplitVectorSamples"
Cohesion: 0.32
Nodes (4): Int, Long, ZoneId, MovementSectionTest

### Community 596 - "Call"
Cohesion: 0.08
Nodes (24): AmountUpdate, BankNotificationEngine, InstrumentEvidence, BankFormatCandidate, BankLexicon, BankProfile, Boolean, DraftSnapshotForDedup (+16 more)

### Community 598 - ".schemaStatements"
Cohesion: 0.16
Nodes (3): GuideGettingStartedProgress, GuideTourAndTipsTests, UserDefaults

### Community 600 - ".plan"
Cohesion: 0.18
Nodes (10): E2EProtectionRemovedTests, Fixture, E2EGate, E2EMigrationMarker, InMemoryRemote, ModelContainer, ModelContext, SyncService (+2 more)

### Community 601 - "AuditLog"
Cohesion: 0.21
Nodes (7): Fmt, BigDecimal, List, LocalDate, Locale, Resources, YearMonth

### Community 602 - ".evaluate"
Cohesion: 0.19
Nodes (8): BigDecimal, Boolean, List, LocalDate, SplitParticipantResult, UUID, SplitPaymentLogic, ValidationState

### Community 603 - ".provideGlance"
Cohesion: 0.07
Nodes (24): RecurringMaterializer, Date, Int, ModelContext, RecurrenceCalculator, TimeZone, MovementListLayoutTests, Calendar (+16 more)

### Community 604 - "FakeServer"
Cohesion: 0.27
Nodes (3): CacheCleanupUITests, Int, XCUIElement

### Community 605 - "ImportJournal"
Cohesion: 0.18
Nodes (15): Kind, accounts, formats, ignored, names, transfers, MemoryPanelEntry, MemoryPanelRemoval (+7 more)

### Community 606 - "ImportApplyError"
Cohesion: 0.19
Nodes (6): ClassifierTest, Boolean, LastUsedCategory, List, Long, Set

### Community 608 - ".demoBackupData"
Cohesion: 0.08
Nodes (18): Keys, ShortcutRouter, Int, LocalizedStringKey, Set, TabShortcut, budgetHistory, fixedExpenses (+10 more)

### Community 609 - "PausingRemote"
Cohesion: 0.21
Nodes (6): Case, Int, JsonElement, JsonObject, SplitVectorSamples, SplitVectorsTest

### Community 610 - "GatedRemote"
Cohesion: 0.18
Nodes (11): 29.10 Parità iOS/Android e vettori condivisi, 29.1 Architettura, 29.2 Inventario dei segnali (chi scrive, chi legge), 29.3 Schema SQL v1 (`memory-schema-v1.sql`), 29.4 Apprendimento (scrittura) — regole, 29.5 Fiducia (nessun punteggio mostrato all'utente), 29.6 Dimenticare, correggere, azzerare, vedere, 29.7 Prestazioni e dimensioni (+3 more)

### Community 611 - "AddTransactionForm.kt"
Cohesion: 0.29
Nodes (6): Boolean, List, Long, ZoneId, TransactionOps, TransferInput

### Community 612 - "SplitRowPresentation.kt"
Cohesion: 0.32
Nodes (11): Archived, Invalid, Resources, SplitIndex, make(), Open, ReadOnlyFuture, Reimbursement (+3 more)

### Community 613 - ".buildV2"
Cohesion: 0.05
Nodes (66): BankIdentifierKind, normalizeWalletLast4(), BankInboxStore, BankAccountLink, BankInboxSnapshot, BankNotificationConnection, BankTransferPair, BankTransferPairingResult (+58 more)

### Community 614 - "AddSplitPaymentSheet"
Cohesion: 0.22
Nodes (10): AddSplitPaymentSheet, BankProposal, Account, BankDraftItem, Date, Decimal, SplitParticipantResult, SplitResult (+2 more)

### Community 615 - "SplitFormRegressionUITests"
Cohesion: 0.37
Nodes (3): SplitFormRegressionUITests, Int, XCUIElement

### Community 616 - ".from"
Cohesion: 0.20
Nodes (9): 0. Indice, 10. Logout e cambio utente (nessuna mescolanza), 16. Task (ramo `feature-login` da `main` **dopo** la riunione S-88), 17. Rischi, 18. Decisioni di Matteo — ✅ approvate il 2026-12-01 17:10 (S-89z), 1. Obiettivo, 2. Stato attuale (letto nel codice il 2026-12-01), 7. Email nascosta Apple (Private Email Relay) (+1 more)

### Community 617 - "QuietSync"
Cohesion: 0.24
Nodes (5): ImportS71sRegressionTests, QuietSync, Data, Set, UUID

### Community 618 - ".loadActiveJournal"
Cohesion: 0.23
Nodes (6): Copy, Boolean, List, ZonedDateTime, MonthlyStartSingleReminderTest, Element

### Community 619 - ".message"
Cohesion: 0.31
Nodes (7): Instant, List, Locale, ZoneId, Line, SplitShareText, Templates

### Community 620 - "WhatIfSheet"
Cohesion: 0.14
Nodes (11): BankEntry, BankListenerRuntime, BankNotificationListener, KnownBankApps, Boolean, Context, List, Set (+3 more)

### Community 621 - "SpyLiveSyncCoordinator"
Cohesion: 0.15
Nodes (10): AppReveal, Never, Task, Void, OpeningGate, Date, Never, Task (+2 more)

### Community 622 - ".isDuplicate"
Cohesion: 0.25
Nodes (4): ImportReadOnlyGuardTests, StubCoordinator, Set, UUID

### Community 623 - ".rows"
Cohesion: 0.04
Nodes (86): BankWalletAccountToggleCard(), BankInboxSnapshot, AppViewModel, BucktrailApp(), Boolean, LocalDate, ZoneId, Refreshable() (+78 more)

### Community 624 - ".rows"
Cohesion: 0.22
Nodes (9): 7.0 Normalizzazione del testo (prima di tutto), 7.1 Filtro di scarto (`NoiseFilter`) — esito `drop`, nulla viene salvato, 7.2 Importi (`AmountParser`) — `Decimal`/`BigDecimal`, mai `Double`, 7.3 Direzione e tipo, 7.4 Ultime cifre, esercente, 7.5 Data, 7.6 Profili (`bank-profiles-v1.json`, dati inclusi nell'app), 7.7 Tabella di casi (minimo; i vettori completi ≥ 120 in S-83a) (+1 more)

### Community 625 - "ImportDateFastPathS71s1bTests"
Cohesion: 0.33
Nodes (4): ImportDateFastPathS71s1bTests, Date, Int, ISO8601DateFormatter

### Community 626 - "SplitLocalizationTests"
Cohesion: 0.36
Nodes (4): ByteArray, Context, File, ShareFiles

### Community 627 - "Collegare le banche senza pagare il canone"
Cohesion: 0.22
Nodes (8): Classifica consigliata e confronto, Collegare le banche senza pagare il canone, Conclusione, Copertura delle banche di Matteo, opzione per opzione, Gli aggregatori: nessun piano gratuito per un'app con molti utenti, Le vie senza PSD2: già quasi pronte in Bucktrail, Perché il canone esiste: la licenza la può avere solo una società, «Porta la tua chiave»: legale per l'utente, zona grigia per chi vende

### Community 628 - ".diff"
Cohesion: 0.29
Nodes (10): Device, AnyCancellable, InMemoryRemote, ModelContainer, ModelContext, SyncService, Transaction, UserDefaults (+2 more)

### Community 630 - ".world"
Cohesion: 0.08
Nodes (31): AmountMatch, Approx, BankExistingSingleSideTransferMatch, BankSingleTransferHint, BankTransferAmbiguousChoice, BankTransferConversionUndoToken, BankTransferDraft, BankTransferPair (+23 more)

### Community 631 - "ProtectedDevice"
Cohesion: 0.16
Nodes (6): ModelConfiguration, ListSortingTests, SchemaMigrationTests, UUID, SplitPersistenceTests, Decimal

### Community 632 - "RecurringMaterializer"
Cohesion: 0.11
Nodes (17): CoordinateSpaceConverter, Coordinator, HorizontalPan, BalanceTrail, CGFloat, Context, Date, Decimal (+9 more)

### Community 633 - ".applySplitWrites"
Cohesion: 0.14
Nodes (13): ImportFlowModel, L(), ImportApplier, ImportApplyResult, ImportAppSnapshot, ImportFile, ImportInvalidRow, ImportOptions (+5 more)

### Community 634 - "Phase"
Cohesion: 0.23
Nodes (8): BankLexicon, BankNotificationClassifier, CounterpartyRole, Boolean, Int, MessageClass, MovementTerm, parseJson()

### Community 635 - "CodingKeys"
Cohesion: 0.27
Nodes (3): GuideS91UITests, TimeInterval, XCUIElement

### Community 636 - "ImportColloadoRegressionTests"
Cohesion: 0.22
Nodes (11): BalanceWidget, BalanceWidgetReceiver, hide(), BigDecimal, Boolean, Context, make(), WidgetContent (+3 more)

### Community 637 - ".testGermanAXXLVerificationScreens"
Cohesion: 0.18
Nodes (9): ListenerView, OutsideTapListener, CGRect, Context, UIGestureRecognizer, Void, View, NSCoder (+1 more)

### Community 638 - "SplitShareIntent"
Cohesion: 0.29
Nodes (4): Context, Resources, SplitShareIntent, SplitShareText

### Community 639 - "Commissione Suprema — import S-71, secondo giro (2026-11-30)"
Cohesion: 0.25
Nodes (7): Commissione Suprema — import S-71, secondo giro (2026-11-30), Correzioni fatte, Note non bloccanti (nessun task), Primo passaggio (prima delle correzioni), Secondo passaggio (dopo le correzioni), Verdetto, Verifiche

### Community 640 - "AddTransactionDoneToggleTests"
Cohesion: 0.32
Nodes (3): GermanAccessibilityUITests, Int, XCUIElement

### Community 641 - "IntentLocalizationTests"
Cohesion: 0.24
Nodes (9): out, BucktrailBrandMark, BucktrailLogo, BucktrailMarkFrame, BucktrailOpeningView, BucktrailPalette, CGFloat, GraphicsContext (+1 more)

### Community 642 - ".build"
Cohesion: 0.24
Nodes (10): BigDecimal, Boolean, List, LocalDate, Occurrence, Set, YearMonth, ZoneId (+2 more)

### Community 643 - "ImportLimits"
Cohesion: 0.10
Nodes (18): CategoryTint, AccountRow, AccountsView, AddAccountView, BankCatalogRoute, draft, saved, Account (+10 more)

### Community 644 - ".failedJournalWriteClearsPreviousJournalAndWarnsNoUndo"
Cohesion: 0.34
Nodes (6): Boolean, Long, LocalTrialAnchor, TrustedClock, TrustedClockReading, TrustedClockState

### Community 646 - "QuietSync"
Cohesion: 0.25
Nodes (8): SplitReminderExpensesTests, Calendar, Date, Int, SplitIndex, SplitReminderExpenseInfo, SplitReminderRequest, UUID

### Community 647 - ".forceReset"
Cohesion: 0.33
Nodes (3): ImportCommissioneGiro2Tests, JournalFailure, ImportFile

### Community 648 - ".placeholderSignature"
Cohesion: 0.29
Nodes (7): 10.1 Cosa Apple permette (e cosa no), 10.2 Azione «Registra da notifica» (`MoneyTracker/BankNotifications/Intents/RegisterFromNotificationIntent.swift`), 10.3 Azione «Registra pagamento Wallet» (`RegisterWalletTransactionIntent.swift`), 10.4 Automazione Messaggi (SMS della banca), 10.5 Guida passo passo in app (iOS), 10.6 Riconciliazione (F8), 10. iOS: Comandi, App Intent, Wallet, Messaggi

### Community 649 - "OverduePlannedMovementsTest"
Cohesion: 0.29
Nodes (7): 8.1 Entrate vs uscite, 8.2 Doppioni tra sorgenti diverse (banca + Nexi + Wallet + SMS), 8.3 Doppioni con movimenti già nel database (manuali, ricorrenti, o arrivati da un altro dispositivo via sync), 8.4 Preautorizzazioni e storni, 8.5 Nexi «Pull» e notifiche senza importo, 8.6 Valute diverse dall'euro, 8. Entrate/uscite, doppioni, preautorizzazioni, storni, Nexi

### Community 650 - "9. Setup e Installazione"
Cohesion: 0.23
Nodes (7): BigDecimal, Boolean, Int, Long, Occurrence, ZoneId, MovementSectionTotalsTest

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
Cohesion: 0.08
Nodes (20): ModelContext, OverdueConfirmDelay, endOfMonth, nextDay, nextMonth, oneWeek, threeDays, RescheduleDateSheet (+12 more)

### Community 657 - "RecoveryKeyCard"
Cohesion: 0.33
Nodes (6): 19.1 Nomi nuovi, 19.2 Occorrenze trovate (grep reale del 2026-12-01, `main` @047cdc9), 19.3 S-89i · cosa fa l'impresa (worktree `../MoneyTracker-s89i`, ramo `s89i-identificativo` da `main` dopo la riunione S-88), 19.4 Verifiche di S-89i (tutte obbligatorie, esito in CONSEGNA), 19.5 S-89i2 · Come Matteo non perde i suoi dati (iPhone e Android), 19. Cambio identificativo app → `com.bucktrail.app` (D6 b · task S-89i e S-89i2)

### Community 658 - "8. Cancellazione account e revoca"
Cohesion: 0.33
Nodes (6): 8.1 iOS, utente con identità Apple (obbligo App Store 5.1.1(v) + TN3194), 8.2 Edge Function `apple-revoke` (`03_CODICE/supabase/functions/apple-revoke/index.ts`, Deno/TypeScript), 8.3 Android, account con identità Apple (entrato con email+password, §6.6), 8.4 Google, 8.5 Cosa si cancella, 8. Cancellazione account e revoca

### Community 660 - "SplitShareTextAndPaymentLogicTest"
Cohesion: 0.20
Nodes (11): BankFormatCandidate, BankFormatConfirmation, BankFormatFeedback, BankLearnedFormat, fromJson(), JsonObject, Long, MovementKind (+3 more)

### Community 663 - "1. Visione e Posizionamento"
Cohesion: 0.22
Nodes (9): 22.1 Cosa cambia alla luce delle fonti, 22.2 Come il filtro attribuisce un ruolo ai valori, 22.3 Una memoria condivisa dai flussi dell'app, 22.4 Come verificare la copertura, 22.5 Ordine di implementazione, 22.6 Memoria di sistema · architettura scelta per S-83, 22.7 Inventario di ciò che Bucktrail può ricordare, 22.8 Piano esecutivo · partire dai difetti della versione corrente (+1 more)

### Community 664 - "SplitStore"
Cohesion: 0.14
Nodes (13): MovementSectionTotals, MovementSectionTotalsValue, MovementTotalsBlock, Decimal, Occurrence, SplitIndex, Transaction, MovementSectionTotalsTests (+5 more)

### Community 669 - "ModelContext"
Cohesion: 0.27
Nodes (4): BankAssociationVectorsTests, Data, V, UIUserInterfaceStyle

### Community 675 - "AuditLogView"
Cohesion: 0.13
Nodes (16): FloatingTabBar, Animation, CGFloat, Int, LocalizedStringKey, Never, Task, Void (+8 more)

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
Cohesion: 0.16
Nodes (12): AnimatablePair, BalanceTrail, CGSize, Decimal, GraphicsContext, Int, Set, TrailCanvas (+4 more)

### Community 682 - "SplitFormUnitTests"
Cohesion: 0.18
Nodes (11): Boolean, LocalDate, Map, Modifier, SplitCreditSegment, SplitIndex, Unit, UUID (+3 more)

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

### Community 691 - "3. Vincoli e decisioni"
Cohesion: 0.67
Nodes (3): 3.1 Vincolanti (di Matteo, PIANO S-89), 3.2 Dell'architetto, 3. Vincoli e decisioni

### Community 692 - "5. Schermata e badge"
Cohesion: 0.67
Nodes (3): 5.1 Struttura (colori `[?]`, §12.3), 5.2 Badge «Ultimo usato», 5. Schermata e badge

### Community 695 - "RecurrenceCalculator"
Cohesion: 0.29
Nodes (6): BankConnectionStatus, BankNotificationConnection, connection(), connectionStatus(), Boolean, BankNotificationConnectionTest

### Community 696 - "StorePaywallContent"
Cohesion: 0.22
Nodes (10): AppOpenLog, AppOpenMonth, Day, Context, Int, LocalDate, Set, YearMonth (+2 more)

### Community 697 - "StorePolicyTest"
Cohesion: 0.35
Nodes (6): RecurringSeries, RecurringSeriesDetector, Date, Decimal, Int, Transaction

### Community 698 - "HttpHostileServerTest"
Cohesion: 0.31
Nodes (4): HttpSupabaseApiGoldenTest, Int, LoopbackServer, Request

### Community 699 - "AuthSafariSheet"
Cohesion: 0.41
Nodes (11): api(), contact(), failure(), form(), pwField(), runReset(), runSignup(), show() (+3 more)

### Community 700 - "SocialAuthLogicTests.swift"
Cohesion: 0.43
Nodes (4): AccountBalanceCache, Account, Decimal, PersistentIdentifier

### Community 701 - "MovementSectionTotalsTest"
Cohesion: 0.30
Nodes (11): main(), makeDeps(), makeStoreDb(), runTest(), sha256Hex(), AppleTransactionClaims, EntitlementRow, GooglePurchaseInfo (+3 more)

### Community 702 - "PlayBillingGateway"
Cohesion: 0.12
Nodes (27): arrowPath(), at(), BucktrailBrandMark(), BucktrailLogo(), BucktrailMarkFrame, BucktrailOpeningOverlay(), drawBars(), Boolean (+19 more)

### Community 703 - ".now"
Cohesion: 0.15
Nodes (12): Aggiornamento sera (veloce), Bug, Cantiere, CHECKPOINT — MoneyTracker (Bucktrail), Cose che deve fare Matteo, Domani si riparte così, Fatto dall'ultimo checkpoint (11/12 22:11), Siamo qui (+4 more)

### Community 704 - "RelayHintStore"
Cohesion: 0.33
Nodes (8): AccountSwipeAction, Boolean, MovementSwipeAction, RowSwipeSpec, SwipeDescriptor, SwipeEdge, SwipeRules, SwipeTone

### Community 705 - "TrustedClockState"
Cohesion: 0.38
Nodes (5): LocalTrialAnchor, TimeInterval, TrustedClock, TrustedClockReading, TrustedClockState

### Community 706 - "LoginMethod"
Cohesion: 0.25
Nodes (7): Jdbc, Any, File, Int, List, Map, Migration3To4Test

### Community 707 - "SocialAuthAndroidTest"
Cohesion: 0.18
Nodes (7): Activity, Boolean, Flow, List, PlayBillingGateway, BillingClient, ProductDetails

### Community 708 - ".rule"
Cohesion: 0.21
Nodes (11): Activating, Disabling, E2EController, Locked, Off, On, Protection, Reason (+3 more)

### Community 709 - "StoreErrorMessage"
Cohesion: 0.29
Nodes (7): StoreErrorMessage, genericPurchaseError, offlinePurchase, productUnavailable, restoreFailed, restoreNotFound, unverifiedPurchase

### Community 710 - "SettingsView"
Cohesion: 0.25
Nodes (7): Jdbc, Any, File, Int, List, Map, Migration4To5Test

### Community 711 - "StorePolicyTests.swift"
Cohesion: 0.30
Nodes (5): MonthlyStartNotificationTests, Calendar, Date, Int, ModelContainer

### Community 712 - "NotificationEnvelope"
Cohesion: 0.29
Nodes (5): ImportStressS71sTests, PeakMemory, Data, Int, UInt64

### Community 713 - "TransactionOps"
Cohesion: 0.30
Nodes (6): Acc, AuditRestoreCodec, Bud, G, Snapshot, Tx

### Community 714 - "ScriptedApi"
Cohesion: 0.32
Nodes (5): AppScreenSweepDarkUITests, AppScreenSweepEnglishUITests, AppScreenSweepUITests, Int, XCUIApplication

### Community 715 - ".rows"
Cohesion: 0.17
Nodes (13): GuideBubblePlacement, GuideCatalog, GuideFeatures, GuideMapDefinition, GuideMapPin, GuidePinPlacement, GuideTipAction, GuideTipDefinition (+5 more)

### Community 716 - "StubStoreGateway"
Cohesion: 0.29
Nodes (7): 28.1 Principio, 28.2 Candidati (tutte le condizioni), 28.3 Indizi che i due lati sono lo stesso denaro (servono per T1), 28.4 Livelli di proposta, 28.5 Ordine di arrivo, fusione, annullamento, 28.6 Primo lato già confermato, movimenti già presenti, 28. Strato 4 · Trasferimenti tra conti propri su app diverse (estende §23.7–23.8)

### Community 717 - "BankNotificationEngineTests.swift"
Cohesion: 0.18
Nodes (11): Credit, BankDraftItem, BigDecimal, ExistingTxForDedup, Int, List, Long, MemoryGraph (+3 more)

### Community 718 - "StubEntitlementsTransport"
Cohesion: 0.19
Nodes (8): ProjectionRules, Calendar, Date, Transaction, ProjectionRulesTests, Calendar, Date, Int

### Community 720 - ".init"
Cohesion: 0.27
Nodes (10): BankTransferPairEditorSheet, Account, BankAccountAssociation, BankDraftAccounts, BankDraftItem, BankTransferPair, Category, Date (+2 more)

### Community 721 - "RequiresFullAccessModifier"
Cohesion: 0.27
Nodes (6): FullAccessGate, RequiresFullAccessModifier, PaywallContext, View, Void, View

### Community 722 - ".parseDecimal"
Cohesion: 0.26
Nodes (6): ImportJournal, Appendable, BigDecimal, ImportEntityCounts, JsonObject, JsonArray

### Community 726 - ".matches"
Cohesion: 0.25
Nodes (8): RecurringTimeTravelStressTests, Calendar, Date, Int, ModelContainer, ModelContext, RecurringMaterializer, Set

### Community 727 - "SplitMix64"
Cohesion: 0.21
Nodes (9): Boolean, JsonObject, Map, Result, UUID, Occurrence, occurrenceId(), RecurrenceException (+1 more)

### Community 728 - "Decimal"
Cohesion: 0.22
Nodes (9): PianificaView, Budget, BudgetSortKey, Goal, GoalSortKey, Int, LocalizedStringKey, SortSpec (+1 more)

### Community 729 - "StoreHomeBannerView"
Cohesion: 0.23
Nodes (8): PausingRemote, InMemoryRemote, MainActor, Row, Set, UUID, Void, SyncPullPushRaceTests

### Community 731 - "FullAccessGate"
Cohesion: 0.44
Nodes (4): FullAccessGate, Boolean, StateFlow, PaywallContext

### Community 733 - "RowInteropTest"
Cohesion: 0.04
Nodes (85): Decodable, VaultKey, SaveVector, AccountDTO, ConnectionDTO, ExpectResolveDTO, ExpectWalletPairDTO, IdentifierDTO (+77 more)

### Community 734 - "GoogleSignInCoordinator.swift"
Cohesion: 0.17
Nodes (10): CATEGORIE, dirLh, lh, OUT, perTipo, principali, r, raggruppati (+2 more)

### Community 735 - "CodingKeys"
Cohesion: 0.33
Nodes (3): E2EProtectionRemovedUiTest, Boolean, Long

### Community 736 - "CodingKeys"
Cohesion: 0.13
Nodes (9): Migration3To4InstrumentedTest, SplitParticipantSnapshot, SplitPaymentSnapshot, SplitSnapshot, SplitTxSnapshot, SplitConsumersTest, SplitCreditListTest, SplitDeletionTest (+1 more)

### Community 738 - "MovementSectionTest"
Cohesion: 0.28
Nodes (8): AppOpenLog, AppOpenMonth, Day, Calendar, Date, Int, Set, UserDefaults

### Community 739 - "MoneyTrackerApp.swift"
Cohesion: 0.29
Nodes (6): Commissione Suprema — ramo notte-lancio — 2026-12-02 (notte), Difetti trovati e corretti dal collaudatore, Esiti della suite (numeri veri), Ricollaudo dei difetti del primo collaudo, Rischi noti, Voti finali (dopo 1 giro di correzioni)

### Community 740 - "BankNotificationEngineTests"
Cohesion: 0.17
Nodes (9): BankNotificationChannel, androidNotification, iosNotification, iosSms, iosWallet, BankFingerprint, Int64, BankNotificationEngineTests (+1 more)

### Community 742 - "BankInboxStoreAndroidTest"
Cohesion: 0.21
Nodes (9): Charts, App Icon (Dark Mode, 1024x1024), App Icon (Light Mode, 1024x1024), App Icon (Tinted, 1024x1024), Date, ShareSheet, Any, Context (+1 more)

### Community 744 - "FilterChip"
Cohesion: 0.25
Nodes (8): Calendario, approvazione e consegna, Comunicazione sul lancio, Direttive social Bucktrail, Grafica e controllo prima della consegna, Prima di preparare ogni nuovo post, Regole dal 25/11/2026 (prevalgono su tutto quanto segue), Stile v2 (dal 23/11/2026, Post-5 in poi), Tre rubriche

### Community 745 - ".makeGate"
Cohesion: 0.35
Nodes (6): Case, MemoryReuseTests, Int, Int64, UUID, Vectors

### Community 746 - "RegisterWalletTransactionIntent"
Cohesion: 0.32
Nodes (5): BankFormatVectorsTests, Fixture, Ignore, Int64, Update

### Community 747 - "CacheInvalidationTests"
Cohesion: 0.23
Nodes (6): IPadDarkAppearanceProbeUITests, SiteScreenshotsEnglishUITests, SiteScreenshotsUITests, Int, XCUIApplication, XCUIElement

### Community 748 - ".parseJson"
Cohesion: 0.40
Nodes (3): BankProfilesLoader, BankProfile, List

### Community 749 - "HttpServerTimeFetcher"
Cohesion: 0.47
Nodes (3): HttpServerTimeFetcher, Long, ServerTimeFetcher

### Community 750 - "WhatIfSheet"
Cohesion: 0.23
Nodes (8): fold(), KeywordCategoryClassifier, Int, List, levenshtein(), stem(), BigDecimal, totalRemaining()

### Community 752 - "OverduePlannedUiTest"
Cohesion: 0.22
Nodes (6): RelayHintPolicy, RelayHintStore, Date, Int, TimeInterval, UserDefaults

### Community 753 - "ProjectionAndOverdueCacheTests"
Cohesion: 0.27
Nodes (7): ServerEntitlementsTests, StubEntitlementsTransport, Data, HTTPURLResponse, Int, URLRequest, throws

### Community 754 - ".classify"
Cohesion: 0.22
Nodes (4): NSCache, CategoryClassifying, KeywordCategoryClassifier, KeywordCategoryClassifierTests

### Community 756 - "TrailView"
Cohesion: 0.44
Nodes (4): AppLockCoverWindowController, Notification, UIHostingController, UIWindow

### Community 757 - "Phase"
Cohesion: 0.21
Nodes (15): ArrowEdge, GuideChapterDoneOverlay(), GuideChapterPickerOverlay(), GuideHostOverlay(), GuideMapOverlayLayer(), Boolean, GuideMapDefinition, GuideTourHost (+7 more)

### Community 760 - "21. S-83n · Memoria esercenti (nome personalizzato + categoria)"
Cohesion: 0.14
Nodes (23): Snapshot, ModelContext, SyncRow, SBAccount, SBBudget, SBGoal, SBRecurringRule, SBTransaction (+15 more)

### Community 761 - "Type.kt"
Cohesion: 0.31
Nodes (5): Authenticator, Boolean, Context, FragmentActivity, Int

### Community 763 - ".placeholderSignature"
Cohesion: 0.33
Nodes (6): 26.1 Ordine delle fonti per ogni campo, 26.2 Formati appresi (livello A: regole + memoria, senza regex scritte dall'utente), 26.3 Regole certe aggiunte al motore generico (valgono senza memoria), 26.4 Testo conservato per imparare (correzione di §6.3/§12.1), 26.5 Livelli A, B, C: valutazione onesta, 26. Strato 2 · Estrazione e «memoria dei formati»

### Community 768 - "FilterChip"
Cohesion: 0.16
Nodes (10): ImportFailure, Phase, applying, failed, idle, preview, reading, undoing (+2 more)

### Community 769 - "AccountBalanceCache"
Cohesion: 0.33
Nodes (4): HomeAccountOrder, Int, List, State

### Community 770 - "RevealableSecureFieldTests.swift"
Cohesion: 0.33
Nodes (6): 27.1 Definizioni, 27.2 Regole di decisione per un movimento a un solo lato (ordinate), 27.3 Più identificativi nella stessa notifica, 27.4 Wallet (Apple Wallet e Google Wallet), 27.5 Cosa si impara (passa alla memoria, §29), 27. Strato 3 · Associazione fonte → conto → identificativo (estende §9.2 e §23.9)

### Community 771 - "SignUpView"
Cohesion: 0.26
Nodes (6): AddCategoryView, CategoryManagementView, CategoryRow, Category, Int, Transaction

### Community 772 - ".migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData"
Cohesion: 0.22
Nodes (3): GuideS91UiTest, File, Long

### Community 773 - ".cleanupLegacyMonthlyReportIfNeeded"
Cohesion: 0.10
Nodes (20): CodingKey, CodingKeys, errorCount, ignoredCount, lastReceivedEpochSeconds, sourceId, sourceLabel, CodingKeys (+12 more)

### Community 774 - "MarkForReimbursementSheet"
Cohesion: 0.13
Nodes (12): Animatable, CountingAmount, HomeHeroCard, HomeHeroFooterState, BalanceTrail, Date, Decimal, TrailRisk (+4 more)

### Community 775 - "SchemaMigration.swift"
Cohesion: 0.07
Nodes (39): LocalizedError, AccountSnapshot, AuditLogger, BudgetSnapshot, Entry, GoalSnapshot, RestoreError, alreadyExists (+31 more)

### Community 776 - "TransactionsSecondaryChips"
Cohesion: 0.40
Nodes (5): 0.1 Filtro generico · revisione del 2026-12-04, Casi di accettazione aggiuntivi, Doppioni, aggiornamenti e storni, Interpretazione ed esiti, Regole per i campi

### Community 777 - "OverdueEndOfMonthTests"
Cohesion: 0.18
Nodes (10): Avanzamento, Barra, Barra nuova, pannelli a pressione lunga, calendario, guida — deciso con Matteo il 2026-12-13, Calendario, Fluidità e velocità in tutta l'app (aggiunto da Matteo il 2026-12-13, a lavoro in corso), Giro guidato, Icone in alto a destra, Pressione lunga (1 secondo) (+2 more)

### Community 778 - "UploadMode"
Cohesion: 0.40
Nodes (5): 25.1 Classi, 25.2 Ordine di decisione (il primo che decide vince), 25.3 Lessici, 25.4 «Ignora messaggi come questo» (apprendimento della classificazione), 25. Strato 1 · Classificazione (estende §7.1 e §0.1 «Interpretazione ed esiti»)

### Community 780 - ".checkFixedExpenseSwipe"
Cohesion: 0.29
Nodes (4): Int, Long, RecordedBankTransferUiTest, AtomicLong

### Community 781 - "PlanningBudgetCard"
Cohesion: 0.18
Nodes (7): SplitPaymentSnapshot, SplitSnapshot, toSnapshot(), RuleSnapshot, Instant, Int, MonthlyStartNotificationTest

### Community 782 - "OverduePlannedMovementsTest"
Cohesion: 0.20
Nodes (7): BankProfile, Boolean, ByteArray, File, JsonObject, List, S83BaselineMeasurementTest

### Community 783 - "FontRegistrationTests"
Cohesion: 0.17
Nodes (12): BalanceTrail, CGFloat, CGPoint, CGSize, Decimal, Int, TrailRisk, TrailLayout (+4 more)

### Community 784 - "BankInboxStore.kt"
Cohesion: 0.18
Nodes (7): AppOpenCalendarView, Calendar, Date, Int, LocalizedStringKey, Set, Void

### Community 785 - "AccountOrderingR14Test"
Cohesion: 0.07
Nodes (30): EntitlementStore, AccessState, FullAccessReason, MainActor, Never, PaywallContext, ServerGrantState, Task (+22 more)

### Community 787 - "movementOrderOnSameDay"
Cohesion: 0.25
Nodes (5): CategoryEditing, DeleteMessage, Boolean, Int, List

### Community 789 - "TrailView"
Cohesion: 0.50
Nodes (4): 30.1 Cosa è davvero disponibile (verificato il 2026-12-06), 30.2 Contratto, 30.3 Soglia di ingresso (gate) per costruirlo, 30. Livello B · Modello sul telefono (sperimentale, con soglia di ingresso)

### Community 790 - "PrefsState"
Cohesion: 0.40
Nodes (4): Commissione Suprema — redesign-sentiero — 2026-12-07 (notte), Correzioni, Primo giro, Secondo giro: 6×10/10

### Community 791 - ".optionalDateEqual"
Cohesion: 0.26
Nodes (4): MonkeyUITests, Rng, Int, UInt64

### Community 792 - ".world"
Cohesion: 0.24
Nodes (3): GuidePrefsStore, K, LoadedState

### Community 794 - "Type.kt"
Cohesion: 0.18
Nodes (11): 23.10 Casi limite del riesame, 23.1 Mandato e stato di partenza, 23.2 Divisione del lavoro, 23.3 Confini e condizioni di arresto, 23.4 Comandi di verifica e consegna alla prossima IA, 23.5 Stato implementato · identità, autorizzazioni e conferma ripetuta, 23.6 Stato implementato · valuta, strumento e dati da oscurare, 23.7 Prerequisito · giroconti manuali (+3 more)

### Community 795 - "IdTokenNonceValidator"
Cohesion: 0.28
Nodes (6): Plan, Self, Set, UserDefaults, UUID, SyncBaseline

### Community 796 - "AccountOrderConfig"
Cohesion: 0.39
Nodes (3): ImportColloadoRegressionTests, Calendar, Data

### Community 798 - "acquire"
Cohesion: 0.67
Nodes (3): acquire(), Window, Owners

### Community 801 - "FuturePlannedRulesTest"
Cohesion: 0.30
Nodes (5): BankInboxStressTest, BankInboxStore, File, Long, Unit

### Community 802 - ".plan"
Cohesion: 0.31
Nodes (4): GuideMapId, GuideMapDefinition, GuideHelpButton(), Modifier

### Community 803 - "KeychainStoreCache"
Cohesion: 0.27
Nodes (6): Gated, Haptics, Boolean, Context, HapticFeedback, HapticFeedbackType

### Community 804 - "E2EMigratorGenerationTests.swift"
Cohesion: 0.32
Nodes (4): Boolean, List, PasswordChangeFailure, PasswordPolicy

### Community 806 - ".tx"
Cohesion: 0.20
Nodes (9): 0. Lavoro del turno da chiudere, 1. Animazioni (stato alle 01:45), 2. Velocità e fluidità, 3. Stress test (skill stress-test) iOS e Android, 4. Checkpoint completo (skill checkpoint, Commissione Suprema) + cartellino con cosa provare, Aggiunta delle 01:1x — sito, Mandato di Matteo (parole sue), Notte 13→14 dicembre 2026 — animazioni, fluidità, stress test, checkpoint (+1 more)

### Community 807 - "SplitPersistenceTests"
Cohesion: 0.07
Nodes (25): Content, CountingMoney, EnvironmentValues, Filling, GrowsFromPlus, MoneyFrame, Motion, PopIn (+17 more)

### Community 810 - ".expectPaywall"
Cohesion: 0.50
Nodes (4): 2026-12-03 · Dialoghi guidati e saldo conti in Siri (S-83siri), 2026-12-04 16:50 · S-83 include la memoria di sistema, 2026-12-04 · Conferma esplicita dei giroconti bancari (S-83), 2026-12-04 · Giroconti come un solo movimento (S-83)

### Community 811 - "Fixture"
Cohesion: 0.08
Nodes (28): BankTransferDraft, BankAccountDirectory, BankDraftAccounts, Account, BankAccountAssociation, BankAccountEvidence, BankAccountLink, BankAssociationEdge (+20 more)

### Community 812 - "fromParticipants"
Cohesion: 0.38
Nodes (3): Bundle, Locale, TimeZone

### Community 813 - "Categories"
Cohesion: 0.36
Nodes (8): Account, find(), List, LocalDate, Move, Planned, Shortfall, TrailRisk

### Community 814 - "SplitFormUnitTests"
Cohesion: 0.37
Nodes (8): Fixture, SplitRowLookupParityTests, Account, Date, Decimal, Int, ModelContainer, Transaction

### Community 815 - ".loadFromUri"
Cohesion: 0.36
Nodes (5): Jdbc, Any, List, Map, Migration2To3Test

### Community 816 - "NewFlowsR15UITests"
Cohesion: 0.27
Nodes (9): GuideGettingStartedCard, StepRow, Style, homeCard, panel, settingsList, Binding, GuideGettingStartedProgress (+1 more)

### Community 817 - "CodingKeys"
Cohesion: 0.36
Nodes (5): Jdbc, Any, List, Map, MigrationStressTest

### Community 819 - ".monthlyStartContent"
Cohesion: 0.25
Nodes (4): Failed, ImportAccountMappingTarget, ImportMode, UUID

### Community 820 - "Phase"
Cohesion: 0.45
Nodes (4): MonthlyStartSingleReminderTests, Calendar, Date, Int

### Community 821 - ".isAppleOnly"
Cohesion: 0.38
Nodes (5): ProjectionMonthTests, Calendar, Date, Int, Transaction

### Community 823 - "SyncBaseline"
Cohesion: 0.23
Nodes (8): AuditClears, Fixture, ModelContainer, ModelContext, SyncService, UserDefaults, UUID, SyncServiceFlagOffTests

### Community 824 - "BankClassificationVectorsTests.swift"
Cohesion: 0.49
Nodes (3): BankInboxStressTests, BankInboxStore, Int64

### Community 825 - ".makeGate"
Cohesion: 0.38
Nodes (3): AccessState, StoreReadOnlyAndroidTest, FullAccessGate

### Community 826 - "MarkForReimbursementSheet"
Cohesion: 0.20
Nodes (6): AmountScramble, Int, Never, Task, Void, View

### Community 827 - "Categories"
Cohesion: 0.29
Nodes (7): 4. Modelli Dati, Account, Budget, Category, FormatterCache (performance), Goal (Obiettivo di risparmio), Transaction

### Community 830 - "Phase"
Cohesion: 0.13
Nodes (14): ASAuthorization, ASAuthorizationController, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, ASPresentationAnchor, AppleSignInCoordinator, AppleSignInResult, CheckedContinuation (+6 more)

### Community 831 - "FuturePlannedRulesTest"
Cohesion: 0.36
Nodes (3): E2EController, SyncService, ProtectedDevice

### Community 832 - "CodingKeys"
Cohesion: 0.18
Nodes (10): BankTransferPairReason, amountAndTime, approxWithFee, counterpartyIdentifier, institutionMatch, learnedPair, sameReference, selfCounterparty (+2 more)

### Community 833 - ".fallbackAccountName"
Cohesion: 0.25
Nodes (7): FilterChip, Style, advanced, primary, secondary, Void, ScrollViewProxy

### Community 835 - ".exchange"
Cohesion: 0.36
Nodes (4): Account, AccountType, UUID, WalletLinkedAccountsSheet

### Community 838 - "HapticStyle"
Cohesion: 0.36
Nodes (9): esc(), main(), parse_strings(), Converte i segnaposto iOS e fa l'escape per strings.xml. Ritorna (testo, ha_segn, slug(), specs(), to_android(), unescape() (+1 more)

### Community 841 - "SQLite3"
Cohesion: 0.25
Nodes (4): ImportAccountMappingTarget, ImportMode, Task, UUID

### Community 842 - ".confirmAllButton"
Cohesion: 0.31
Nodes (4): NumberFormatter, FormatterCache, DateFormatter, Locale

### Community 844 - ".matches"
Cohesion: 0.28
Nodes (4): IdTokenNonceValidator, Boolean, NonceFactory, NoncePair

### Community 845 - ".confirmAllButton"
Cohesion: 0.31
Nodes (3): AndroidClockProvider, Long, LiveAndroidClockProvider

### Community 846 - "SplitMix64"
Cohesion: 0.31
Nodes (5): customTitle(), Index, List, Map, TransferPresentation

### Community 847 - ".roundTrip"
Cohesion: 0.06
Nodes (36): BudgetEntity, CategoryEntity, fromParticipants(), GoalEntity, Boolean, Int, List, Long (+28 more)

### Community 848 - "StoreConfig"
Cohesion: 0.21
Nodes (5): body, T, PerformanceUITests, Int, XCUIApplication

### Community 849 - ".isEnabled"
Cohesion: 0.07
Nodes (21): App, AppShortcut, AppShortcutsProvider, FileProtectionType, QABulkSeeder, Int, ModelContext, MoneyTrackerShortcuts (+13 more)

### Community 850 - "SplitProgressBar"
Cohesion: 0.31
Nodes (5): CascadeIn, HomeCascadeState, Int, View, View

### Community 857 - ".loadActiveJournal"
Cohesion: 0.23
Nodes (11): Boolean, Instant, Int, List, Map, SplitIndex, UUID, ZoneId (+3 more)

### Community 858 - "S-91 · Inventario completo di ciò che l'app fa (per impostare il tour)"
Cohesion: 0.18
Nodes (10): 1. Il cuore: saldo e previsione, 2. Registrare, 3. Guardare e cercare, 4. Prevedere e tenere sotto controllo, 5. Conti, 6. Spese divise, 7. Dati e sicurezza, 8. Proposta di impostazione del tour (da confermare con le catture) (+2 more)

### Community 859 - "WalletOnlyModeAndMemoryTests"
Cohesion: 0.32
Nodes (4): BankInboxStore, Int64, MemoryService, WalletOnlyModeAndMemoryTests

### Community 860 - "Screen"
Cohesion: 0.25
Nodes (6): Sequence, Calendar, Date, Transaction, UUID, TransactionDisplayOrder

### Community 863 - ".tokens"
Cohesion: 0.36
Nodes (4): AppCacheCleaner, CacheSettingsSection, Int64, Void

### Community 866 - "WhatIfHypothesis"
Cohesion: 0.35
Nodes (5): Decimal, UUID, WhatIfBaseline, WhatIfHypothesis, WhatIfScenario

### Community 867 - "E2EProtectionRemovedUITests"
Cohesion: 0.23
Nodes (4): Combo, HeaderLayoutUITests, ScreenshotMatrixUITests, XCUIApplication

### Community 868 - "apple-jws.test.ts"
Cohesion: 0.24
Nodes (7): claims, dir, makePki(), optsFor(), ossl(), Pki, sha()

### Community 870 - ".tokens"
Cohesion: 0.18
Nodes (11): CodingKeys, kdf, kdfIterations, keyId, salt, state, updatedAt, userId (+3 more)

### Community 871 - "AppIntent"
Cohesion: 0.22
Nodes (9): CodingKeys, cases, keyHex, nonceHex, plaintext, rows, sealed, splitRows (+1 more)

### Community 873 - ".format"
Cohesion: 0.38
Nodes (3): RecurringRuleSyncTests, Date, ModelContainer

### Community 874 - "BudgetHeroFlipR11UITests"
Cohesion: 0.25
Nodes (3): UserDefaults, Bundle, CoreLocalizationAuditTests

### Community 875 - ".seed"
Cohesion: 0.28
Nodes (4): AddGoalView, GoalRow, Date, Goal

### Community 876 - "handler.ts"
Cohesion: 0.43
Nodes (5): constantTimeEqual(), GoogleVoidedSyncDeps, handleGoogleVoidedSync(), json(), VoidedPurchase

### Community 877 - ".loadActiveJournal"
Cohesion: 0.22
Nodes (4): Boolean, ImportTransactionSnapshot, transactionDigest(), TransactionRecord

### Community 880 - "DeferredAuthenticator"
Cohesion: 0.10
Nodes (9): AuditRestoreUITests, DeleteAlertsR09UITests, SplitCreditsR12UITests, SplitFilterPeopleUITests, Int, TimeInterval, XCUIElement, XCUIElementQuery (+1 more)

### Community 881 - ".measure"
Cohesion: 0.36
Nodes (7): Int, LocalizedStringKey, TabShortcut, Transaction, Void, TabShortcutList, TabShortcutPanel

### Community 882 - "Failure"
Cohesion: 0.03
Nodes (68): Error, NonceError, emptyInput, randomGenerationFailed, NonceFactory, NoncePair, Data, OSStatus (+60 more)

### Community 883 - "OverdueEndOfMonthTests"
Cohesion: 0.33
Nodes (6): 5. Design System (Theme.swift), App Icon (Assets.xcassets/AppIcon.appiconset), Componenti riutilizzabili, Modalità chiara e scura, Palette colori — «Sentiero», Spacing

### Community 884 - "StorePolicyTests"
Cohesion: 0.29
Nodes (3): StorePolicyTests, LocalTrialAnchor, TrialRemainingDisplay

### Community 885 - "Fixture"
Cohesion: 0.33
Nodes (5): MonthlyPlannedBalanceTests, Calendar, Date, Int, ModelContainer

### Community 886 - "QuietSync"
Cohesion: 0.22
Nodes (5): AuthField, LoginView, UIKeyboardType, SocialAuthErrorMapper, Bundle

### Community 888 - ".costs"
Cohesion: 0.38
Nodes (5): ScalingTimingTests, Account, Int, ModelContainer, ModelContext

### Community 889 - "Movement"
Cohesion: 0.38
Nodes (4): LastUsedCategory, Movement, Date, Set

### Community 891 - "QuietSync"
Cohesion: 0.29
Nodes (5): MemorySettingsUITests, StaticString, UInt, XCUIApplication, XCUIElement

### Community 892 - "ImportPlanner.kt"
Cohesion: 0.33
Nodes (6): ImportLimits, BigDecimal, Duration, Instant, Int, Set

### Community 894 - "S-91 · Tour e guida — SPECIFICA FINALE (approvata da Matteo il 2026-12-09)"
Cohesion: 0.40
Nodes (4): Modifica banca (decisione 2026-12-09): adattamenti al tour, Parti, Requisiti di qualità (NON negoziabili, parola di Matteo), S-91 · Tour e guida — SPECIFICA FINALE (approvata da Matteo il 2026-12-09)

### Community 895 - "Categories"
Cohesion: 0.33
Nodes (4): Categories, Default, List, Set

### Community 896 - ".tx"
Cohesion: 0.31
Nodes (4): Int, Long, ZoneId, TransactionDisplayOrderTest

### Community 897 - "open"
Cohesion: 0.47
Nodes (5): date(), Instant, Int, open(), Sim

### Community 898 - "QA / STATO — missione «app impeccabile» (iniziata 2026-12-10 22:12)"
Cohesion: 0.33
Nodes (5): Fase corrente (11/12 10:58: MISSIONE COMPLETATA — iPad 35/35, Fase 7 3/3, Release 0 warning, docs v3.50. Sotto la storia: 11/12 02:50: Fase 6 scimmia 3/3 verde, 1.250 azioni, 0 crash; intestazioni a testo gigante corrette e verdi; resta iPad 21/35, Fase 7, Release, doc, checkpoint), Fatto (con commit), Note operative, Prossimo passo, QA / STATO — missione «app impeccabile» (iniziata 2026-12-10 22:12)

### Community 899 - "MemoryStoreError"
Cohesion: 0.12
Nodes (9): MemoryBundleMarker, MemoryStoreError, busy, corrupt, readOnlyViolation, sensitiveDataRejected, sqliteError, unavailable (+1 more)

### Community 900 - "TrailRefresh"
Cohesion: 0.36
Nodes (6): CGFloat, View, Void, TrailRefresh, TrailRing, View

### Community 901 - ".seed"
Cohesion: 0.27
Nodes (8): BankConfirmationScope, defaultFile(), installLexicon(), BankProfile, Context, File, T, loadBundledProfiles()

### Community 902 - "CodingKeys"
Cohesion: 0.43
Nodes (6): Fixture, InMemoryRemote, ModelContainer, ModelContext, SyncService, UserDefaults

### Community 904 - "Plan"
Cohesion: 0.21
Nodes (7): CoreFoundation, Darwin, BankInboxStore, BankDraftItem, BankFormatCandidate, Int64, Set

### Community 905 - ".loadFromUri"
Cohesion: 0.40
Nodes (3): SupabaseServerTimeClient, TimeInterval, URLSession

### Community 906 - "STRESS TEST TOTALE 360° — 2026-12-10 (mandato di Matteo, lavoro autonomo)"
Cohesion: 0.40
Nodes (4): Come riprendere (se la sessione si interrompe), Fasi, Log, STRESS TEST TOTALE 360° — 2026-12-10 (mandato di Matteo, lavoro autonomo)

### Community 908 - "installa-coci-android.sh"
Cohesion: 0.50
Nodes (3): ANDROID_HOME, JAVA_HOME, installa-coci-android.sh script

### Community 909 - "FuturePlannedRulesTest"
Cohesion: 0.11
Nodes (8): LifecycleURLProtocol, URLRequest, OldClientURLProtocol, URLRequest, E2EObsoleteVaultFilterTests, ObsoleteVaultURLProtocol, URLRequest, URLProtocol

### Community 910 - ".plan"
Cohesion: 0.21
Nodes (5): Fixture, FakeServer, SplitSyncHttpTest, AutoCloseable, Process

### Community 911 - "StubSyncCoordinator"
Cohesion: 0.29
Nodes (3): QuietSync, Set, UUID

### Community 912 - "TransactionsAdvancedFilterSheet"
Cohesion: 0.19
Nodes (12): E2EUITestHarness, Fixture, interrupted, locked, off, offline, priorAttempt, removed (+4 more)

### Community 913 - "9. Setup e Installazione"
Cohesion: 0.29
Nodes (7): 9. Setup e Installazione, Build personale 2.0 COCI, Configurare il banner Shortcuts, Errori comuni, Installazione da sorgente su dispositivi di sviluppo, Note, Requisiti

### Community 915 - "QuietSync"
Cohesion: 0.33
Nodes (5): CacheInvalidationTests, Calendar, Date, Int, ModelContainer

### Community 920 - "OutsideTapUITests"
Cohesion: 0.10
Nodes (19): sha256Hex(), Array, SplitCreditExpenseInfo, SplitCreditList, SplitCreditSegment, archived, open, settled (+11 more)

### Community 921 - ".forceReset"
Cohesion: 0.33
Nodes (5): ProjectionAndOverdueCacheTests, Calendar, Date, Int, ModelContainer

### Community 922 - ".migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData"
Cohesion: 0.48
Nodes (6): ease(), font(), frame(), main(), Il sentiero: tratto pieno fino a oggi, poi punti., trail()

### Community 923 - "Failure"
Cohesion: 0.53
Nodes (3): DemoSeeder, Instant, ZoneId

### Community 925 - "CategoryFlowUITests"
Cohesion: 0.53
Nodes (3): ImportLocalization, Bundle, ImportOptions

### Community 926 - "BudgetHeroFlipR11UITests"
Cohesion: 0.39
Nodes (3): Character, RecoveryKeyInputFormatter, Int

### Community 928 - "UploadMode"
Cohesion: 0.29
Nodes (5): T, movementOrderOnSameDay(), List, ZoneId, sortedForDisplay()

### Community 930 - "AccountOrderConfig"
Cohesion: 0.33
Nodes (5): Instant, List, RecurrenceCalculator, Plan, RecurringMaterializer

### Community 932 - "toSnapshot"
Cohesion: 0.50
Nodes (3): BankFeatureFlags, Boolean, Set

### Community 934 - "StoreConfig"
Cohesion: 0.50
Nodes (3): Boolean, Long, StoreConfig

### Community 936 - ".fade"
Cohesion: 0.48
Nodes (4): List, ZoneId, RecurringSeries, RecurringSeriesDetector

### Community 943 - "OverduePlannedMovementsTests"
Cohesion: 0.38
Nodes (4): OverduePlannedMovementsTests, Calendar, Date, Int

### Community 946 - "MemoryEvidenceKind"
Cohesion: 0.33
Nodes (6): MemoryEvidenceKind, confirm, contradict, correct, legacy, revoke

### Community 948 - ".isAppleOnly"
Cohesion: 0.53
Nodes (3): main(), p_dir(), testi()

### Community 953 - "BankNotificationConnectionTests"
Cohesion: 0.83
Nodes (3): AccountOrderConfig, Date, UUID

## Knowledge Gaps
- **2483 isolated node(s):** `backup.sh script`, `guardia-impresa.sh script`, `esegui.sh script`, `CHROME_PATH`, `require` (+2478 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **275 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `String` connect `ImportSupport.kt` to `CategoryManagementView & AddTransactionView`, `Ricorrenze — motore backfill & Intents dirty-tracking`, `Schema Migration V1→V2 (Decimal precision)`, `Supabase DTOs (SBAccount/SBBudget/SBGoal/SBTransaction)`, `Community 5`, `AppIntents — Tocco posteriore/Siri (AddExpenseIntent)`, `Supabase CodingKeys (snake_case mapping)`, `Community 8`, `Community 9`, `Community 10`, `Community 11`, `DashboardView`, `SettingsView — biometria, export, GDPR`, `Community 27`, `Checkpoint settembre 2026 — Tocco posteriore, perdita dati, ricorrenze arretrate`, `Community 34`, `RecurrenceCalculator`, `RecurrenceOperationStatus`, `Community 44`, `Community 48`, `Community 49`, `PianificaView`, `Community 63`, `Community 67`, `Community 69`, `AccountType`, `Community 75`, `Community 77`, `AuditLogger`, `Community 100`, `Community 101`, `Community 102`, `Community 103`, `Community 104`, `Community 105`, `Community 106`, `Community 107`, `Community 108`, `Community 109`, `Community 111`, `TxFilter`, `Schema`, `Community 114`, `Community 115`, `Community 116`, `Community 117`, `Community 119`, `Community 121`, `Community 122`, `Community 123`, `Community 124`, `Community 125`, `Community 126`, `Community 128`, `Community 129`, `Community 130`, `Community 131`, `Community 132`, `Community 133`, `Community 134`, `Community 135`, `Community 136`, `StatisticsView.swift`, `MoneyTrackerApp.swift`, `Community 139`, `Community 140`, `Community 152`, `Community 154`, `Community 157`, `Community 159`, `Community 161`, `Community 164`, `Community 170`, `Community 172`, `Community 180`, `ModelConfiguration`, `FloatingTabBar`, `.init`, `Color`, `Schema`, `Action`, `FontRegistrationTests`, `ShareSheet`, `MaterializationError`, `HapticStyle`, `.invalidateAll`, `.capture`, `TransactionsAdvancedFilterSheet`, `DaysRemainingPluralTests.swift`, `MemorySyncState`, `.dao`, `ProgrammedRuleCard`, `FilterChip`, `AuditLogView`, `RecurringSeriesDetailView`, `FormatterCache`, `DaysRemainingPluralTests.swift`, `SupabaseConfig.swift`, `KeywordCategoryClassifier`, `Option`, `Decimal`, `README.md`, `7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)`, `FormatterCache`, `.resolve`, `ProgrammedRuleCard`, `build.gradle.kts`, `ModelConfiguration`, `.rule`, `AddAccountView`, `ShareSheet`, `AccountBalanceCache`, `SyncStatus`, `.centsSurviveSwiftDataAndDTOJSON`, `7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)`, `FormatterCache`, `HttpSupabaseApiTest`, `Row`, `FakeLocalStore`, `NotificationScheduler`, `AuthManager.kt`, `NotificationRules`, `QuickAdd.kt`, `Snapshot`, `categoryLabel`, `Content`, `Budgeting`, `QuickAddTest`, `.rule`, `SyncMapperTest`, `String`, `StatisticsScreen`, `AccountEditingTest`, `NotificationRulesTest`, `HttpHostileServerTest`, `TransactionData`, `AccountEditing`, `.build`, `9. Setup e Installazione`, `.ledger`, `ScriptedApi`, `HomeAccountOrder`, `SessionStore`, `StatisticsTest`, `Theme.kt`, `SfIcons`, `AmountsTest`, `SyncStatus`, `.suggest`, `e2e-vectors.py`, `.authenticate`, `.tx`, `TrailView`, `Calendario social Bucktrail · v2 (23/11/2026)`, `ClassifierProvider`, `Categories`, `DaysRemainingPluralTests.swift`, `Type.kt`, `RecurrenceCalculator`, `RecurringSeriesEditor`, `.rule`, `ExportsTest`, `SwipeRules`, `Sendable`, `CategoryEntity`, `Error`, `riassunto.mjs`, `Mode`, `AddGoalView`, `AuditLogger`, `TxFilter`, `Movement`, `RecoveryKey`, `ApiException`, `esporta.py`, `FilterChip`, `MovementRow`, `TransactionsSecondaryChips`, `ProgrammedRuleCard`, `RecurringSeriesDetailView`, `Date`, `.format`, `Fixture`, `Type.kt`, `.plan`, `AuditLogView`, `.tx`, `4. Modelli Dati`, `CodingKeys`, `.forceReset`, `.build`, `.loginAndBothPushAndPullUseOnlyOriginalPlainCalls`, `Selection`, `.dateFormatter`, `.dateFormatter`, `SyncEngine.kt`, `SupabaseConfig.swift`, `CodingKeys`, `categoryLabel`, `.plan`, `AdvancedFilterSheet`, `.movement`, `Failure`, `.saveTransaction`, `FilterChip`, `MovementRow`, `FormatterCache`, `TransactionsAdvancedFilterSheet`, `CodingKeys`, `Scope`, `ios-strings-to-android.py`, `ExportsTest`, `MoneyTrackerApp.swift`, `RecurringSeriesDetailView`, `RecoveryKeyCard`, `.bothClientsDecodeAllVaultRows`, `DaysRemainingPluralTests.swift`, `E2EMigratorGenerationTests.swift`, `.decode`, `OldClientURLProtocol`, `Date`, `ProgrammedRuleCard`, `RecurringSeriesDetailView`, `FilterChip`, `Fixture`, `applyFileProtection`, `.isEnabled`, `E2EOperation`, `DaysRemainingPluralTests.swift`, `Row`, `MoneyTrackerApp.swift`, `MoneyTrackerApp.swift`, `Failure`, `Scope`, `.sortedForDisplay`, `E2EKeyStoreInstrumentedTest`, `.exchange`, `.owns`, `SyncAccountLinkHttpTest`, `.nativeRows`, `ObsoleteVaultURLProtocol`, `.forceReset`, `e2e-vectors.py`, `AddTransactionView.swift`, `SchemaMigration.swift`, `Theme.kt`, `CodingKeys`, `AuditLogView`, `RecurrenceCancelAndHomeUITests`, `CacheInvalidationTests`, `ProjectionAndOverdueCacheTests`, `FuturePlannedRulesTest`, `.testShowcaseScreens`, `Phase`, `VaultRemote.swift`, `AddTransactionView.swift`, `E2EOperation`, `MovementRow`, `.testLiveSync`, `Fixture`, `UploadMode`, `.historyMovement`, `Type.kt`, `.isEnabled`, `.compute`, `RecurringSeriesDetailView`, `ExportsTest`, `start`, `ImportPlannerTests`, `.writeAutomaticBackup`, `ImportJournalCodec`, `ImportSyncCoordinating`, `ImportFlowModel`, `ImportReaderTests`, `SplitFilterPeopleUITests`, `SplitCreditSegment`, `.put`, `SplitCreditList.kt`, `.assertParity`, `LedgerFuzzTest`, `HomeOpenCreditsCard`, `.volumesAtRowLimitApplyReplaceUndoAndExpiredUndo`, `String`, `.plan`, `.post`, `.makeDataset`, `SplitCreditsFilterView`, `.planRounded`, `SplitExportTest`, `Call`, `ImportFlowUITests`, `.schemaStatements`, `.api`, `.plan`, `AuditLog`, `.evaluate`, `.provideGlance`, `FakeServer`, `ImportJournal`, `ImportApplyError`, `.planFromOpenCreditsMatchesFullScan`, `.demoBackupData`, `PausingRemote`, `AddTransactionForm.kt`, `SplitRowPresentation.kt`, `.buildV2`, `AddSplitPaymentSheet`, `SplitFormRegressionUITests`, `QuietSync`, `.loadActiveJournal`, `.message`, `WhatIfSheet`, `.rows`, `ImportDateFastPathS71s1bTests`, `SplitLocalizationTests`, `SplitProgressBar`, `.world`, `ProtectedDevice`, `RecurringMaterializer`, `.applySplitWrites`, `Phase`, `CodingKeys`, `ImportColloadoRegressionTests`, `SplitShareIntent`, `AddTransactionDoneToggleTests`, `.build`, `ImportLimits`, `.failedJournalWriteClearsPreviousJournalAndWarnsNoUndo`, `fromParticipants`, `.forceReset`, `9. Setup e Installazione`, `OverduePlannedUiTest`, `SplitShareTextAndPaymentLogicTest`, `.firstBy`, `SplitStore`, `ModelContext`, `AuditLogView`, `SplitFormUnitTests`, `BankNotificationModels.kt`, `RecurrenceException`, `RecurrenceCalculator`, `StorePaywallContent`, `StorePolicyTest`, `PlayBillingGateway`, `RelayHintStore`, `TrustedClockState`, `LoginMethod`, `SocialAuthAndroidTest`, `StoreErrorMessage`, `SettingsView`, `NotificationEnvelope`, `TransactionOps`, `ScriptedApi`, `BankNotificationEngineTests.swift`, `.capture`, `.init`, `RequiresFullAccessModifier`, `.parseDecimal`, `MonthlyPlannedBalanceTests`, `.matches`, `SplitMix64`, `Decimal`, `BankNotificationEngineTests.swift`, `AndroidClockProvider`, `RowInteropTest`, `CodingKeys`, `MonthlyStartNotificationTest`, `MovementSectionTest`, `BankNotificationEngineTests`, `BankInboxStoreAndroidTest`, `.plan`, `.makeGate`, `RegisterWalletTransactionIntent`, `CacheInvalidationTests`, `.parseJson`, `WhatIfSheet`, `OverduePlannedUiTest`, `.classify`, `21. S-83n · Memoria esercenti (nome personalizzato + categoria)`, `Type.kt`, `FilterChip`, `AccountBalanceCache`, `SignUpView`, `.migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData`, `.cleanupLegacyMonthlyReportIfNeeded`, `MarkForReimbursementSheet`, `SchemaMigration.swift`, `SignUpView`, `.checkFixedExpenseSwipe`, `OverduePlannedMovementsTest`, `BankInboxStore.kt`, `AccountOrderingR14Test`, `SocialLogin`, `movementOrderOnSameDay`, `.migrate3To4KeepsExistingDataAndSupportsSplitsAndClearLocalData`, `.optionalDateEqual`, `IdTokenNonceValidator`, `AccountOrderConfig`, `LoginView`, `FuturePlannedRulesTest`, `.plan`, `E2EMigratorGenerationTests.swift`, `SplitPersistenceTests`, `Fixture`, `fromParticipants`, `SplitFormUnitTests`, `.loadFromUri`, `NewFlowsR15UITests`, `CodingKeys`, `HomeHeroFooterStateTest`, `Phase`, `SyncBaseline`, `BankClassificationVectorsTests.swift`, `MarkForReimbursementSheet`, `Phase`, `CodingKeys`, `.exchange`, `SupabaseServerTimeClient`, `E2EProtectionRemovedUiTest`, `.confirmAllButton`, `.isAppleOnly`, `.matches`, `.confirmAllButton`, `SplitMix64`, `.roundTrip`, `StoreConfig`, `.isEnabled`, `.bankDraftsBlockSave`, `.loadActiveJournal`, `WalletOnlyModeAndMemoryTests`, `.tokens`, `OverdueEndOfMonthUiTest`, `ShortcutSetupUiTest`, `WhatIfHypothesis`, `E2EProtectionRemovedUITests`, `from`, `.tokens`, `AppIntent`, `HomeHeroFooterStateTest`, `BudgetHeroFlipR11UITests`, `.seed`, `.loadActiveJournal`, `WalletAssociationsUITests`, `DeferredAuthenticator`, `Failure`, `StorePolicyTests`, `QuietSync`, `ImportEncodingTests`, `Movement`, `QuietSync`, `ImportPlanner.kt`, `Categories`, `CodingKeys`, `Plan`, `.loadFromUri`, `.plan`, `TransactionsAdvancedFilterSheet`, `ExportsTest`, `OutsideTapUITests`, `CategoryFlowUITests`, `BudgetHeroFlipR11UITests`, `GuidePrimiPassiPanel`, `MoneyRoundingTests`, `toSnapshot`, `.evaluate`, `StoreConfig`, `BankNotificationConnectionTests`, `.fade`, `FabMenuState.swift`, `README.md`, `Decimal`, `BudgetHeroFlipR11UITests`, `OutsideTapUITests`, `MemoryEvidenceKind`, `.confirmAllButton`, `AddBudgetView`, `MemoryHistoryReader`, `.isEnabled`, `BankNotificationConnectionTests`?**
  _High betweenness centrality (0.696) - this node is a cross-community bridge._
- **Why does `Bool` connect `Ricorrenze — motore backfill & Intents dirty-tracking` to `Scope`, `CategoryManagementView & AddTransactionView`, `.sortedForDisplay`, `Schema Migration V1→V2 (Decimal precision)`, `E2EKeyStoreInstrumentedTest`, `.owns`, `.exchange`, `Community 5`, `Community 8`, `ObsoleteVaultURLProtocol`, `Community 10`, `Community 9`, `e2e-vectors.py`, `AddTransactionView.swift`, `MonthlyPlannedBalanceTests`, `RecurrenceCancelAndHomeUITests`, `Community 27`, `.testShowcaseScreens`, `Phase`, `Community 34`, `RecurrenceCalculator`, `MovementRow`, `RecurrenceOperationStatus`, `.historyMovement`, `.isEnabled`, `CategoryFlowUITests`, `Community 49`, `ImportJournalCodec`, `SplitReminderScheduler`, `ImportSyncCoordinating`, `SplitCreditSegment`, `.assertParity`, `ImportSupport.kt`, `Community 69`, `AccountType`, `.plan`, `.post`, `SplitReminderScheduler`, `AuditLogger`, `.schemaStatements`, `.api`, `FakeServer`, `ImportJournal`, `Community 100`, `Community 102`, `Community 103`, `AddSplitPaymentSheet`, `QuietSync`, `Community 106`, `Community 108`, `Community 109`, `SpyLiveSyncCoordinator`, `.isDuplicate`, `Community 111`, `Schema`, `Community 114`, `Community 115`, `Community 116`, `Community 117`, `.diff`, `Community 119`, `RecurringMaterializer`, `.applySplitWrites`, `Community 123`, `CodingKeys`, `Community 125`, `.testGermanAXXLVerificationScreens`, `Community 126`, `Community 128`, `ImportLimits`, `Community 132`, `Community 133`, `Community 131`, `Community 134`, `Community 135`, `StatisticsView.swift`, `QuietSync`, `Community 140`, `OverduePlannedUiTest`, `SplitStore`, `Community 154`, `Community 159`, `AuditLogView`, `Community 170`, `BankNotificationModels.kt`, `StorePolicyTest`, `FontRegistrationTests`, `TrustedClockState`, `.capture`, `TransactionsAdvancedFilterSheet`, `DaysRemainingPluralTests.swift`, `.dao`, `StubEntitlementsTransport`, `.capture`, `.init`, `RequiresFullAccessModifier`, `RecurringSeriesDetailView`, `MonthlyPlannedBalanceTests`, `Decimal`, `BankNotificationEngineTests.swift`, `RowInteropTest`, `MovementSectionTest`, `BankNotificationEngineTests`, `RegisterWalletTransactionIntent`, `OverduePlannedUiTest`, `TrailView`, `21. S-83n · Memoria esercenti (nome personalizzato + categoria)`, `SignUpView`, `MarkForReimbursementSheet`, `SchemaMigration.swift`, `SignUpView`, `FontRegistrationTests`, `BankInboxStore.kt`, `AccountOrderingR14Test`, `IdTokenNonceValidator`, `SplitPersistenceTests`, `Fixture`, `SplitFormUnitTests`, `NewFlowsR15UITests`, `Decimal`, `Phase`, `.isAppleOnly`, `SyncBaseline`, `7. Audit Qualità (Score: 7.2 / 10 — audit di giugno–luglio 2026, non rieseguito dopo il redesign «Sentiero»)`, `.resolve`, `Phase`, `build.gradle.kts`, `ModelConfiguration`, `E2EProtectionRemovedUiTest`, `SQLite3`, `AccountBalanceCache`, `ShareSheet`, `HttpSupabaseApiTest`, `.isEnabled`, `RecurrenceEditorSheet`, `RecurringRuleEntity`, `Snapshot`, `Content`, `Screen`, `RecurringMaterializerTests`, `.tokens`, `.rule`, `WhatIfHypothesis`, `from`, `BudgetHeroFlipR11UITests`, `WalletAssociationsUITests`, `9. Setup e Installazione`, `DeferredAuthenticator`, `.ledger`, `Failure`, `QuietSync`, `Movement`, `SessionStore`, `Plan`, `SyncStatus`, `.authenticate`, `FuturePlannedRulesTest`, `.tx`, `StubSyncCoordinator`, `TransactionsAdvancedFilterSheet`, `Categories`, `OutsideTapUITests`, `DaysRemainingPluralTests.swift`, `Type.kt`, `SplitReminderPlannerTest`, `RecurringSeriesEditor`, `.rule`, `.evaluate`, `SwipeRules`, `Sendable`, `FabMenuState.swift`, `BankFeatureFlags.swift`, `BlockReason`, `riassunto.mjs`, `BudgetHeroFlipR11UITests`, `.confirmAllButton`, `Movement`, `ApiException`, `esporta.py`, `.isEnabled`, `MovementRow`, `GoalRecord`, `FilterChip`, `RecoveryKey`, `.plan`, `.tx`, `4. Modelli Dati`, `.loginAndBothPushAndPullUseOnlyOriginalPlainCalls`, `Selection`, `.dateFormatter`, `SyncEngine.kt`, `SupabaseConfig.swift`, `categoryLabel`, `.movement`, `FilterChip`, `CodingKeys`, `Scope`, `ios-strings-to-android.py`, `RecurringSeriesDetailView`, `RecoveryKeyCard`, `.bothClientsDecodeAllVaultRows`, `Date`, `Fixture`, `DaysRemainingPluralTests.swift`, `Row`, `MoneyTrackerApp.swift`, `MoneyTrackerApp.swift`, `Failure`?**
  _High betweenness centrality (0.082) - this node is a cross-community bridge._
- **Why does `Foundation` connect `Community 99` to `Scope`, `CategoryManagementView & AddTransactionView`, `Ricorrenze — motore backfill & Intents dirty-tracking`, `Schema Migration V1→V2 (Decimal precision)`, `.sortedForDisplay`, `E2EKeyStoreInstrumentedTest`, `ObsoleteVaultURLProtocol`, `Community 27`, `RecurrenceOperationStatus`, `.isEnabled`, `start`, `ImportJournalCodec`, `.put`, `.assertParity`, `ImportSupport.kt`, `Scenario`, `.post`, `.planRounded`, `AuditLogger`, `.provideGlance`, `ImportJournal`, `.demoBackupData`, `Community 100`, `Community 102`, `Community 109`, `Schema`, `Community 114`, `Community 115`, `Community 117`, `Community 125`, `Community 131`, `Community 132`, `Community 133`, `Community 140`, `StorePolicyTest`, `TrustedClockState`, `.capture`, `TransactionsAdvancedFilterSheet`, `DaysRemainingPluralTests.swift`, `StubEntitlementsTransport`, `RecurringSeriesDetailView`, `SupabaseConfig.swift`, `RowInteropTest`, `MonthlyStartNotificationTest`, `MovementSectionTest`, `.plan`, `.makeGate`, `RegisterWalletTransactionIntent`, `OverduePlannedUiTest`, `ProjectionAndOverdueCacheTests`, `.classify`, `21. S-83n · Memoria esercenti (nome personalizzato + categoria)`, `BankNotifLocalizationTests.swift`, `StoreLocalizationTests.swift`, `FilterChip`, `SchemaMigration.swift`, `AccountOrderingR14Test`, `IdTokenNonceValidator`, `Fixture`, `ShareSheet`, `.confirmAllButton`, `Content`, `Screen`, `WhatIfHypothesis`, `9. Setup e Installazione`, `Movement`, `SessionStore`, `MemoryStoreError`, `Plan`, `.loadFromUri`, `Categories`, `OutsideTapUITests`, `DaysRemainingPluralTests.swift`, `Type.kt`, `BudgetHeroFlipR11UITests`, `RecurringSeriesEditor`, `MoneyRoundingTests`, `FabMenuState.swift`, `CategoryEntity`, `BankFeatureFlags.swift`, `TxFilter`, `Movement`, `.isEnabled`, `MovementRow`, `Date`, `.dateFormatter`, `SyncEngine.kt`, `categoryLabel`, `.plan`, `FilterChip`, `Scope`, `RecoveryKeyCard`, `DaysRemainingPluralTests.swift`, `Row`, `Failure`?**
  _High betweenness centrality (0.017) - this node is a cross-community bridge._
- **Are the 33 inferred relationships involving `String` (e.g. with `.walletConfig()` and `.perform()`) actually correct?**
  _`String` has 33 INFERRED edges - model-reasoned connections that need verification._
- **Are the 3 inferred relationships involving `Bool` (e.g. with `.legendCard()` and `.select()`) actually correct?**
  _`Bool` has 3 INFERRED edges - model-reasoned connections that need verification._
- **What connects `backup.sh script`, `Cartella servita come "/" del sito: quella con index.html più vicina alla radice`, `(lingua dalla cartella, percorso senza cartella della lingua).` to the rest of the system?**
  _2552 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `CategoryManagementView & AddTransactionView` be split into smaller, more focused modules?**
  _Cohesion score 0.09948979591836735 - nodes in this community are weakly interconnected._