import AppIntents
import SwiftData
import Foundation
import SwiftUI

// MARK: - Shared ModelContainer helper
//
// Singleton: AppIntents run in a separate process; creating a new ModelContainer
// per intent call is wasteful and risks write conflicts. This static container is
// created once for the lifetime of the extension process.
// SEC-01: replaced try! with try? so a corrupted/migrating store surfaces as a
// user-visible error dialog instead of a hard crash in the Shortcuts extension.

/// Shared amount rule of the quick-add intents: a value that rounds to 0,00 is not a movement (S-86).
enum IntentAmount {
    static func isValid(_ amount: Double) -> Bool {
        amount.isFinite && amount <= 1_000_000_000 && Decimal(roundedFromDouble: amount) > 0
    }

    /// Siri confirmation with the user's decimal separator and a localized account suffix (S-86).
    static func savedMessage(_ formatKey: String, amount: Double, name: String, accountName: String?,
                             locale: Locale = .current, bundle: Bundle = .main) -> String {
        let account = accountName.map {
            String(format: bundle.localizedString(forKey: " su %@", value: nil, table: nil), locale: locale, $0)
        } ?? ""
        return String(format: bundle.localizedString(forKey: formatKey, value: nil, table: nil),
                      locale: locale, amount, name + account)
    }
}

enum IntentContainer {
    static let shared: ModelContainer? = {
        // Stesso schema versionato dell'app principale (Persistence/SchemaMigration.swift):
        // l'extension Shortcuts apre lo stesso store e deve poter applicare la stessa
        // migrazione V1→V2→V3→V4 se non è già stata eseguita dall'app host.
        let schema = Schema(versionedSchema: SchemaV5.self)
        // URL esplicito nel container App Group condiviso (Persistence/SharedStore.swift)
        // — questo intent gira in un processo separato dall'app (openAppWhenRun = false):
        // senza puntare esplicitamente allo stesso file dell'app host, scriverebbe in un
        // container isolato e la transazione, pur salvata con successo, non comparirebbe
        // mai nell'app. Se la capability App Groups non è ancora attiva in Xcode,
        // `mainStoreURL` è nil e l'intent fallisce con un errore visibile all'utente
        // invece di salvare silenziosamente in un posto che l'app non legge.
        guard let url = SharedStore.mainStoreURL else { return nil }
        let config = ModelConfiguration(schema: schema, url: url)
        return try? ModelContainer(for: schema, migrationPlan: MoneyTrackerMigrationPlan.self, configurations: config)
    }()
}

// MARK: - Quick Add Expense Intent

struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi spesa"
    static let description = IntentDescription("Aggiunge rapidamente una spesa al Money Tracker")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Nome", description: "Cosa hai comprato?")
    var name: String

    @Parameter(title: "Importo", description: "Quanto hai speso?")
    var amount: Double

    @Parameter(title: "Conto", description: "Quale conto hai usato?", optionsProvider: AccountOptionsProvider())
    var accountName: String?

    // categoryName: optional, shown in parameterSummary so the user can pre-set it
    // in the Shortcuts editor. In perform(), explicit user choice always wins;
    // otherwise history/classifier suggestion applies, falling back to "Altro".
    @Parameter(title: "Categoria", description: "Lascia vuoto per auto-detect", optionsProvider: CategoryOptionsProvider())
    var categoryName: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Aggiungi \(\.$amount) per \(\.$name) su \(\.$accountName) — \(\.$categoryName)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SharedWriteAccessFlag.canWrite() else {
            return .result(dialog: IntentDialog(stringLiteral: FullAccessGate.intentBlockedMessage))
        }
        guard IntentAmount.isValid(amount) else {
            throw $amount.needsValueError(IntentDialog(stringLiteral:
                String(localized: "L'importo deve essere un numero positivo (max 1 miliardo)")))
        }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw $name.needsValueError(IntentDialog(stringLiteral:
                String(localized: "Inserisci una descrizione per la spesa")))
        }
        // SEC-01: guard against store initialisation failure
        guard let container = IntentContainer.shared else {
            throw NSError(domain: "MoneyTracker", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: NSLocalizedString(
                              "Il database non è disponibile. Apri l'app per risolvere il problema.", comment: "")])
        }
        let ctx = container.mainContext

        let accounts = try ctx.fetch(FetchDescriptor<Account>())
        let account  = accounts.first { $0.name == accountName } ?? accounts.first

        let dbCats = try ctx.fetch(FetchDescriptor<Category>())
        let available = Set(IntentCategoryMenu.allCategories(custom: dbCats.map(\.name)))
        // ── Smart category logic ──
        // 1. Explicit user-provided category always wins
        // 2. Otherwise suggest from history (same-name last used) or classifier
        // 3. Fall back to "Altro" — never block with a throw
        let suggested = IntentCategoryMenu.suggested(for: name, context: ctx, available: available)
        let catName = IntentCategoryMenu.resolve(chosen: categoryName, suggested: suggested, fallback: "Altro")
        let dialog = try Self.saveExpense(name: name, amount: amount, account: account,
                                          categoryName: catName, categories: dbCats, in: ctx)
        return .result(dialog: dialog)
    }

    @MainActor
    static func saveExpense(
        name: String, amount: Double, account: Account?, categoryName: String,
        categories: [Category], in ctx: ModelContext
    ) throws -> IntentDialog {
        let catIcon = categories.first { $0.name == categoryName }?.icon
                   ?? DS.categoryIcon(for: categoryName)

        let tx = Transaction(
            name:         name,
            amount:       Decimal(roundedFromDouble: amount),
            type:         .uscita,
            category:     categoryName,
            categoryIcon: catIcon,
            date:         Date(),
            isDone:       true,
            notes:        "",
            account:      account
        )
        ctx.insert(tx)
        try ctx.save()
        AccountBalanceCache.shared.invalidateAll()   // PERF-04: fuori dal choke point di safeSave(), va invalidata a mano
        // Girando in un processo separato, questo save() non genera la notifica
        // osservata da recordChanges() nel processo principale — va marcata a mano,
        // altrimenti il prossimo pull la considera orfana e la cancella (vedi SyncService).
        SyncService.shared.markTransactionDirty(tx.id)

        let msgBody = IntentAmount.savedMessage("%.2f per %@ — salvato!", amount: amount, name: name,
                                                accountName: account?.name)
        return "💸 \(msgBody)"
    }
}

// MARK: - Quick Add Income Intent

struct AddIncomeIntent: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi entrata"
    static let description = IntentDescription("Aggiunge rapidamente un'entrata al Money Tracker")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Nome", description: "Descrizione entrata")
    var name: String

    @Parameter(title: "Importo", description: "Quanto hai ricevuto?")
    var amount: Double

    @Parameter(title: "Conto", description: "Su quale conto?", optionsProvider: AccountOptionsProvider())
    var accountName: String?

    @Parameter(title: "Categoria", description: "Lascia vuoto per la scelta automatica", optionsProvider: IncomeCategoryOptionsProvider())
    var categoryName: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Aggiungi entrata di \(\.$amount): \(\.$name) — \(\.$categoryName)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SharedWriteAccessFlag.canWrite() else {
            return .result(dialog: IntentDialog(stringLiteral: FullAccessGate.intentBlockedMessage))
        }
        guard IntentAmount.isValid(amount) else {
            throw $amount.needsValueError(IntentDialog(stringLiteral:
                String(localized: "L'importo deve essere un numero positivo (max 1 miliardo)")))
        }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw $name.needsValueError(IntentDialog(stringLiteral:
                String(localized: "Inserisci una descrizione per l'entrata")))
        }
        guard let container = IntentContainer.shared else {
            throw NSError(domain: "MoneyTracker", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: NSLocalizedString(
                              "Il database non è disponibile. Apri l'app per risolvere il problema.", comment: "")])
        }
        let ctx = container.mainContext

        let accounts = try ctx.fetch(FetchDescriptor<Account>())
        let account  = accounts.first { $0.name == accountName } ?? accounts.first

        let categories = (try? ctx.fetch(FetchDescriptor<Category>())) ?? []
        let available = Set(IntentCategoryMenu.allCategories(custom: categories.map(\.name)))
        let suggestedName = IntentCategoryMenu.suggested(for: name, context: ctx, available: available)
        let fallback = IntentCategoryMenu.incomeFallback(categories: categories.map(\.name))
        let incCatName = IntentCategoryMenu.resolve(chosen: categoryName, suggested: suggestedName, fallback: fallback)
        let dialog = try Self.saveIncome(name: name, amount: amount, account: account,
                                         categoryName: incCatName, categories: categories, in: ctx)
        return .result(dialog: dialog)
    }

    @MainActor
    static func saveIncome(
        name: String, amount: Double, account: Account?, categoryName: String,
        categories: [Category], in ctx: ModelContext
    ) throws -> IntentDialog {
        let incCatIcon = categories.first { $0.name == categoryName }?.icon
                      ?? DS.categoryIcon(for: categoryName)
        let tx = Transaction(
            name:         name,
            amount:       Decimal(roundedFromDouble: amount),
            type:         .entrata,
            category:     categoryName,
            categoryIcon: incCatIcon,
            date:         Date(),
            isDone:       true,
            notes:        "",
            account:      account
        )
        ctx.insert(tx)
        try ctx.save()
        AccountBalanceCache.shared.invalidateAll()   // PERF-04: fuori dal choke point di safeSave(), va invalidata a mano
        // Vedi commento in AddExpenseIntent: senza questa marcatura esplicita, il
        // prossimo pull tratterebbe questa transazione come cancellata altrove.
        SyncService.shared.markTransactionDirty(tx.id)

        let incBody = IntentAmount.savedMessage("+%.2f %@ — salvato!", amount: amount, name: name,
                                                accountName: account?.name)
        return "💰 \(incBody)"
    }
}

// MARK: - Balance Check Intent

struct CheckBalanceIntent: AppIntent {
    static let title: LocalizedStringResource = "Controlla saldo"
    static let description = IntentDescription("Mostra il saldo attuale di tutti i conti")
    static let openAppWhenRun: Bool = false
    // SEC-04: IntentAuthenticationPolicy.requiresLocalAuthentication rimosso in iOS 26 SDK.
    // Protezione biometrica da re-implementare quando l'API stabile sarà documentata.

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        guard let container = IntentContainer.shared else {
            throw NSError(domain: "MoneyTracker", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: NSLocalizedString(
                              "Il database non è disponibile. Apri l'app per risolvere il problema.", comment: "")])
        }
        let text = try Self.balanceReport(in: container.mainContext)
        return .result(
            dialog: IntentDialog(full: "\(text)", supporting: ""),
            view: BalanceReportSnippet(report: text)
        )
    }

    @MainActor
    static func balanceReport(in context: ModelContext) throws -> String {
        let accounts = try context.fetch(
            FetchDescriptor<Account>(predicate: #Predicate { !$0.isArchived })
        )
        guard !accounts.isEmpty else {
            return String(localized: "Nessun conto trovato. Apri l'app per aggiungerne uno.")
        }

        let balances = accounts.map { (name: $0.name, amount: $0.currentBalance) }
        let sorted = balances.sorted {
            if $0.amount != $1.amount { return $0.amount > $1.amount }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        let heading = String(localized: "Ecco il saldo dei tuoi conti:")
        let rows = sorted.map { "• \($0.name): \($0.amount.currencyFormatted)" }
        return ([heading] + rows).joined(separator: "\n")
    }
}

private struct BalanceReportSnippet: View {
    let report: String

    var body: some View {
        let lines = report.components(separatedBy: "\n")
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            ForEach(lines.indices, id: \.self) { index in
                Text(verbatim: lines[index])
                    .font(index == 0 ? .headline : .body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.m)
    }
}

// MARK: - Account Options Provider

struct AccountOptionsProvider: DynamicOptionsProvider {
    func results() async throws -> [String] {
        guard let container = IntentContainer.shared else { return [] }
        let ctx = container.mainContext
        let accounts = try ctx.fetch(
            FetchDescriptor<Account>(predicate: #Predicate { !$0.isArchived })
        )
        return accounts.map { $0.name }
    }
}

// MARK: - Category Options Provider

struct CategoryOptionsProvider: DynamicOptionsProvider {
    @IntentParameterDependency<AddExpenseIntent>(\.$name) var intent

    func results() async throws -> IntentItemCollection<String> {
        let typed = intent?.name ?? ""
        let context = IntentContainer.shared?.mainContext
        let proposal = await IntentCategoryMenu.remembered(for: typed, type: .uscita, context: context)
        return IntentCategoryMenu.collection(
            name: typed,
            type: TransactionType.uscita.rawValue,
            context: context,
            memoryCategory: proposal
        )
    }
}

struct IncomeCategoryOptionsProvider: DynamicOptionsProvider {
    @IntentParameterDependency<AddIncomeIntent>(\.$name) var intent

    func results() async throws -> IntentItemCollection<String> {
        let typed = intent?.name ?? ""
        let context = IntentContainer.shared?.mainContext
        let proposal = await IntentCategoryMenu.remembered(for: typed, type: .entrata, context: context)
        return IntentCategoryMenu.collection(
            name: typed,
            type: TransactionType.entrata.rawValue,
            context: context,
            memoryCategory: proposal
        )
    }
}

// MARK: - App Shortcuts

struct MoneyTrackerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddMovementIntent(),
            phrases: [
                "Aggiungi movimento su \(.applicationName)",
                "Nuovo movimento \(.applicationName)",
                "Registra movimento su \(.applicationName)"
            ],
            shortTitle: "Aggiungi movimento",
            systemImageName: "arrow.up.arrow.down.circle.fill"
        )
        AppShortcut(
            intent: AddSpokenExpenseIntent(),
            phrases: [
                "Aggiungi spesa su \(.applicationName)",
                "Nuova spesa \(.applicationName)",
                "Ho speso con \(.applicationName)"
            ],
            shortTitle: "Aggiungi spesa",
            systemImageName: "minus.circle.fill"
        )
        AppShortcut(
            intent: AddSpokenIncomeIntent(),
            phrases: [
                "Aggiungi entrata su \(.applicationName)",
                "Ho ricevuto soldi con \(.applicationName)"
            ],
            shortTitle: "Aggiungi entrata",
            systemImageName: "plus.circle.fill"
        )
        AppShortcut(
            intent: CheckBalanceIntent(),
            phrases: [
                "Mostra il riepilogo conti di \(.applicationName)"
            ],
            shortTitle: "Saldo conti",
            systemImageName: "creditcard.fill"
        )
    }
}
