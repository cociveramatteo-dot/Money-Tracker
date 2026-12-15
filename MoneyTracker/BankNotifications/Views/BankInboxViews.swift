import SwiftData
import SwiftUI

/// Banner in Home quando ci sono bozze bancarie da confermare (S-83e, Variante C Adaptive Sentiero).
struct BankHomeBannerView: View {
    @State private var showInbox = false
    private var vm: BankInboxViewModel { BankInboxViewModel.shared }

    var body: some View {
        let count = vm.snapshot.visibleActiveDrafts.count
        if count > 0 {
            HStack(spacing: DS.Space.s) {
                Image(systemName: BankFeatureFlags.genericNotificationsEnabled ? "tray.and.arrow.down.fill" : "wallet.bifold.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(DS.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1
                         ? (BankFeatureFlags.genericNotificationsEnabled
                            ? L("bank_notif_home_banner_title_one", "1 movimento dalla banca da confermare")
                            : L("wallet_home_banner_title_one", "1 pagamento Wallet da confermare"))
                         : String.localizedStringWithFormat(
                             BankFeatureFlags.genericNotificationsEnabled
                                ? L("bank_notif_home_banner_title", "%lld movimenti dalla banca da confermare")
                                : L("wallet_home_banner_title", "%lld pagamenti Wallet da confermare"),
                             Int64(count)
                         ))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    Text(BankFeatureFlags.genericNotificationsEnabled
                         ? L("bank_notif_beta_caption", "Notifiche sul dispositivo · Beta")
                         : L("wallet_caption", "Pagamenti Wallet sul dispositivo"))
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                }
                Spacer(minLength: DS.Space.xs)
                Button {
                    showInbox = true
                } label: {
                    Text(L("bank_notif_review_cta", "Rivedi"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(DS.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_banner_review")
            }
            .padding(.horizontal, DS.Space.m)
            .padding(.vertical, DS.Space.s)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
            .padding(.horizontal, DS.Layout.margin)
            .padding(.bottom, DS.Space.s)
            .sheet(isPresented: $showInbox) {
                BankInboxSheet()
            }
            .accessibilityIdentifier("bank_home_banner")
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// Cassetta bozze bancarie da confermare (S-83e + S-83n).
struct BankInboxSheet: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.modelContext) var context
    @Query var accounts: [Account]
    @Query var categories: [Category]
    @Query var recentTransactions: [Transaction]
    @Query var splits: [Split]
    @Query var splitPayments: [SplitPayment]
    @AppStorage("demoModeEnabled") var demoModeEnabled = false
    @AppStorage("currencyCode") var currencyCode = "EUR"

    @State var editingDraft: BankDraftItem?
    @State var editingDraftPrefilledTransferTarget: UUID?
    @State var editingTransferPair: BankTransferPair?
    @State var pairFeeToggles: [String: Bool] = [:]
    @State var lastConversionUndo: BankTransferConversionUndoToken?
    @State var showSetupGuide = false
    @State var showConfirmAllAlert = false
    @State var pendingDelete: DeleteConfirmationItem?
    @State var reuse: [String: BankMemoryProposal] = [:]
    @State var refundDraft: BankDraftItem?

    let vm: BankInboxViewModel

    init(viewModel: BankInboxViewModel = .shared) {
        self.vm = viewModel
        let cutoff = Calendar.current.date(
            byAdding: .day,
            value: -BankExistingTransactionMatcher.lookbackDays,
            to: Date()
        ) ?? .distantPast
        _recentTransactions = Query(filter: #Predicate<Transaction> { $0.date >= cutoff })
    }
    func existingMatches(for draft: BankDraftItem, ownTransfer: Bool) -> [Transaction] {
        guard !ownTransfer, draft.foreignAmount(in: currencyCode) == nil else { return [] }
        return BankExistingTransactionMatcher.matches(for: draft, in: recentTransactions)
    }

    func suggestsOwnTransfer(_ draft: BankDraftItem, using rules: BankDraftAccounts) -> Bool {
        draft.suggestsOwnTransfer == true || rules.counterpart(for: draft) != nil
    }

    struct MemoryRefreshInput: Equatable {
        let drafts: [BankDraftItem]
        let categories: [MemoryReuse.CategoryChoice]
        let scope: String
        let demo: Bool
    }

    struct BankMemoryProposal {
        var category: MemoryReuse.CategoryChoice?
        var recurringTitle: String?
        var personIds: Set<String> = []
        let scope: String
    }

    func currentProposal(for draft: BankDraftItem) -> BankMemoryProposal? {
        let scope = MemoryScopeDefaults.load()
        guard !scope.demoMode, !demoModeEnabled, let proposal = reuse[draft.id],
              proposal.scope == scope.scope else { return nil }
        return proposal
    }

    func refreshMemoryProposals(drafts: [BankDraftItem]) async {
        let scope = MemoryScopeDefaults.load()
        let reader = MemoryService.readOnlyForActiveAppScope()
        let catalog = categories.map(\.memoryChoice)
        let now = Int64(Date().timeIntervalSince1970)
        var proposals: [String: BankMemoryProposal] = [:]
        guard !scope.demoMode, !demoModeEnabled else { reuse = [:]; return }
        for draft in drafts {
            guard !Task.isCancelled else { return }
            guard draft.status == .pending, let party = draft.merchantKey else { continue }
            var proposal = BankMemoryProposal(scope: scope.scope)
            proposal.category = await MemoryReuse.category(
                party: party, direction: draft.direction, catalog: catalog, service: reader, now: now
            )
            if draft.kind == .directDebit && draft.direction == .out {
                proposal.recurringTitle = await reader.suggestTitle(counterpartyKey: party, now: now).topTitle
            }
            if draft.kind == .transferIn && draft.direction == .in {
                proposal.personIds = await reader.personAliasTargets(counterpartyKey: party)
            }
            proposals[draft.id] = proposal
        }
        guard !Task.isCancelled, MemoryScopeDefaults.load() == scope else { return }
        reuse = proposals
    }

    func suggestedCategory(for draft: BankDraftItem) -> MemoryReuse.CategoryChoice? {
        guard let choice = currentProposal(for: draft)?.category,
              let current = categories.first(where: { $0.id.uuidString == choice.id }) else { return nil }
        return current.memoryChoice
    }

    func draftWithCurrentCategory(_ draft: BankDraftItem) -> BankDraftItem {
        guard let category = suggestedCategory(for: draft) else { return draft }
        var copy = draft
        copy.suggestedCategory = category.name
        return copy
    }

    func recurringMatch(for draft: BankDraftItem, account: Account?) -> Transaction? {
        guard draft.existingMatchDismissed != true, draft.possibleDuplicateOfId == nil,
              draft.awaitsSettlement != true, !draft.preauthSuspect, draft.foreignAmount(in: currencyCode) == nil,
              let title = currentProposal(for: draft)?.recurringTitle, let cents = draft.amountCents else { return nil }
        let recurring = recentTransactions.filter {
            (!$0.templateId.isEmpty || !$0.recurringFrequency.isEmpty) && $0.account?.isArchived != true
        }
        let id = MemoryReuse.recurringMatches(
            title: title, cents: cents, eventAt: draft.eventAtEpochSeconds,
            accountId: account?.id.uuidString, candidates: recurring.map(BankExistingTransactionMatcher.existing)
        )
        return recurring.first { $0.id.uuidString == id }
    }

    func refundCredit(for draft: BankDraftItem, index: SplitIndex) -> MemoryReuse.Credit? {
        guard draft.existingMatchDismissed != true, draft.possibleDuplicateOfId == nil,
              draft.awaitsSettlement != true, !draft.preauthSuspect,
              draft.foreignAmount(in: currencyCode) == nil, let amount = draft.decimalAmount,
              let personIds = currentProposal(for: draft)?.personIds, personIds.count == 1 else { return nil }
        let candidates = index.resultsBySplitId.values.flatMap { result -> [MemoryReuse.Credit] in
            guard result.isValid, result.status == .open,
                  !index.hasDuplicateSplits(forExpenseId: result.expenseTransactionId) else { return [] }
            return result.participants.map {
                .init(splitId: result.splitId, participantId: $0.id, name: $0.name, remaining: $0.remaining)
            }
        }
        return MemoryReuse.credit(personIds: personIds, amount: amount, candidates: candidates)
    }

    func refundExpense(id: UUID) -> Transaction? {
        try? context.fetch(FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == id })).first
    }

    var refundIndex: SplitIndex {
        guard let transactions = try? context.fetch(FetchDescriptor<Transaction>()) else { return .empty }
        return SplitSnapshotAdapter.buildIndex(
            splits: splits, payments: splitPayments, transactions: transactions, currencyCode: currencyCode
        )
    }

    func readyDrafts(using rules: BankDraftAccounts, transferExcludedIds: Set<String>) -> [BankDraftItem] {
        let pairedIds = Set(rules.walletPairs().flatMap { [$0.walletDraftId, $0.bankDraftId] }).union(transferExcludedIds)
        // L'indice dei crediti costa un fetch completo: lo costruisco al massimo una volta per passata, solo se serve.
        var cachedRefundIndex: SplitIndex?
        func sharedRefundIndex() -> SplitIndex {
            if let cachedRefundIndex { return cachedRefundIndex }
            let index = refundIndex
            cachedRefundIndex = index
            return index
        }
        return rules.snapshot.visibleActiveDrafts.filter { d in
            !pairedIds.contains(d.id) &&
            d.status == .pending && d.transferReferenceHash == nil && d.accountEvidence?.settlement != true && d.suggestsOwnTransfer != true && !d.preauthSuspect && d.foreignAmount(in: currencyCode) == nil &&
            d.direction != .unknown &&
            (d.amountCents ?? 0) > 0 &&
            d.possibleDuplicateOfId == nil &&
            existingMatches(for: d, ownTransfer: false).isEmpty &&
            recurringMatch(for: d, account: resolvedAccount(for: d, using: rules)) == nil &&
            (currentProposal(for: d)?.personIds.isEmpty != false || refundCredit(for: d, index: sharedRefundIndex()) == nil) &&
            !d.parsedWithProvisionalFormat && rules.resolveAssociation(d).eligibleForConfirmAll
        }
    }

    var splitIndex: SplitIndex {
        SplitSnapshotAdapter.buildIndex(
            splits: splits,
            payments: splitPayments,
            transactions: recentTransactions,
            currencyCode: currencyCode
        )
    }

    var body: some View {
        let snapshot = vm.snapshot
        let visibleDrafts = snapshot.visibleActiveDrafts
        let index = BankTransferDraft.ReferenceIndex(snapshot.drafts)
        let rules = BankDraftAccounts(accounts: accounts, snapshot: snapshot, referenceIndex: index)
        let walletPairs = BankFeatureFlags.genericNotificationsEnabled ? rules.walletPairs() : []
        let walletPairedIds = Set(walletPairs.flatMap { [$0.walletDraftId, $0.bankDraftId] })
        let activeById = Dictionary(visibleDrafts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let activeTransferPairs = BankFeatureFlags.genericNotificationsEnabled
            ? snapshot.activeTransferPairs.filter {
                activeById[$0.debitDraftId] != nil && activeById[$0.creditDraftId] != nil
            }
            : []
        let fusedTransferPairs = activeTransferPairs.filter { $0.state == .fused }
        let suggestedTransferPairs = activeTransferPairs.filter { $0.state == .proposed }
        let ambiguousChoices = BankFeatureFlags.genericNotificationsEnabled
            ? (vm.lastTransferPairing?.ambiguousChoices ?? []).filter { choice in
                activeById[choice.anchorDraftId] != nil &&
                choice.candidateDraftIds.filter { activeById[$0] != nil }.count > 1
            }
            : []
        let hiddenFusedIds = Set(fusedTransferPairs.flatMap { [$0.debitDraftId, $0.creditDraftId] })
        let suggestedPairIds = Set(suggestedTransferPairs.flatMap { [$0.debitDraftId, $0.creditDraftId] })
        let transferExcludedIds: Set<String> = {
            var s = hiddenFusedIds.union(suggestedPairIds)
            for c in ambiguousChoices {
                s.insert(c.anchorDraftId)
                s.formUnion(c.candidateDraftIds)
            }
            return s
        }()
        let standaloneDrafts = visibleDrafts.filter {
            !walletPairedIds.contains($0.id) && !hiddenFusedIds.contains($0.id) && !suggestedPairIds.contains($0.id)
        }
        let ready = readyDrafts(using: rules, transferExcludedIds: transferExcludedIds)
        let excludedFromConfirmAllCount = standaloneDrafts.filter { d in
            d.status == .pending && !ready.contains(where: { $0.id == d.id }) &&
            rules.resolveAssociation(d).state == .probable
        }.count + walletPairs.count + activeTransferPairs.count
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Space.m) {
                    if let undoToken = lastConversionUndo {
                        conversionUndoBanner(token: undoToken)
                    }
                    if visibleDrafts.isEmpty {
                        emptyStateCard
                    } else {
                        if !walletPairs.isEmpty {
                            walletPairsExcludedBanner
                        }
                        if ready.count > 1 || (ready.count >= 1 && excludedFromConfirmAllCount > 0) {
                            confirmAllSection(count: ready.count, excludedCount: excludedFromConfirmAllCount)
                        }
                        ForEach(fusedTransferPairs) { pair in
                            if let debitDraft = activeById[pair.debitDraftId],
                               let creditDraft = activeById[pair.creditDraftId] {
                                fusedTransferPairCard(pair: pair, debit: debitDraft, credit: creditDraft, using: rules)
                            }
                        }
                        ForEach(suggestedTransferPairs) { pair in
                            if let debitDraft = activeById[pair.debitDraftId],
                               let creditDraft = activeById[pair.creditDraftId] {
                                suggestedTransferPairFrame(pair: pair, debit: debitDraft, credit: creditDraft, using: rules)
                            }
                        }
                        ForEach(ambiguousChoices) { choice in
                            if let anchor = activeById[choice.anchorDraftId] {
                                let candidates = choice.candidateDraftIds.compactMap { activeById[$0] }
                                if candidates.count > 1 {
                                    ambiguousTransferChoiceCard(anchor: anchor, candidates: candidates)
                                }
                            }
                        }
                        ForEach(walletPairs) { pair in
                            if let wallet = snapshot.activeDrafts.first(where: { $0.id == pair.walletDraftId }),
                               let bank = snapshot.activeDrafts.first(where: { $0.id == pair.bankDraftId }) {
                                walletPairCard(pair: pair, wallet: wallet, bank: bank, using: rules)
                            }
                        }
                        ForEach(standaloneDrafts) { draft in
                            draftCard(draft, using: rules)
                        }
                    }

                    if BankFeatureFlags.genericNotificationsEnabled && !vm.snapshot.teachItems.isEmpty {
                        teachSection
                    }

                    #if DEBUG
                    demoSimulateCard
                    #else
                    if demoModeEnabled { demoSimulateCard }
                    #endif
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.vertical, DS.Space.m)
            }
            .background(DS.paper)
            .navigationTitle(BankFeatureFlags.genericNotificationsEnabled
                             ? L("bank_notif_inbox_title", "Movimenti dalla banca")
                             : L("wallet_inbox_title", "Pagamenti Wallet"))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("bank_notif_guide_short", "Guida")) {
                        showSetupGuide = true
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) { dismiss() }
                }
            }
            .sheet(item: $editingDraft, onDismiss: { editingDraftPrefilledTransferTarget = nil }) { draft in
                BankDraftEditorSheet(
                    draft: draftWithCurrentCategory(draft),
                    accounts: accounts,
                    categories: categories,
                    currencyCode: currencyCode,
                    suggestsTransfer: suggestsOwnTransfer(draft, using: rules) || editingDraftPrefilledTransferTarget != nil,
                    recordedTransfer: BankDraftConfirmationService.recordedTransfer(
                        for: draft, in: index.candidates(for: draft), context: context
                    ),
                    prefilledCreditAccountId: editingDraftPrefilledTransferTarget
                )
                .id(currencyCode)
            }
            .sheet(item: $refundDraft) { draft in
                if let credit = refundCredit(for: draft, index: refundIndex),
                   let split = splits.first(where: { $0.id == credit.splitId }),
                   let expense = refundExpense(id: split.expenseTransactionId),
                   let account = rules.resolveAssociation(draft).accountId {
                    AddSplitPaymentSheet(
                        split: split, expense: expense, initialParticipantId: credit.participantId,
                        bankProposal: .init(draft: draft, accountId: account, participantId: credit.participantId,
                                            scope: MemoryScopeDefaults.load().scope, viewModel: vm)
                    )
                }
            }
            .sheet(item: $editingTransferPair) { pair in
                if let debitDraft = activeById[pair.debitDraftId],
                   let creditDraft = activeById[pair.creditDraftId] {
                    BankTransferPairEditorSheet(
                        pair: pair,
                        debitDraft: debitDraft,
                        creditDraft: creditDraft,
                        accounts: accounts,
                        categories: categories,
                        currencyCode: currencyCode,
                        recordFeeAsExpense: pairFeeToggles[pair.id] ?? true,
                        viewModel: vm
                    )
                }
            }
            .sheet(isPresented: $showSetupGuide) {
                BankSetupGuideSheet()
            }
            .alert(
                L("bank_notif_confirm_all_title", "Conferma tutti i movimenti"),
                isPresented: $showConfirmAllAlert
            ) {
                Button(NSLocalizedString("Annulla", comment: ""), role: .cancel) {}
                Button(L("bank_notif_confirm_cta", "Conferma")) {
                    Task { await confirmAllReady() }
                }
            } message: {
                let total = ready.reduce(Decimal(0)) { $0 + ($1.decimalAmount ?? 0) }
                Text(String.localizedStringWithFormat(
                    L("bank_notif_confirm_all_message", "Registrare %lld movimenti per %@?"),
                    Int64(ready.count),
                    total.currencyFormatted
                ))
            }
            .alert(
                L("bank_notif_transfer_error_title", "Conferma non completata"),
                isPresented: Binding(
                    get: { vm.lastConfirmationError != nil },
                    set: { if !$0 { vm.clearConfirmationError() } }
                )
            ) {
                Button(NSLocalizedString("OK", comment: ""), role: .cancel) {
                    vm.clearConfirmationError()
                }
            } message: {
                Text(
                    vm.lastConfirmationError?.localizedMessage()
                    ?? L("bank_notif_transfer_review", "Giroconto non salvato. Controlla i conti e le notifiche collegate.")
                )
            }
            .deleteConfirmationAlert($pendingDelete)
            .task(id: MemoryRefreshInput(drafts: snapshot.activeDrafts, categories: categories.map(\.memoryChoice),
                                         scope: MemoryScopeDefaults.load().scope, demo: demoModeEnabled)) {
                await refreshMemoryProposals(drafts: snapshot.activeDrafts)
            }
            .task {
                await vm.reload(context: context)
                let activeDigital = Set(accounts.filter { !$0.isArchived && $0.accountType != .contanti }.map(\.id))
                await vm.migrateWalletAssociationsIfNeeded(activeAccountIds: activeDigital)
                if BankFeatureFlags.genericNotificationsEnabled {
                    await vm.reconcileWalletPairs(activeAccountIDs: activeDigital)
                    await vm.reconcileTransferPairs(accounts: accounts)
                }
            }
        }
    }

    var emptyStateCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(L("bank_notif_empty_title", "Nessuna bozza in attesa"))
                .font(DS.Typo.sectionTitle)
                .foregroundStyle(DS.ink)
            Text(BankFeatureFlags.genericNotificationsEnabled
                 ? L("bank_notif_empty_body", "Quando arriva una notifica dalla tua banca, apparirà qui come bozza pronta da confermare con un tocco.")
                 : L("wallet_empty_body", "Quando paghi con Apple Pay o Wallet, la bozza apparirà qui pronta da confermare con un tocco."))
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)
            Button {
                showSetupGuide = true
            } label: {
                Text(BankFeatureFlags.genericNotificationsEnabled
                     ? L("bank_notif_open_guide_cta", "Configura con Comandi")
                     : L("wallet_notif_open_guide_cta", "Configura Wallet"))
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.onAccent)
                    .padding(.horizontal, DS.Space.m)
                    .padding(.vertical, DS.Space.s)
                    .background(DS.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, DS.Space.xs)
        }
        .padding(DS.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    var walletPairsExcludedBanner: some View {
        HStack(alignment: .top, spacing: DS.Space.s) {
            Image(systemName: "info.circle")
                .scaledFont(size: 14, weight: .semibold)
                .foregroundStyle(DS.plannedText)
                .padding(.top, 1)
                .accessibilityHidden(true)
            Text(L("bank_wallet_pair_excluded_banner", "Le coppie Wallet + banca restano fuori da «Conferma tutti» finché scegli cosa tenere."))
                .font(DS.Typo.caption)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
        .accessibilityIdentifier("bank_wallet_pairs_excluded_banner")
    }

    func confirmAllSection(count: Int, excludedCount: Int) -> some View {
        VStack(spacing: 6) {
            confirmAllButton(count: count)
            if excludedCount > 0 {
                Text(String.localizedStringWithFormat(
                    L("bank_notif_confirm_all_excluded", "%lld bozze restano fuori: conto probabile o coppia Wallet"),
                    Int64(excludedCount)
                ))
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("bank_confirm_all_excluded_note")
            }
        }
    }

    func confirmAllButton(count: Int) -> some View {
        Button {
            FullAccessGate.run { showConfirmAllAlert = true }
        } label: {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                Text(String.localizedStringWithFormat(
                    L("bank_notif_confirm_all_btn", "Conferma tutti (%lld)"),
                    Int64(count)
                ))
                .font(DS.Typo.rowName.weight(.semibold))
            }
            .foregroundStyle(DS.onAccent)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(DS.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    var teachSection: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            SectionLabel(text: LocalizedStringKey(L("bank_notif_teach_section", "Notifiche non riconosciute (7 giorni)")))
            ForEach(vm.snapshot.teachItems) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.sourceLabel).font(DS.Typo.caption.weight(.semibold)).foregroundStyle(DS.ink)
                    Text(item.maskedText).font(DS.Typo.caption).foregroundStyle(DS.smoke)
                    Button(L("bank_notif_dismiss_cta", "Scarta")) {
                        Task { await vm.dismissTeachItem(item.id) }
                    }
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.accent)
                }
                .padding(DS.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    var demoSimulateCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(L("bank_notif_sim_title", "Simulatore locale (Debug / Demo)"))
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.smoke)
            Button {
                Task {
                    await vm.setEnabled(true)
                    if BankFeatureFlags.genericNotificationsEnabled {
                        await vm.injectDemoNotification(
                            title: "Pagamento carta",
                            body: "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM"
                        )
                    } else {
                        await vm.injectDemoWalletPayment(
                            amountText: "4,50 €",
                            merchant: "Bar Mario",
                            cardLast4: "2813"
                        )
                    }
                }
            } label: {
                Text(BankFeatureFlags.genericNotificationsEnabled
                     ? L("bank_notif_sim_btn", "Simula notifica UniCredit (4,50 €)")
                     : L("wallet_sim_btn", "Simula pagamento Wallet (4,50 €)"))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.accent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("bank_btn_simulate")
        }
        .padding(DS.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.fog.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    func resolvedAccount(for draft: BankDraftItem, using rules: BankDraftAccounts) -> Account? {
        guard let id = rules.resolve(draft).accountID else { return nil }
        return accounts.first { $0.id == id }
    }

    func confirmAllReady() async {
        let rules = BankDraftAccounts(accounts: accounts, snapshot: vm.snapshot)
        let activePairs = vm.snapshot.activeTransferPairs
        var transferExcluded = Set(activePairs.flatMap { [$0.debitDraftId, $0.creditDraftId] })
        for choice in vm.lastTransferPairing?.ambiguousChoices ?? [] {
            transferExcluded.insert(choice.anchorDraftId)
            transferExcluded.formUnion(choice.candidateDraftIds)
        }
        for draft in readyDrafts(using: rules, transferExcludedIds: transferExcluded) {
            let assoc = rules.resolveAssociation(draft)
            guard let amt = draft.decimalAmount,
                  let accId = assoc.accountId,
                  let acc = accounts.first(where: { $0.id == accId }) else { continue }
            _ = await BankDraftConfirmationService.confirmDraft(
                draft,
                name: draft.displayName,
                amount: amt,
                direction: draft.direction,
                categoryName: draftWithCurrentCategory(draft).suggestedCategory ?? "Altro",
                date: Date(timeIntervalSince1970: TimeInterval(draft.eventAtEpochSeconds)),
                account: acc,
                requiresVerifiedAccount: true,
                allowConsolidatedProbable: true,
                rememberAccount: false,
                rememberMerchant: false,
                categories: categories,
                context: context
            )
        }
    }

    func directionLabel(_ d: BankMovementDirection) -> String {
        switch d {
        case .in: return NSLocalizedString("Entrata", comment: "")
        case .out: return NSLocalizedString("Uscita", comment: "")
        case .unknown: return L("bank_notif_direction_unknown", "Entrata o uscita?")
        }
    }

    func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}
