import SwiftUI
import SwiftData

/// R-14: Tasto «Importo ↑/↓» con animazione freccia rotante a 360° (rispetta Reduce Motion).
struct RotatingAmountSortButton: View {
    let isActive: Bool
    let isAscending: Bool
    let accessibilityId: String
    var title: LocalizedStringKey = "Importo"
    let onTap: () -> Void

    @State private var spinDegrees: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            if !reduceMotion {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.72)) {
                    spinDegrees += 360
                }
            }
            onTap()
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(DS.Typo.caption.weight(.semibold))
                Image(systemName: isAscending ? "arrow.up" : "arrow.down")
                    .scaledFont(size: 11, weight: .bold)
                    .rotationEffect(.degrees(spinDegrees))
            }
            .foregroundStyle(isActive ? DS.onAccent : DS.ink)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(isActive ? DS.accent : DS.fog, in: Capsule())
        }
        .buttonStyle(.plain)
        .frame(minHeight: 34)
        .accessibilityIdentifier(accessibilityId)
    }
}

/// R-14: Foglio «Ordina conti» per la tab Conti.
/// Due modalità:
/// (a) Per categoria: riordina le categorie tra loro e i conti solo dentro la propria categoria (o per importo ↑/↓).
/// (b) Senza categorie: tutti i conti attivi insieme per importo ↑/↓ (freccia 360°) o personalizzato.
/// Include tutti i conti (anche esclusi dal totale) + ordinamento dedicato per i conti archiviati.
struct AccountsOrderSheet: View {
    @State private var liftedID: UUID?
    let activeAccounts: [Account]
    let archivedAccounts: [Account]
    let hideBalance: Bool
    @Binding var storedJSON: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var draft: AccountsTabOrderState = AccountsTabOrderState()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.l) {
                    // Selettore modalità: Per categoria / Senza categorie
                    HStack(spacing: 4) {
                        modeButton(
                            title: NSLocalizedString("account_order_by_category", value: "Per categoria", comment: "By category mode"),
                            mode: .byCategory,
                            id: "orderMode_byCategory"
                        )
                        modeButton(
                            title: NSLocalizedString("account_order_without_categories", value: "Senza categorie", comment: "Without categories mode"),
                            mode: .flat,
                            id: "orderMode_flat"
                        )
                    }
                    .padding(4)
                    .background(DS.fog, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, DS.Layout.margin)

                    if draft.mode == .byCategory {
                        byCategoryContent
                    } else {
                        flatContent
                    }

                    if !archivedAccounts.isEmpty {
                        archivedSection
                    }
                }
                .padding(.top, DS.Space.m)
                .padding(.bottom, DS.Space.xxl)
            }
            .background(DS.paper)
            .navigationTitle(NSLocalizedString("account_order_title", value: "Ordina conti", comment: "Order accounts title"))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Annulla") { dismiss() }
                        .accessibilityIdentifier("btn_cancelAccountsOrder")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Fine", comment: "Done")) {
                        let json = draft.encodedJSON()
                        storedJSON = json
                        AccountsTabOrderState.persist(draft, in: context)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(DS.ink)
                    .accessibilityIdentifier("btn_saveAccountsOrder")
                }
            }
            .onAppear {
                draft = AccountsTabOrderState.decode(from: storedJSON)
                seedCustomIdsIfNeeded()
            }
        }
        .presentationBackground(DS.paper)
    }

    // MARK: - Mode button

    private func modeButton(title: String, mode: AccountsDisplayMode, id: String) -> some View {
        let selected = draft.mode == mode
        return Button {
            draft.mode = mode // senza animazione: gli elenchi delle due modalità si sovrapponevano
        } label: {
            Text(title)
                .font(DS.Typo.secondary.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? DS.ink : DS.smoke)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(selected ? DS.surface : Color.clear, in: RoundedRectangle(cornerRadius: 11))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.18), value: draft.mode)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(id)
    }

    // MARK: - (a) Per categoria

    private func dotColor(for group: AccountCategoryGroup) -> Color {
        switch group {
        case .liquidity:   return DS.accent
        case .savings:     return DS.positive
        case .investments: return DS.planned
        }
    }

    private var byCategoryContent: some View {
        let groups = draft.normalizedCategoryOrder
        return VStack(alignment: .leading, spacing: DS.Space.l) {
            Text(NSLocalizedString("account_order_category_hint", value: "Sposta le categorie nell'ordine che preferisci. I conti restano sempre dentro la propria categoria.", comment: "By category ordering hint"))
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .padding(.horizontal, DS.Layout.margin)

            ForEach(Array(groups.enumerated()), id: \.element.id) { catIdx, cat in
                let catAccounts = orderedAccounts(in: cat)
                let catSort = draft.sortMode(for: cat)
                let dotColor = dotColor(for: cat)

                VStack(alignment: .leading, spacing: DS.Space.s) {
                    // Header categoria con spostamento categoria su/giù e sort interno
                    HStack(spacing: 8) {
                        Circle().fill(dotColor).frame(width: 9, height: 9)
                        Text(cat.localizedTitle)
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.ink)
                        Spacer(minLength: 4)
                        // Riordina categoria
                        HStack(spacing: 2) {
                            Button {
                                moveCategory(from: catIdx, delta: -1)
                            } label: {
                                Image(systemName: "chevron.up")
                                    .scaledFont(size: 12, weight: .semibold)
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                            .disabled(catIdx == 0)
                            .foregroundStyle(catIdx == 0 ? DS.smoke.opacity(0.3) : DS.ink)
                            .accessibilityIdentifier("btn_moveCatUp_\(cat.rawValue)")

                            Button {
                                moveCategory(from: catIdx, delta: 1)
                            } label: {
                                Image(systemName: "chevron.down")
                                    .scaledFont(size: 12, weight: .semibold)
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                            .disabled(catIdx == groups.count - 1)
                            .foregroundStyle(catIdx == groups.count - 1 ? DS.smoke.opacity(0.3) : DS.ink)
                            .accessibilityIdentifier("btn_moveCatDown_\(cat.rawValue)")
                        }
                    }
                    .padding(.horizontal, DS.Layout.margin)

                    // Controlli ordinamento interno della categoria
                    HStack(spacing: 8) {
                        Button {
                            draft.setSortMode(.custom, for: cat)
                        } label: {
                            Text(NSLocalizedString("account_sort_custom", value: "Personalizzato", comment: "Custom"))
                                .font(DS.Typo.caption.weight(.semibold))
                                .foregroundStyle(catSort == .custom ? DS.onAccent : DS.ink)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(catSort == .custom ? DS.accent : DS.fog, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("btn_catSortCustom_\(cat.rawValue)")

                        RotatingAmountSortButton(
                            isActive: catSort != .custom,
                            isAscending: catSort == .amountAsc,
                            accessibilityId: "btn_catSortAmount_\(cat.rawValue)"
                        ) {
                            draft.setSortMode(catSort.toggledAmountDirection(), for: cat)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, DS.Layout.margin)

                    if catAccounts.isEmpty {
                        Text(NSLocalizedString("account_order_empty_category", value: "Nessun conto in questa categoria", comment: "Empty category"))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                            .padding(.horizontal, DS.Layout.margin)
                            .padding(.vertical, 6)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(catAccounts.enumerated()), id: \.element.id) { idx, acc in
                                if idx > 0 { ThinDivider().padding(.leading, 14) }
                                accountOrderRow(
                                    account: acc,
                                    dotColor: dotColor,
                                    canMove: catSort == .custom && catAccounts.count > 1,
                                    canMoveUp: idx > 0,
                                    canMoveDown: idx < catAccounts.count - 1,
                                    onMoveUp: { moveAccountWithinCategory(cat, from: idx, delta: -1) },
                                    onMoveDown: { moveAccountWithinCategory(cat, from: idx, delta: 1) }
                                )
                            }
                        }
                        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.divider, lineWidth: 1))
                        .padding(.horizontal, DS.Layout.margin)
                    }
                }
            }
        }
    }

    // MARK: - (b) Senza categorie

    private var flatContent: some View {
        let ordered = AccountOrdering.orderList(
            accounts: activeAccounts,
            sortMode: draft.flatSortMode,
            customIds: draft.flatCustomIds,
            id: { $0.id.uuidString },
            name: { $0.name },
            balance: { $0.currentBalance },
            isExcluded: { $0.isExcludedFromTotal }
        )
        return VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(spacing: 8) {
                Button {
                    draft.flatSortMode = .custom
                } label: {
                    Text(NSLocalizedString("account_sort_custom", value: "Personalizzato", comment: "Custom"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(draft.flatSortMode == .custom ? DS.onAccent : DS.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(draft.flatSortMode == .custom ? DS.accent : DS.fog, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("btn_flatSortCustom")

                RotatingAmountSortButton(
                    isActive: draft.flatSortMode != .custom,
                    isAscending: draft.flatSortMode == .amountAsc,
                    accessibilityId: "btn_flatSortAmount"
                ) {
                    draft.flatSortMode = draft.flatSortMode.toggledAmountDirection()
                }
                Spacer()
            }
            .padding(.horizontal, DS.Layout.margin)

            VStack(spacing: 0) {
                ForEach(Array(ordered.enumerated()), id: \.element.id) { idx, acc in
                    if idx > 0 { ThinDivider().padding(.leading, 14) }
                    let group = AccountCategoryGroup.group(for: acc.accountType)
                    let dotColor = dotColor(for: group)
                    accountOrderRow(
                        account: acc,
                        dotColor: dotColor,
                        canMove: draft.flatSortMode == .custom && ordered.count > 1,
                        canMoveUp: idx > 0,
                        canMoveDown: idx < ordered.count - 1,
                        onMoveUp: { moveInFlat(from: idx, delta: -1, current: ordered) },
                        onMoveDown: { moveInFlat(from: idx, delta: 1, current: ordered) }
                    )
                }
            }
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.divider, lineWidth: 1))
            .padding(.horizontal, DS.Layout.margin)
        }
    }

    // MARK: - Conti archiviati

    private var archivedSection: some View {
        let ordered = AccountOrdering.orderList(
            accounts: archivedAccounts,
            sortMode: draft.archivedSortMode,
            customIds: draft.archivedCustomIds,
            id: { $0.id.uuidString },
            name: { $0.name },
            balance: { $0.currentBalance },
            isExcluded: { $0.isExcludedFromTotal }
        )
        return VStack(alignment: .leading, spacing: DS.Space.s) {
            ThinDivider().padding(.horizontal, DS.Layout.margin)
            Text(NSLocalizedString("Archiviati", comment: "Archived accounts"))
                .font(DS.Typo.rowName.weight(.semibold))
                .foregroundStyle(DS.smoke)
                .padding(.horizontal, DS.Layout.margin)

            HStack(spacing: 8) {
                Button {
                    draft.archivedSortMode = .custom
                } label: {
                    Text(NSLocalizedString("account_sort_custom", value: "Personalizzato", comment: "Custom"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(draft.archivedSortMode == .custom ? DS.onAccent : DS.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(draft.archivedSortMode == .custom ? DS.accent : DS.fog, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("btn_archivedSortCustom")

                RotatingAmountSortButton(
                    isActive: draft.archivedSortMode != .custom,
                    isAscending: draft.archivedSortMode == .amountAsc,
                    accessibilityId: "btn_archivedSortAmount"
                ) {
                    draft.archivedSortMode = draft.archivedSortMode.toggledAmountDirection()
                }
                Spacer()
            }
            .padding(.horizontal, DS.Layout.margin)

            VStack(spacing: 0) {
                ForEach(Array(ordered.enumerated()), id: \.element.id) { idx, acc in
                    if idx > 0 { ThinDivider().padding(.leading, 14) }
                    accountOrderRow(
                        account: acc,
                        dotColor: DS.smoke,
                        canMove: draft.archivedSortMode == .custom && ordered.count > 1,
                        canMoveUp: idx > 0,
                        canMoveDown: idx < ordered.count - 1,
                        onMoveUp: { moveInArchived(from: idx, delta: -1, current: ordered) },
                        onMoveDown: { moveInArchived(from: idx, delta: 1, current: ordered) }
                    )
                }
            }
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.divider, lineWidth: 1))
            .padding(.horizontal, DS.Layout.margin)
        }
    }

    // MARK: - Row & Move Helpers

    private func accountOrderRow(
        account: Account,
        dotColor: Color,
        canMove: Bool,
        canMoveUp: Bool,
        canMoveDown: Bool,
        onMoveUp: @escaping () -> Void,
        onMoveDown: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Circle().fill(dotColor).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name)
                    .font(DS.Typo.rowName)
                    .foregroundStyle(DS.ink)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(account.accountType.localizedName)
                    if account.isExcludedFromTotal {
                        Text("· " + NSLocalizedString("Escluso dal totale", comment: "Excluded"))
                    }
                }
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(account.currentBalance.currencyFormatted(hidden: hideBalance))
                .font(DS.Typo.secondary.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(DS.smoke)
            if canMove {
                HStack(spacing: 2) {
                    Button { lift(account.id); onMoveUp() } label: {
                        Image(systemName: "arrow.up")
                            .scaledFont(size: 11, weight: .semibold)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canMoveUp)
                    .foregroundStyle(canMoveUp ? DS.ink : DS.smoke.opacity(0.3))
                    .accessibilityIdentifier("btn_moveAccUp_\(account.name)")

                    Button { lift(account.id); onMoveDown() } label: {
                        Image(systemName: "arrow.down")
                            .scaledFont(size: 11, weight: .semibold)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canMoveDown)
                    .foregroundStyle(canMoveDown ? DS.ink : DS.smoke.opacity(0.3))
                    .accessibilityIdentifier("btn_moveAccDown_\(account.name)")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 12))
        .scaleEffect(liftedID == account.id ? 1.035 : 1)
        .shadow(color: .black.opacity(liftedID == account.id ? 0.2 : 0), radius: 12, y: 6)
        .zIndex(liftedID == account.id ? 1 : 0)
    }

    private func lift(_ id: UUID) {
        haptic(.medium)
        withAnimation(.spring(response: 0.22, dampingFraction: 0.7)) { liftedID = id }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(380))
            if liftedID == id { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { liftedID = nil } }
        }
    }

    private func orderedAccounts(in group: AccountCategoryGroup) -> [Account] {
        let subset = activeAccounts.filter { AccountCategoryGroup.group(for: $0.accountType) == group }
        return AccountOrdering.orderList(
            accounts: subset,
            sortMode: draft.sortMode(for: group),
            customIds: draft.customIds(for: group),
            id: { $0.id.uuidString },
            name: { $0.name },
            balance: { $0.currentBalance },
            isExcluded: { $0.isExcludedFromTotal }
        )
    }

    private func seedCustomIdsIfNeeded() {
        for cat in AccountCategoryGroup.defaultOrder {
            if draft.customIds(for: cat).isEmpty {
                draft.setCustomIds(orderedAccounts(in: cat).map { $0.id.uuidString }, for: cat)
            }
        }
        if draft.flatCustomIds.isEmpty {
            let flat = AccountOrdering.orderList(
                accounts: activeAccounts,
                sortMode: .custom,
                customIds: [],
                id: { $0.id.uuidString },
                name: { $0.name },
                balance: { $0.currentBalance },
                isExcluded: { $0.isExcludedFromTotal }
            )
            draft.flatCustomIds = flat.map { $0.id.uuidString }
        }
        if draft.archivedCustomIds.isEmpty {
            draft.archivedCustomIds = archivedAccounts.map { $0.id.uuidString }
        }
    }

    private func moveCategory(from index: Int, delta: Int) {
        var order = draft.normalizedCategoryOrder
        let target = index + delta
        guard target >= 0, target < order.count else { return }
        let item = order.remove(at: index)
        order.insert(item, at: target)
        withAnimation(.easeInOut(duration: 0.2)) { draft.categoryOrder = order }
    }

    private func moveAccountWithinCategory(_ cat: AccountCategoryGroup, from index: Int, delta: Int) {
        let current = orderedAccounts(in: cat)
        let allowed = Set(current.map { $0.id.uuidString })
        let ids = current.map { $0.id.uuidString }
        let moved = AccountOrdering.moveWithinCategory(ids: ids, allowedIdsInCategory: allowed, fromIndex: index, toIndex: index + delta)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            draft.setSortMode(.custom, for: cat)
            draft.setCustomIds(moved, for: cat)
        }
    }

    private func moveInFlat(from index: Int, delta: Int, current: [Account]) {
        var ids = current.map { $0.id.uuidString }
        let target = index + delta
        guard target >= 0, target < ids.count else { return }
        let item = ids.remove(at: index)
        ids.insert(item, at: target)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            draft.flatSortMode = .custom
            draft.flatCustomIds = ids
        }
    }

    private func moveInArchived(from index: Int, delta: Int, current: [Account]) {
        var ids = current.map { $0.id.uuidString }
        let target = index + delta
        guard target >= 0, target < ids.count else { return }
        let item = ids.remove(at: index)
        ids.insert(item, at: target)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            draft.archivedSortMode = .custom
            draft.archivedCustomIds = ids
        }
    }
}
