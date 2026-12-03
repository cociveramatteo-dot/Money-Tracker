import Foundation
import SwiftData
import Testing
@testable import MoneyTracker

@MainActor
@Suite("Account Ordering & Schema V4→V5 Migration (R-14)", .serialized)
struct AccountOrderingR14Tests {
    @Test("Migrazione SwiftData V4→V5 su store popolato preserva dati, separa Risparmi/Investimenti e normalizza legacy")
    func migratesPopulatedV4StoreToV5() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("r14-mig-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("store.sqlite")

        let checkingId: UUID
        let savingsId: UUID
        let investId: UUID
        let legacyId: UUID
        let txId: UUID

        // 1) Popola uno store V4 su disco
        do {
            let v4Schema = Schema(versionedSchema: SchemaV4.self)
            let v4Container = try ModelContainer(
                for: v4Schema,
                configurations: ModelConfiguration(schema: v4Schema, url: url)
            )
            let ctx = v4Container.mainContext

            let checking = Account(name: "Conto Principale", type: .conto, initialBalance: Decimal(string: "1500.25")!)
            let savings = Account(name: "Conto Deposito", type: .risparmio, initialBalance: Decimal(string: "4000.00")!)
            let invest = Account(name: "ETF Globale", type: .investimento, initialBalance: Decimal(string: "8200.50")!)
            let legacy = Account(name: "Fondo Legacy", type: .risparmio, initialBalance: Decimal(string: "950.00")!)
            legacy.type = "Risparmio e investimenti" // simula valore unificato legacy

            let tx = Transaction(name: "Spesa V4", amount: Decimal(string: "42.10")!, type: .uscita, date: Date(), isDone: true, account: checking)
            let budget = Budget(category: "Cibo", monthlyLimit: 300, month: 12, year: 2026)
            let goal = Goal(name: "Casa", targetAmount: 20000, currentAmount: 5000)

            [checking, savings, invest, legacy].forEach { ctx.insert($0) }
            ctx.insert(tx)
            ctx.insert(budget)
            ctx.insert(goal)
            try ctx.save()

            checkingId = checking.id
            savingsId = savings.id
            investId = invest.id
            legacyId = legacy.id
            txId = tx.id
        }

        // 2) Riapri lo stesso store con SchemaV5 + MoneyTrackerMigrationPlan
        do {
            let v5Schema = Schema(versionedSchema: SchemaV5.self)
            let v5Container = try ModelContainer(
                for: v5Schema,
                migrationPlan: MoneyTrackerMigrationPlan.self,
                configurations: ModelConfiguration(schema: v5Schema, url: url)
            )
            defer { _ = v5Container }
            let ctx = v5Container.mainContext
            MoneyTrackerMigrationPlan.normalizeLegacyAccountTypes(in: ctx)

            let accounts = try ctx.fetch(FetchDescriptor<Account>())
            #expect(accounts.count == 4)

            let checking = try #require(accounts.first { $0.id == checkingId })
            let savings = try #require(accounts.first { $0.id == savingsId })
            let invest = try #require(accounts.first { $0.id == investId })
            let legacy = try #require(accounts.first { $0.id == legacyId })

            #expect(checking.initialBalance == Decimal(string: "1500.25")!)
            #expect(savings.accountType == .risparmio)
            #expect(AccountCategoryGroup.group(for: savings.accountType) == .savings)
            #expect(invest.accountType == .investimento)
            #expect(AccountCategoryGroup.group(for: invest.accountType) == .investments)
            // Legacy normalizzato prudentemente a Risparmio senza perdere saldo
            #expect(legacy.type == AccountType.risparmio.rawValue)
            #expect(legacy.initialBalance == Decimal(string: "950.00")!)

            let txs = try ctx.fetch(FetchDescriptor<Transaction>())
            #expect(txs.count == 1)
            #expect(txs.first?.id == txId)
            #expect(txs.first?.amount == Decimal(string: "42.10")!)
            #expect(try ctx.fetchCount(FetchDescriptor<Budget>()) == 1)
            #expect(try ctx.fetchCount(FetchDescriptor<Goal>()) == 1)

            // Nuova tabella SchemaV5 AccountOrderConfig scrivibile e leggibile
            var state = AccountsTabOrderState()
            state.categoryOrder = [.investments, .savings, .liquidity]
            AccountsTabOrderState.persist(state, in: ctx)
            let savedConfigs = try ctx.fetch(FetchDescriptor<AccountOrderConfig>())
            #expect(savedConfigs.count == 1)
            let decoded = AccountsTabOrderState.decode(from: savedConfigs[0].payloadJson)
            #expect(decoded.normalizedCategoryOrder == [.investments, .savings, .liquidity])
        }
    }

    @Test("Le preferenze precedenti conservano la direzione dell’ordinamento in Home")
    func homeSortKeepsLegacyDirections() {
        #expect(HomeAccountSortMode.from(raw: "custom") == .custom)
        #expect(HomeAccountSortMode.from(raw: "balance_desc") == .balanceDesc)
        #expect(HomeAccountSortMode.from(raw: "balance_asc") == .balanceAsc)
        #expect(HomeAccountSortMode.from(raw: "name_asc") == .nameAsc)
        #expect(HomeAccountSortMode.from(raw: "name_desc") == .nameDesc)
        #expect(HomeAccountSortMode.from(raw: "unknown") == .custom)
    }

    @Test("Separazione Risparmi/Investimenti, ordine categorie, vincolo dentro categoria, flat e Home")
    func orderingRulesAndCategoryContainment() {
        struct MockAcc {
            let id: String
            let name: String
            let type: AccountType
            let balance: Decimal
            let excluded: Bool
        }
        let a1 = MockAcc(id: "1", name: "Conto B", type: .conto, balance: 500, excluded: false)
        let a2 = MockAcc(id: "2", name: "Carta A", type: .carta, balance: 1200, excluded: true)
        let a3 = MockAcc(id: "3", name: "Deposito", type: .risparmio, balance: 3000, excluded: false)
        let a4 = MockAcc(id: "4", name: "ETF", type: .investimento, balance: 7000, excluded: false)
        let all = [a1, a2, a3, a4]

        // 1) Categorie separate e riordinabili (Investimenti prima di Liquidità)
        var state = AccountsTabOrderState()
        state.categoryOrder = [.investments, .savings, .liquidity]
        state.setSortMode(.amountDesc, for: .liquidity)
        let groups = AccountOrdering.orderedGroups(
            activeAccounts: all,
            state: state,
            id: \.id, name: \.name,
            group: { AccountCategoryGroup.group(for: $0.type) },
            balance: \.balance, isExcluded: \.excluded
        )
        #expect(groups.map(\.group) == [.investments, .savings, .liquidity])
        // Dentro Liquidità (amountDesc) comprende anche l'escluso a2 (1200 > 500)
        #expect(groups[2].accounts.map(\.id) == ["2", "1"])

        // 2) moveWithinCategory impedisce a un conto di uscire dalla propria categoria
        let moved = AccountOrdering.moveWithinCategory(
            ids: ["1", "2", "4"], // "4" è Investimenti, non Liquidità!
            allowedIdsInCategory: ["1", "2"],
            fromIndex: 0,
            toIndex: 1
        )
        #expect(moved == ["2", "1"])

        // 3) Flat mode asc/desc include tutti i conti (anche esclusi)
        let flatAsc = AccountOrdering.orderList(
            accounts: all, sortMode: .amountAsc, customIds: [],
            id: \.id, name: \.name, balance: \.balance, isExcluded: \.excluded
        )
        #expect(flatAsc.map(\.id) == ["1", "2", "3", "4"])

        // 4) Home sort modes (balanceDesc, balanceAsc, nameAsc, nameDesc)
        let homeByName = AccountOrdering.orderHome(
            accounts: [a1, a3, a4], savedIds: ["1", "3", "4"], mode: .nameAsc,
            id: \.id, name: \.name, balance: \.balance
        )
        #expect(homeByName.map(\.name) == ["Conto B", "Deposito", "ETF"])

        let homeByBalDesc = AccountOrdering.orderHome(
            accounts: [a1, a3, a4], savedIds: ["1", "3", "4"], mode: .balanceDesc,
            id: \.id, name: \.name, balance: \.balance
        )
        #expect(homeByBalDesc.map(\.id) == ["4", "3", "1"])
    }

    @Test("Chiavi R-14 presenti in tutte le 7 lingue")
    func localizationKeysPresent() {
        let keys = [
            "account_group_savings",
            "account_group_investments",
            "account_order_title",
            "account_order_by_category",
            "account_order_without_categories",
            "account_order_category_hint",
            "account_order_empty_category",
            "account_sort_custom",
            "account_sort_balance_desc",
            "account_sort_balance_asc",
            "account_sort_name_asc",
            "account_sort_name_desc",
        ]
        for loc in ["it", "en", "de", "es", "fr", "ja", "zh-Hans"] {
            guard let path = Bundle.main.path(forResource: loc, ofType: "lproj"),
                  let bundle = Bundle(path: path) else {
                Issue.record("Missing bundle \(loc)")
                continue
            }
            for k in keys {
                let v = bundle.localizedString(forKey: k, value: "__MISSING__", table: nil)
                #expect(v != "__MISSING__" && !v.isEmpty, "Missing key \(k) in \(loc)")
            }
        }
    }
}
