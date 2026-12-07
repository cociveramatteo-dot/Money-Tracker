import SwiftData
import SwiftUI

/// Banner in Home quando ci sono bozze bancarie da confermare (S-83e, Variante C Adaptive Sentiero).
struct BankHomeBannerView: View {
    @State private var showInbox = false
    private var vm: BankInboxViewModel { BankInboxViewModel.shared }

    var body: some View {
        let count = vm.snapshot.activeDrafts.count
        if count > 0 {
            HStack(spacing: DS.Space.s) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(DS.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1
                         ? L("bank_notif_home_banner_title_one", "1 movimento dalla banca da confermare")
                         : String.localizedStringWithFormat(
                             L("bank_notif_home_banner_title", "%lld movimenti dalla banca da confermare"),
                             Int64(count)
                         ))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    Text(L("bank_notif_beta_caption", "Notifiche sul dispositivo · Beta"))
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var accounts: [Account]
    @Query private var categories: [Category]
    @Query private var recentTransactions: [Transaction]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @AppStorage("currencyCode") private var currencyCode = "EUR"

    @State private var editingDraft: BankDraftItem?
    @State private var editingDraftPrefilledTransferTarget: UUID?
    @State private var editingTransferPair: BankTransferPair?
    @State private var pairFeeToggles: [String: Bool] = [:]
    @State private var lastConversionUndo: BankTransferConversionUndoToken?
    @State private var showSetupGuide = false
    @State private var showConfirmAllAlert = false
    @State private var pendingDelete: DeleteConfirmationItem?
    @State private var reuse: [String: BankMemoryProposal] = [:]
    @State private var refundDraft: BankDraftItem?

    private let vm: BankInboxViewModel

    init(viewModel: BankInboxViewModel = .shared) {
        self.vm = viewModel
        let cutoff = Calendar.current.date(
            byAdding: .day,
            value: -BankExistingTransactionMatcher.lookbackDays,
            to: Date()
        ) ?? .distantPast
        _recentTransactions = Query(filter: #Predicate<Transaction> { $0.date >= cutoff })
    }
    private func existingMatches(for draft: BankDraftItem, ownTransfer: Bool) -> [Transaction] {
        guard !ownTransfer, draft.foreignAmount(in: currencyCode) == nil else { return [] }
        return BankExistingTransactionMatcher.matches(for: draft, in: recentTransactions)
    }

    private func suggestsOwnTransfer(_ draft: BankDraftItem, using rules: BankDraftAccounts) -> Bool {
        draft.suggestsOwnTransfer == true || rules.counterpart(for: draft) != nil
    }

    private struct MemoryRefreshInput: Equatable {
        let drafts: [BankDraftItem]
        let categories: [MemoryReuse.CategoryChoice]
        let scope: String
        let demo: Bool
    }

    private struct BankMemoryProposal {
        var category: MemoryReuse.CategoryChoice?
        var recurringTitle: String?
        var personIds: Set<String> = []
        let scope: String
    }

    private func currentProposal(for draft: BankDraftItem) -> BankMemoryProposal? {
        let scope = MemoryScopeDefaults.load()
        guard !scope.demoMode, !demoModeEnabled, let proposal = reuse[draft.id],
              proposal.scope == scope.scope else { return nil }
        return proposal
    }

    private func refreshMemoryProposals(drafts: [BankDraftItem]) async {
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

    private func suggestedCategory(for draft: BankDraftItem) -> MemoryReuse.CategoryChoice? {
        guard let choice = currentProposal(for: draft)?.category,
              let current = categories.first(where: { $0.id.uuidString == choice.id }) else { return nil }
        return current.memoryChoice
    }

    private func draftWithCurrentCategory(_ draft: BankDraftItem) -> BankDraftItem {
        guard let category = suggestedCategory(for: draft) else { return draft }
        var copy = draft
        copy.suggestedCategory = category.name
        return copy
    }

    private func recurringMatch(for draft: BankDraftItem, account: Account?) -> Transaction? {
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

    private func refundCredit(for draft: BankDraftItem, index: SplitIndex) -> MemoryReuse.Credit? {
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

    private func refundExpense(id: UUID) -> Transaction? {
        try? context.fetch(FetchDescriptor<Transaction>(predicate: #Predicate { $0.id == id })).first
    }

    private var refundIndex: SplitIndex {
        guard let transactions = try? context.fetch(FetchDescriptor<Transaction>()) else { return .empty }
        return SplitSnapshotAdapter.buildIndex(
            splits: splits, payments: splitPayments, transactions: transactions, currencyCode: currencyCode
        )
    }

    private func readyDrafts(using rules: BankDraftAccounts, transferExcludedIds: Set<String>) -> [BankDraftItem] {
        let pairedIds = Set(rules.walletPairs().flatMap { [$0.walletDraftId, $0.bankDraftId] }).union(transferExcludedIds)
        // L'indice dei crediti costa un fetch completo: lo costruisco al massimo una volta per passata, solo se serve.
        var cachedRefundIndex: SplitIndex?
        func sharedRefundIndex() -> SplitIndex {
            if let cachedRefundIndex { return cachedRefundIndex }
            let index = refundIndex
            cachedRefundIndex = index
            return index
        }
        return rules.snapshot.activeDrafts.filter { d in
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

    private var splitIndex: SplitIndex {
        SplitSnapshotAdapter.buildIndex(
            splits: splits,
            payments: splitPayments,
            transactions: recentTransactions,
            currencyCode: currencyCode
        )
    }

    var body: some View {
        let snapshot = vm.snapshot
        let index = BankTransferDraft.ReferenceIndex(snapshot.drafts)
        let rules = BankDraftAccounts(accounts: accounts, snapshot: snapshot, referenceIndex: index)
        let walletPairs = rules.walletPairs()
        let walletPairedIds = Set(walletPairs.flatMap { [$0.walletDraftId, $0.bankDraftId] })
        let activeById = Dictionary(snapshot.activeDrafts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let activeTransferPairs = snapshot.activeTransferPairs.filter {
            activeById[$0.debitDraftId] != nil && activeById[$0.creditDraftId] != nil
        }
        let fusedTransferPairs = activeTransferPairs.filter { $0.state == .fused }
        let suggestedTransferPairs = activeTransferPairs.filter { $0.state == .proposed }
        let ambiguousChoices = (vm.lastTransferPairing?.ambiguousChoices ?? []).filter { choice in
            activeById[choice.anchorDraftId] != nil &&
            choice.candidateDraftIds.filter { activeById[$0] != nil }.count > 1
        }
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
        let standaloneDrafts = snapshot.activeDrafts.filter {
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
                    if snapshot.activeDrafts.isEmpty {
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

                    if !vm.snapshot.teachItems.isEmpty {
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
            .navigationTitle(L("bank_notif_inbox_title", "Movimenti dalla banca"))
            .navigationBarTitleDisplayMode(.inline)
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
            .deleteConfirmationAlert($pendingDelete)
            .task(id: MemoryRefreshInput(drafts: snapshot.activeDrafts, categories: categories.map(\.memoryChoice),
                                         scope: MemoryScopeDefaults.load().scope, demo: demoModeEnabled)) {
                await refreshMemoryProposals(drafts: snapshot.activeDrafts)
            }
            .task {
                await vm.reload()
                let activeDigital = Set(accounts.filter { !$0.isArchived && $0.accountType != .contanti }.map(\.id))
                await vm.reconcileWalletPairs(activeAccountIDs: activeDigital)
                await vm.reconcileTransferPairs(accounts: accounts)
            }
        }
    }

    private var emptyStateCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(L("bank_notif_empty_title", "Nessuna bozza in attesa"))
                .font(DS.Typo.sectionTitle)
                .foregroundStyle(DS.ink)
            Text(L("bank_notif_empty_body", "Quando arriva una notifica dalla tua banca, apparirà qui come bozza pronta da confermare con un tocco."))
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)
            Button {
                showSetupGuide = true
            } label: {
                Text(L("bank_notif_open_guide_cta", "Configura con Comandi"))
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

    private var walletPairsExcludedBanner: some View {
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

    private func confirmAllSection(count: Int, excludedCount: Int) -> some View {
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

    private func confirmAllButton(count: Int) -> some View {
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

    /// §27.4 · Scheda unica «Stesso pagamento · Wallet e <banca>» (conforme al mockup 08-wallet-banca-tieni-uno).
    private func walletPairCard(
        pair: BankWalletPairMatch,
        wallet: BankDraftItem,
        bank: BankDraftItem,
        using rules: BankDraftAccounts
    ) -> some View {
        let bankAccount = pair.bankAccountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let inheritedTitle = pair.inheritsMerchantFromWallet ? wallet.displayName : bank.displayName
        let timeStr = Date(timeIntervalSince1970: TimeInterval(bank.eventAtEpochSeconds))
            .formatted(date: .omitted, time: .shortened)
        let walletVerified = rules.resolveAssociation(wallet).state == .verified || pair.autoVerifyWalletSuffix != nil

        return VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(alignment: .center) {
                Text(String.localizedStringWithFormat(
                    pair.kind == .exact
                        ? L("bank_wallet_pair_title", "Stesso pagamento · Wallet e %@")
                        : L("bank_wallet_pair_possible_title", "Possibile doppione · Wallet e %@"),
                    bank.sourceLabel
                ))
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.plannedText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(DS.plannedSoft, in: Capsule())
                Spacer()
                if pair.deviceCardQuestion != nil, let amt = bank.decimalAmount {
                    Text(amt.currencyFormatted)
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(DS.ink)
                } else {
                    Text(timeStr)
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                }
            }

            if pair.conflictOnBoth {
                HStack(alignment: .top, spacing: DS.Space.s) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(DS.danger)
                        .accessibilityHidden(true)
                    Text(L("bank_wallet_pair_conflict", "Conflitto: la carta Wallet e l'avviso banca puntano a conti diversi. Controlla entrambi."))
                        .font(DS.Typo.caption.weight(.medium))
                        .foregroundStyle(DS.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(DS.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("bank_wallet_pair_conflict_banner")

                HStack(spacing: DS.Space.s) {
                    Button(NSLocalizedString("Modifica", comment: "")) { editingDraft = bank }
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(DS.fog, in: Capsule())
                        .buttonStyle(.plain)
                    Button(L("bank_wallet_pair_separate", "Sono due pagamenti")) {
                        Task { await vm.separateWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(DS.fog, in: Capsule())
                    .buttonStyle(.plain)
                }
            } else if let q = pair.deviceCardQuestion {
                let accountName = bankAccount?.name ?? bank.sourceLabel
                Text("\(inheritedTitle) · \(timeStr) · \(wallet.sourceLabel) ••\(q.walletSuffix) + \(bank.sourceLabel) ••\(q.bankSuffix)")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: DS.Space.s) {
                    Text(String.localizedStringWithFormat(
                        L("bank_wallet_device_question", "Nel Wallet la carta ••%@ è la carta ••%@ di %@?"),
                        q.walletSuffix, q.bankSuffix, accountName
                    ))
                    .font(DS.Typo.secondary.weight(.medium))
                    .foregroundStyle(DS.ink)
                    .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: DS.Space.s) {
                        Button {
                            Task {
                                await vm.keepOneWalletPair(
                                    walletDraftId: wallet.id,
                                    bankDraftId: bank.id,
                                    verifyDeviceCard: (q.walletSourceId, q.walletSuffix, q.bankAccountId)
                                )
                            }
                        } label: {
                            Label(L("bank_wallet_device_yes_keep", "Sì, collega e tieni uno"), systemImage: "checkmark")
                                .font(DS.Typo.caption.weight(.semibold))
                                .foregroundStyle(DS.onAccent)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(DS.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("bank_wallet_device_yes")

                        Button {
                            Task { await vm.separateWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                        } label: {
                            Text(L("bank_wallet_device_no", "No"))
                                .font(DS.Typo.caption.weight(.semibold))
                                .foregroundStyle(DS.ink)
                                .padding(.horizontal, 16).padding(.vertical, 9)
                                .background(DS.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(DS.divider, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("bank_wallet_device_no")
                    }
                }
                .padding(DS.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(DS.planned, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )
            } else {
                // Scheda banca (resta questa · più dati)
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    HStack(alignment: .top, spacing: DS.Space.s) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(DS.accentSoft)
                            .frame(width: 38, height: 38)
                            .overlay(
                                Image(systemName: "building.columns")
                                    .scaledFont(size: 16, weight: .semibold)
                                    .foregroundStyle(DS.accent)
                                    .accessibilityHidden(true)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: DS.Space.xs) {
                                Text(inheritedTitle)
                                    .font(DS.Typo.rowName.weight(.semibold))
                                    .foregroundStyle(DS.ink)
                                    .lineLimit(2)
                                Spacer(minLength: DS.Space.xs)
                                if let amt = bank.decimalAmount {
                                    Text(amt.currencyFormatted)
                                        .font(DS.Typo.rowAmount)
                                        .foregroundStyle(DS.ink)
                                        .fixedSize()
                                }
                            }
                            HStack(spacing: 4) {
                                Text(bank.sourceLabel + (bank.last4.map { " · ••\($0)" } ?? ""))
                                    .font(DS.Typo.caption)
                                    .foregroundStyle(DS.smoke)
                                    .fixedSize(horizontal: true, vertical: false)
                                if let bankAccount {
                                    Image(systemName: "lock")
                                        .scaledFont(size: 10)
                                        .foregroundStyle(DS.smoke)
                                        .accessibilityHidden(true)
                                    Text(bankAccount.name)
                                        .font(DS.Typo.caption)
                                        .foregroundStyle(DS.smoke)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    HStack(spacing: DS.Space.s) {
                        Text(L("bank_wallet_pair_keep_badge", "Resta questa · più dati"))
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.accent)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(DS.accentSoft, in: Capsule())
                        if pair.inheritsMerchantFromWallet {
                            Text(L("bank_wallet_pair_merchant_inherited", "Esercente preso da Wallet"))
                                .font(DS.Typo.caption)
                                .foregroundStyle(DS.smoke)
                        }
                    }
                }
                .padding(DS.Space.m)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DS.accent, lineWidth: 1.2))

                // Scheda Wallet (segnata come doppione)
                HStack(alignment: .center, spacing: DS.Space.s) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(DS.divider)
                        .frame(width: 38, height: 38)
                        .overlay(
                            Image(systemName: "wallet.bifold")
                                .scaledFont(size: 16, weight: .semibold)
                                .foregroundStyle(DS.smoke)
                                .accessibilityHidden(true)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(wallet.sourceLabel + (wallet.last4.map { " · ••\($0)" } ?? ""))
                            .font(DS.Typo.secondary.weight(.semibold))
                            .foregroundStyle(DS.ink)
                        Text(walletVerified
                             ? L("bank_wallet_pair_dup_verified_subtitle", "Segnata come doppione · carta Wallet verificata")
                             : L("bank_wallet_pair_dup_subtitle", "Segnata come doppione"))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: DS.Space.xs)
                    if let amt = wallet.decimalAmount {
                        Text(amt.currencyFormatted)
                            .font(DS.Typo.secondary.monospacedDigit())
                            .foregroundStyle(DS.smoke)
                    }
                }
                .padding(DS.Space.m)
                .background(DS.fog.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: DS.Space.s) {
                    Button {
                        Task { await vm.keepOneWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                    } label: {
                        Label(L("bank_wallet_pair_keep_one", "Tieni uno solo"), systemImage: "checkmark")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(DS.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_wallet_pair_keep_one")

                    Button {
                        Task { await vm.separateWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                    } label: {
                        Text(L("bank_wallet_pair_separate", "Sono due pagamenti"))
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.ink)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(DS.fog, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_wallet_pair_separate")
                }
            }
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
        .accessibilityIdentifier("bank_wallet_pair_card")
    }

    private func draftCard(_ draft: BankDraftItem, using rules: BankDraftAccounts) -> some View {
        let association = rules.resolveAssociation(draft)
        let account = association.accountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let ownTransfer = suggestsOwnTransfer(draft, using: rules)
        let existing = existingMatches(for: draft, ownTransfer: ownTransfer)
        let recurring = ownTransfer ? nil : recurringMatch(for: draft, account: account)
        let refund = !ownTransfer && existing.isEmpty && association.inlineQuestion == nil && account != nil
            && currentProposal(for: draft)?.personIds.isEmpty == false ? refundCredit(for: draft, index: refundIndex) : nil
        let canQuickConfirm = draft.status == .pending && draft.transferReferenceHash == nil && draft.accountEvidence?.settlement != true && !ownTransfer && !draft.preauthSuspect && draft.foreignAmount(in: currencyCode) == nil &&
            draft.direction != .unknown &&
            (draft.decimalAmount ?? 0) > 0 &&
            account != nil &&
            association.inlineQuestion == nil &&
            draft.possibleDuplicateOfId == nil &&
            existing.isEmpty && recurring == nil && refund == nil

        return VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ownTransfer ? NSLocalizedString("Trasferimento", comment: "") : draft.displayName)
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.ink)
                    HStack(spacing: 6) {
                        Label(
                            directionLabel(draft.direction),
                            systemImage: draft.direction == .in ? "arrow.down.left" : (draft.direction == .out ? "arrow.up.right" : "questionmark.circle")
                        )
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(draft.direction == .in ? DS.accent : (draft.direction == .out ? DS.ink : DS.plannedText))
                        Text("· \(draft.sourceLabel)")
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                        if let l4 = draft.last4 {
                            Text("••\(l4)")
                                .font(DS.Typo.caption)
                                .foregroundStyle(DS.smoke)
                        }
                    }
                }
                Spacer()
                if let originalAmount = draft.foreignAmount(in: currencyCode) {
                    Text(originalAmount)
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(DS.plannedText)
                } else if let amt = draft.decimalAmount {
                    Text(amt.currencyFormatted)
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(draft.direction == .in ? DS.accent : DS.ink)
                } else {
                    Text(L("bank_notif_amount_missing", "Importo mancante"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.plannedText)
                }
            }

            if draft.awaitsSettlement == true {
                warningPill(L("bank_notif_awaits_settlement", "In attesa di contabilizzazione"))
            } else if draft.preauthSuspect {
                warningPill(L("bank_notif_preauth_warning", "Preautorizzazione: l'importo potrebbe non essere definitivo"))
            }
            if draft.amountUpdated == true {
                warningPill(L("bank_notif_amount_updated", "Importo aggiornato"))
            }
            if let fx = draft.foreignAmount(in: currencyCode) {
                warningPill(String(format: L("bank_notif_fx_notice", "%@: inserisci l'importo addebitato nella tua valuta"), fx))
            }
            if draft.isFromSms {
                warningPill(L("bank_notif_sms_notice", "Da SMS: verifica mittente e importo"))
            }
            if draft.possibleDuplicateOfId != nil {
                warningPill(L("bank_notif_possible_dup", "Possibile doppione di un'altra notifica"))
            }
            if !ownTransfer, let category = suggestedCategory(for: draft) {
                Text(String.localizedStringWithFormat(L("memory_category_proposal", "Categoria suggerita: %@"), category.name))
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
            if let recurring {
                existingMatchBanner(draft: draft, match: recurring, recurring: true)
            } else if draft.possibleDuplicateOfId == nil, let match = existing.first {
                existingMatchBanner(draft: draft, match: match)
            } else if let refund {
                Button(String.localizedStringWithFormat(L("memory_refund_proposal", "Rimborso di %@?"), refund.name)) {
                    refundDraft = draft
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.accent)
                .accessibilityIdentifier("memory_refund_proposal")
                Button(L("bank_notif_is_other", "È un altro")) {
                    Task { await vm.dismissExistingMatch(draft.id) }
                }
                .font(DS.Typo.caption)
            }
            if draft.possibleDuplicateOfId == nil, !ownTransfer, recurring == nil, refund == nil {
                let manualMatch = BankExistingTransactionMatcher.manualTransferMatch(
                    for: draft,
                    resolvedAccountId: association.accountId,
                    appCurrency: currencyCode,
                    in: recentTransactions,
                    accountRules: rules
                )
                if let manualMatch {
                    manualTransferMatchBanner(draft: draft, transfer: manualMatch)
                } else if existing.isEmpty,
                          let singleMatch = BankExistingTransactionMatcher.singleSideTransferMatch(
                              for: draft,
                              resolvedAccountId: association.accountId,
                              appCurrency: currencyCode,
                              in: recentTransactions,
                              splitIndex: splitIndex
                          ) {
                    singleSideTransferMatchBanner(draft: draft, match: singleMatch, resolvedAccount: account)
                } else if let hint = BankTransferPairing.singleDraftHint(
                    for: draft,
                    resolvedAccountId: association.accountId,
                    activeAccounts: accounts
                        .filter { !$0.isArchived && $0.accountType != .contanti }
                        .map { (id: $0.id, name: $0.name, isCreditCard: $0.accountType == .carta) },
                    learnedTransferPairs: vm.snapshot.memoryTransferPairs ?? []
                ) {
                    singleTransferHintBanner(draft: draft, hint: hint)
                }
            }

            if !ownTransfer {
                if association.state == .verified, let account {
                    Label(account.name, systemImage: "lock")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .accessibilityIdentifier("bank_draft_verified_summary")
                } else if association.state == .probable, let account {
                    if let question = association.inlineQuestion {
                        inlineCardQuestionBox(draft: draft, account: account, question: question)
                    } else {
                        probableAccountBadge(draft: draft, account: account, association: association)
                    }
                } else if association.state == .conflict {
                    warningPill(L("bank_accounts_conflict_hint", "Conflitto tra associazioni conto"))
                } else {
                    Text(L("bank_notif_select_account_hint", "Tocca Modifica per scegliere il conto."))
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                }
            }

            HStack(spacing: DS.Space.s) {
                if draft.possibleDuplicateOfId != nil {
                    Button(L("bank_notif_is_duplicate", "È lo stesso")) {
                        Task { await vm.dismissDraft(draft.id) }
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.fog, in: Capsule())

                    Button(L("bank_notif_is_separate", "Sono due spese")) {
                        Task { await vm.clearPossibleDuplicate(draft.id) }
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.onAccent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.accent, in: Capsule())
                } else {
                    if canQuickConfirm, let amt = draft.decimalAmount {
                        Button(L("bank_notif_confirm_cta", "Conferma")) {
                            Task {
                                _ = await BankDraftConfirmationService.confirmDraft(
                                    draft,
                                    name: draft.displayName,
                                    amount: amt,
                                    direction: draft.direction,
                                    categoryName: draftWithCurrentCategory(draft).suggestedCategory ?? "Altro",
                                    date: Date(timeIntervalSince1970: TimeInterval(draft.eventAtEpochSeconds)),
                                    account: account,
                                    requiresVerifiedAccount: association.state == .verified,
                                    rememberAccount: false,
                                    rememberMerchant: false,
                                    categories: categories,
                                    context: context
                                )
                            }
                        }
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(DS.accent, in: Capsule())
                        .buttonStyle(.plain)
                    }

                    Button(NSLocalizedString("Modifica", comment: "")) {
                        editingDraft = draft
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.fog, in: Capsule())
                    .buttonStyle(.plain)

                    Button(L("bank_notif_dismiss_cta", "Scarta")) {
                        pendingDelete = .bankDraft(
                            merchant: draft.displayName,
                            amountText: draft.decimalAmount?.currencyFormatted
                        ) {
                            Task { await vm.dismissDraft(draft.id) }
                        }
                    }
                    .font(DS.Typo.caption.weight(.medium))
                    .foregroundStyle(DS.smoke)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
    }

    /// §27.2.3 / A05 · Box ambra tratteggiato con domanda in linea «La carta ••2813 è di Conto Fineco?» (mockup 04).
    private func inlineCardQuestionBox(
        draft: BankDraftItem,
        account: Account,
        question: BankInlineCardQuestion
    ) -> some View {
        let questionText: String = {
            if question.identifier.kind == .alias {
                return String.localizedStringWithFormat(
                    L("bank_notif_inline_alias_question", "La carta %@ è di %@?"),
                    question.identifier.suffix, account.name
                )
            }
            return String.localizedStringWithFormat(
                L("bank_notif_inline_card_question", "La carta ••%@ è di %@?"),
                question.identifier.suffix, account.name
            )
        }()
        return VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack {
                Label(account.name, systemImage: "lock.open")
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.ink)
                Spacer()
                Text(L("bank_notif_probable_badge", "Probabile"))
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.plannedText)
            }
            Text(questionText)
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Space.s) {
                Button {
                    Task {
                        _ = await vm.verifyIdentifierLink(
                            sourceId: draft.sourceId,
                            kind: question.identifier.kind,
                            suffix: question.identifier.suffix,
                            accountId: question.accountId
                        )
                    }
                } label: {
                    Label(L("bank_notif_inline_yes_remember", "Sì, ricorda"), systemImage: "checkmark")
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(DS.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_inline_question_yes")

                Button {
                    editingDraft = draft
                } label: {
                    Text(L("bank_notif_inline_change_account", "Cambia conto"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(DS.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(DS.divider, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_inline_question_change")
            }
        }
        .padding(DS.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(DS.planned, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
        .accessibilityIdentifier("bank_inline_question_box")
    }

    private func probableAccountBadge(
        draft: BankDraftItem,
        account: Account,
        association: BankAccountAssociation
    ) -> some View {
        let badgeSuffix: String = {
            if association.reason == .uniqueAccountForSource && !association.consolidated {
                let shown = min(association.confirmationsCount, BankAccountAssociationResolver.consolidatedMinConfirmations)
                return String.localizedStringWithFormat(
                    L("bank_notif_probable_progress", "Probabile (%lld/3)"),
                    Int64(shown)
                )
            }
            return L("bank_notif_probable_badge", "Probabile")
        }()
        let reasonCaption: String? = {
            switch association.reason {
            case .uniqueAccountForSource:
                return String.localizedStringWithFormat(
                    L("bank_notif_probable_unique_source", "Unico conto collegato a %@"),
                    draft.sourceLabel
                )
            case .assumedWalletCard:
                return L("bank_notif_probable_wallet_assumed", "Carta Wallet presunta")
            case .observedIdentifier:
                return L("bank_notif_probable_observed", "Osservato in precedenza")
            default:
                return nil
            }
        }()
        return VStack(alignment: .leading, spacing: 4) {
            Label("\(account.name) · \(badgeSuffix)", systemImage: "lock.open")
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.plannedText)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityIdentifier("bank_draft_probable_badge")
            if let reasonCaption {
                Text(reasonCaption)
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
        }
    }

    /// Badge «Forse l'hai già registrato» con le azioni «È questo» / «È un altro» (anti-doppioni S-83).
    private func existingMatchBanner(draft: BankDraftItem, match: Transaction, recurring: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            warningPill(recurring
                ? String.localizedStringWithFormat(L("memory_recurring_proposal", "È la rata di %@?"), match.name)
                : L("bank_notif_maybe_registered", "Forse l'hai già registrato"))
            Text("\(match.name) · \(match.amount.currencyFormatted) · \(match.date.dayMonthFormatted)")
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .lineLimit(2)
            HStack(spacing: DS.Space.s) {
                Button(L("bank_notif_is_this", "È questo")) {
                    Task { await vm.linkToExistingTransaction(draftId: draft.id, transactionId: match.id.uuidString) }
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(DS.fog, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_btn_existing_is_this")

                Button(L("bank_notif_is_other", "È un altro")) {
                    Task { await vm.dismissExistingMatch(draft.id) }
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.onAccent)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(DS.accent, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_btn_existing_is_other")
            }
        }
    }

    // MARK: - Strato 4 · Schede trasferimenti (§28.4-28.6, mockup 06 & 07)

    private func conversionUndoBanner(token: BankTransferConversionUndoToken) -> some View {
        HStack(spacing: DS.Space.s) {
            Image(systemName: "arrow.left.arrow.right.circle.fill")
                .foregroundStyle(DS.transfer)
                .accessibilityHidden(true)
            Text(L("bank_notif_transfer_converted_toast", "Trasformato in trasferimento"))
                .font(DS.Typo.secondary.weight(.semibold))
                .foregroundStyle(DS.ink)
            Spacer()
            Button(NSLocalizedString("Annulla", comment: "")) {
                Task {
                    let ok = await BankDraftConfirmationService.undoTransferConversion(token, context: context, viewModel: vm)
                    if ok {
                        lastConversionUndo = nil
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                }
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(DS.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(DS.transfer, lineWidth: 1))
            .buttonStyle(.plain)
            .accessibilityIdentifier("bank_transfer_undo_conversion")
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DS.transfer, lineWidth: 1.2))
        .accessibilityIdentifier("bank_transfer_undo_banner")
    }

    private func pairReasonCaption(pair: BankTransferPair, debit: BankDraftItem, credit: BankDraftItem) -> String {
        let minutes = abs(credit.eventAtEpochSeconds - debit.eventAtEpochSeconds) / 60
        let timePart = minutes < 60
            ? "\(minutes) min"
            : "\(minutes / 60) h"
        switch pair.reason {
        case .sameReference:
            return L("bank_notif_transfer_reason_ref", "Stesso riferimento operazione")
        case .selfCounterparty:
            if let detail = pair.reasonDetail, !detail.isEmpty {
                return String.localizedStringWithFormat(
                    L("bank_notif_transfer_reason_self_named", "Intestatario «%@» · %@"),
                    detail, timePart
                )
            }
            return L("bank_notif_transfer_reason_self", "Stesso intestatario")
        case .institutionMatch:
            let inst = pair.reasonDetail ?? credit.sourceLabel
            return String.localizedStringWithFormat(
                L("bank_notif_transfer_reason_institution", "Beneficiario «%@» · %@"),
                inst, timePart
            )
        case .counterpartyIdentifier:
            return L("bank_notif_transfer_reason_iban", "IBAN del tuo conto verificato")
        case .learnedPair:
            return L("bank_notif_transfer_reason_learned", "Coppia di conti già usata")
        case .approxWithFee:
            return L("bank_notif_transfer_reason_fee", "Importo con commissione dichiarata")
        case .userPromoted:
            return L("bank_notif_transfer_reason_user", "Abbinato da te")
        case .amountAndTime:
            return String.localizedStringWithFormat(
                L("bank_notif_transfer_reason_amount_time", "Stesso importo · %@"),
                timePart
            )
        }
    }

    /// §28.4 T1 · Una sola bozza fusa «Trasferimento tra i tuoi conti» (mockup 06).
    private func fusedTransferPairCard(
        pair: BankTransferPair,
        debit: BankDraftItem,
        credit: BankDraftItem,
        using rules: BankDraftAccounts
    ) -> some View {
        let debitAssoc = rules.resolveAssociation(debit)
        let creditAssoc = rules.resolveAssociation(credit)
        let debitAccount = debitAssoc.accountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let creditAccount = creditAssoc.accountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let hasFee = (pair.feeCents ?? 0) > 0
        let feeDecimal = pair.feeCents.map { Decimal($0) / Decimal(100) }
        let transferDecimal = hasFee ? (credit.decimalAmount ?? debit.decimalAmount) : (debit.decimalAmount ?? credit.decimalAmount)
        let recordFee = Binding<Bool>(
            get: { pairFeeToggles[pair.id] ?? true },
            set: { pairFeeToggles[pair.id] = $0 }
        )
        let canConfirmDirectly: Bool = {
            guard let from = debitAccount, let to = creditAccount, from.id != to.id,
                  let amt = transferDecimal, amt > 0 else { return false }
            return debit.foreignAmount(in: currencyCode) == nil && credit.foreignAmount(in: currencyCode) == nil
        }()

        return VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(alignment: .center) {
                Label(L("bank_notif_transfer_pair_badge", "2 avvisi abbinati"), systemImage: "arrow.left.arrow.right")
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.transfer)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(DS.transfer.opacity(0.12), in: Capsule())
                Spacer()
                if let amt = transferDecimal {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(amt.currencyFormatted)
                            .font(DS.Typo.rowAmount)
                            .foregroundStyle(DS.transfer)
                        if hasFee, let feeDecimal {
                            Text(String.localizedStringWithFormat(
                                L("bank_notif_transfer_fee_pill", "+%@ comm."),
                                feeDecimal.currencyFormatted
                            ))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L("bank_notif_transfer_pair_title", "Trasferimento tra i tuoi conti"))
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.ink)
                Text(pairReasonCaption(pair: pair, debit: debit, credit: credit))
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }

            // Rotta Da -> A (nessuna preselezione fuori da §27.2)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(L("bank_notif_transfer_from_short", "Da"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                    Text(debitAccount?.name ?? L("bank_notif_transfer_choose_account", "Scegli conto"))
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(debitAccount != nil ? DS.ink : DS.plannedText)
                    Image(systemName: debitAssoc.state == .verified ? "lock" : "lock.open")
                        .scaledFont(size: 11)
                        .foregroundStyle(debitAssoc.state == .verified ? DS.accent : DS.plannedText)
                        .accessibilityHidden(true)
                }
                HStack(spacing: 6) {
                    Text(L("bank_notif_transfer_to_short", "A"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                    Text(creditAccount?.name ?? L("bank_notif_transfer_choose_account", "Scegli conto"))
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(creditAccount != nil ? DS.ink : DS.plannedText)
                    Image(systemName: creditAssoc.state == .verified ? "lock" : "lock.open")
                        .scaledFont(size: 11)
                        .foregroundStyle(creditAssoc.state == .verified ? DS.accent : DS.plannedText)
                        .accessibilityHidden(true)
                }
            }
            .padding(DS.Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.fog.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Riepilogo compatto dei 2 avvisi
            VStack(alignment: .leading, spacing: 3) {
                Text("↑ \(debit.sourceLabel) · \(debit.decimalAmount?.currencyFormatted ?? "—")")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                Text("↓ \(credit.sourceLabel) · \(credit.decimalAmount?.currencyFormatted ?? "—")")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }

            if hasFee, let feeDecimal {
                Toggle(isOn: recordFee) {
                    Text(String.localizedStringWithFormat(
                        L("bank_notif_transfer_record_fee_toggle", "Registra %@ come commissione"),
                        feeDecimal.currencyFormatted
                    ))
                    .font(DS.Typo.caption.weight(.medium))
                    .foregroundStyle(DS.ink)
                }
                .tint(DS.transfer)
                .accessibilityIdentifier("bank_transfer_fee_toggle")
            }

            HStack(spacing: DS.Space.s) {
                if canConfirmDirectly, let from = debitAccount, let to = creditAccount, let amt = transferDecimal {
                    Button {
                        Task {
                            let ok = await BankDraftConfirmationService.confirmTransferPair(
                                pair,
                                debit: from,
                                credit: to,
                                transferAmount: amt,
                                date: Date(timeIntervalSince1970: TimeInterval(debit.eventAtEpochSeconds)),
                                recordFeeAsExpense: pairFeeToggles[pair.id] ?? true,
                                categories: categories,
                                currency: currencyCode,
                                context: context,
                                viewModel: vm
                            )
                            if ok {
                                await vm.reconcileTransferPairs(accounts: accounts)
                            }
                        }
                    } label: {
                        Label(L("bank_notif_confirm_cta", "Conferma"), systemImage: "checkmark")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.onAccent)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(DS.transfer, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_transfer_pair_confirm")
                }

                Button(NSLocalizedString("Modifica", comment: "")) {
                    editingTransferPair = pair
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(DS.fog, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_pair_edit")

                Button(L("bank_notif_transfer_separate", "Separa")) {
                    Task {
                        await vm.rejectTransferPair(pairId: pair.id)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                }
                .font(DS.Typo.caption.weight(.medium))
                .foregroundStyle(DS.smoke)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_pair_separate")
            }
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.transfer, lineWidth: 1.4))
        .accessibilityIdentifier("bank_transfer_pair_fused_card")
    }

    /// §28.4 T2 · Cornice tratteggiata che collega due bozze separate (mockup 07).
    private func suggestedTransferPairFrame(
        pair: BankTransferPair,
        debit: BankDraftItem,
        credit: BankDraftItem,
        using rules: BankDraftAccounts
    ) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(spacing: DS.Space.xs) {
                Image(systemName: "arrow.left.arrow.right")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(DS.transfer)
                    .accessibilityHidden(true)
                Text(L("bank_notif_transfer_suggested_banner", "Sembra un trasferimento tra i tuoi conti"))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.transfer)
            }
            if let fee = pair.feeCents, fee > 0 {
                let feeDec = Decimal(fee) / Decimal(100)
                Text(String.localizedStringWithFormat(
                    L("bank_notif_transfer_suggested_fee_note", "Importi diversi per %@ di commissione dichiarata."),
                    feeDec.currencyFormatted
                ))
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
            }

            HStack(spacing: DS.Space.s) {
                Button {
                    Task {
                        await vm.promoteTransferPair(pairId: pair.id)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                } label: {
                    Text(L("bank_notif_transfer_yes_cta", "Sì, è un trasferimento"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(DS.transfer, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_suggested_yes")

                Button {
                    Task {
                        await vm.rejectTransferPair(pairId: pair.id)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                } label: {
                    Text(L("bank_notif_transfer_no_cta", "No, sono due movimenti"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(DS.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(DS.divider, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_suggested_no")
            }

            draftCard(debit, using: rules)
            draftCard(credit, using: rules)
        }
        .padding(DS.Space.m)
        .background(DS.transfer.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(DS.transfer, style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
        )
        .accessibilityIdentifier("bank_transfer_pair_suggested_frame")
    }

    /// §28.2.6 (T05) · Più candidati compatibili -> lista «Quale di questi?» senza fusione automatica.
    private func ambiguousTransferChoiceCard(anchor: BankDraftItem, candidates: [BankDraftItem]) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Label(L("bank_notif_transfer_which_title", "Possibile trasferimento · Quale di questi?"), systemImage: "arrow.left.arrow.right")
                .font(DS.Typo.secondary.weight(.semibold))
                .foregroundStyle(DS.transfer)
            Text("\(anchor.sourceLabel) · \(anchor.decimalAmount?.currencyFormatted ?? "—")")
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
            ForEach(candidates) { candidate in
                Button {
                    let debitId = anchor.direction == .out ? anchor.id : candidate.id
                    let creditId = anchor.direction == .out ? candidate.id : anchor.id
                    Task {
                        await vm.promoteDraftsAsTransferPair(debitDraftId: debitId, creditDraftId: creditId)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                } label: {
                    HStack {
                        Text("\(candidate.sourceLabel) · \(candidate.displayName)")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.ink)
                        Spacer()
                        Text(Date(timeIntervalSince1970: TimeInterval(candidate.eventAtEpochSeconds)).formatted(date: .omitted, time: .shortened))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                    }
                    .padding(DS.Space.s)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(DS.Space.m)
        .background(DS.transfer.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(DS.transfer, style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
        )
        .accessibilityIdentifier("bank_transfer_ambiguous_card")
    }

    /// §28.6 (T10 / T11) · Primo lato già registrato come spesa/entrata E.
    private func singleSideTransferMatchBanner(
        draft: BankDraftItem,
        match: BankExistingSingleSideTransferMatch,
        resolvedAccount: Account?
    ) -> some View {
        let tx = match.transaction
        return VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(String.localizedStringWithFormat(
                L("bank_notif_transfer_maybe_of_existing", "Forse è il trasferimento di %@ del %@"),
                tx.name, tx.date.dayMonthFormatted
            ))
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)

            HStack(spacing: DS.Space.s) {
                if match.canConvert, let txAccount = tx.account, let localAccount = resolvedAccount, txAccount.id != localAccount.id {
                    let debitAcc = draft.direction == .in ? txAccount : localAccount
                    let creditAcc = draft.direction == .in ? localAccount : txAccount
                    Button {
                        Task {
                            if let token = await BankDraftConfirmationService.convertSingleSideToTransfer(
                                draft,
                                existingTransaction: tx,
                                debit: debitAcc,
                                credit: creditAcc,
                                splitIndex: splitIndex,
                                context: context,
                                viewModel: vm
                            ) {
                                lastConversionUndo = token
                                await vm.reconcileTransferPairs(accounts: accounts)
                            }
                        }
                    } label: {
                        Text(L("bank_notif_transfer_convert_cta", "Trasforma in trasferimento"))
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.onAccent)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(DS.transfer, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_transfer_convert_cta")
                } else {
                    Button {
                        Task { await vm.linkToExistingTransaction(draftId: draft.id, transactionId: tx.id.uuidString) }
                    } label: {
                        Text(String.localizedStringWithFormat(
                            L("bank_notif_transfer_link_existing_cta", "Collega a %@"),
                            tx.name
                        ))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(DS.fog, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_transfer_link_existing_cta")
                }
            }
        }
        .padding(DS.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.transfer.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// §28.6 (T12) · Trasferimento manuale già registrato A -> B.
    private func manualTransferMatchBanner(draft: BankDraftItem, transfer: TransferPresentation) -> some View {
        let fromName = transfer.debit?.account?.name ?? "—"
        let toName = transfer.credit?.account?.name ?? "—"
        return VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(String.localizedStringWithFormat(
                L("bank_notif_transfer_manual_match", "Trasferimento già registrato: %@ → %@"),
                fromName, toName
            ))
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)
            Button {
                Task {
                    let ok = await BankDraftConfirmationService.linkNoticeToExistingTransfer(
                        draft,
                        transfer: transfer,
                        context: context,
                        viewModel: vm
                    )
                    if ok {
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                }
            } label: {
                Text(L("bank_notif_transfer_link_notice_cta", "Collega avviso"))
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.onAccent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.transfer, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("bank_transfer_link_manual_cta")
        }
        .padding(DS.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.transfer.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// §28.6 (T16 / T25) · Suggerimento trasferimento su singolo avviso.
    private func singleTransferHintBanner(draft: BankDraftItem, hint: BankSingleTransferHint) -> some View {
        let targetId: UUID
        let message: String
        switch hint {
        case .learnedPair(_, let creditId, _):
            targetId = creditId
            let targetName = accounts.first(where: { $0.id == creditId })?.name ?? "—"
            message = String.localizedStringWithFormat(
                L("bank_notif_transfer_last_time_hint", "L'ultima volta era un trasferimento verso %@"),
                targetName
            )
        case .cardSettlement(let cardId):
            targetId = cardId
            let cardName = accounts.first(where: { $0.id == cardId })?.name ?? "—"
            message = String.localizedStringWithFormat(
                L("bank_notif_transfer_card_settlement_hint", "Sembra il regolamento di %@"),
                cardName
            )
        }
        return HStack(spacing: DS.Space.s) {
            Text(message)
                .font(DS.Typo.caption.weight(.medium))
                .foregroundStyle(DS.transfer)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DS.Space.xs)
            Button(L("bank_notif_transfer_open_mode_cta", "Trasferimento")) {
                editingDraftPrefilledTransferTarget = targetId
                editingDraft = draft
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(DS.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(DS.transfer, lineWidth: 1))
            .buttonStyle(.plain)
            .accessibilityIdentifier("bank_transfer_hint_open")
        }
        .padding(DS.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.transfer.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func warningPill(_ text: String) -> some View {
        Text(text)
            .font(DS.Typo.caption.weight(.medium))
            .foregroundStyle(DS.plannedText)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var teachSection: some View {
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

    private var demoSimulateCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(L("bank_notif_sim_title", "Simulatore locale (Debug / Demo)"))
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.smoke)
            Button {
                Task {
                    await vm.setEnabled(true)
                    await vm.injectDemoNotification(
                        title: "Pagamento carta",
                        body: "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM"
                    )
                }
            } label: {
                Text(L("bank_notif_sim_btn", "Simula notifica UniCredit (4,50 €)"))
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

    private func resolvedAccount(for draft: BankDraftItem, using rules: BankDraftAccounts) -> Account? {
        guard let id = rules.resolve(draft).accountID else { return nil }
        return accounts.first { $0.id == id }
    }

    private func confirmAllReady() async {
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

    private func directionLabel(_ d: BankMovementDirection) -> String {
        switch d {
        case .in: return NSLocalizedString("Entrata", comment: "")
        case .out: return NSLocalizedString("Uscita", comment: "")
        case .unknown: return L("bank_notif_direction_unknown", "Entrata o uscita?")
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// Editor bozza bancaria con supporto S-83n (ricorda nome + categoria per esercente).
struct BankDraftEditorSheet: View {
    let draft: BankDraftItem
    let accounts: [Account]
    let categories: [Category]
    let currencyCode: String
    let recordedTransfer: TransferPresentation?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name: String
    @State private var amountText: String
    @State private var direction: BankMovementDirection
    @State private var selectedAccountID: UUID?
    @State private var selectedCategory: String
    @State private var date: Date
    @State private var ownTransfer: Bool
    @State private var transferNeedsReview = false
    @State private var showAccountDirectory = false
    @State private var debitID: UUID?
    @State private var creditID: UUID?
    @State private var rememberAccount = true
    @State private var linkAccountToSource = true
    @State private var showAllOtherAccounts = false
    @State private var rememberMerchant = true

    private var accountRules: BankDraftAccounts { BankDraftAccounts(accounts: accounts, snapshot: BankInboxViewModel.shared.snapshot) }
    private var local: BankAccountDirectory.Resolution { accountRules.resolve(draft) }
    private var localAssociation: BankAccountAssociation { accountRules.resolveAssociation(draft) }
    private var endpoints: BankDraftAccounts.TransferEndpoints {
        accountRules.transferEndpoints(draft)
    }
    private var recordedDebit: Transaction? { recordedTransfer?.debit }
    private var canLinkToRecorded: Bool {
        guard let debit = recordedTransfer?.debit?.account?.id, let credit = recordedTransfer?.credit?.account?.id else { return false }
        return accountRules.permitsLinking(draft, debit: debit, credit: credit, requiresVerifiedEvidence: false)
    }
    private var needsAmountReview: Bool {
        guard let recordedDebit else { return false }
        return draft.foreignAmount(in: currencyCode) != nil || draft.decimalAmount != recordedDebit.amount
    }
    private var activeAccounts: [Account] { accounts.filter { !$0.isArchived } }
    private var activeDigitalAccounts: [Account] { activeAccounts.filter { $0.accountType != .contanti } }
    private var scopeAccountIDs: Set<UUID> { accountRules.scopeAccountIDs(for: draft.sourceId) }
    private var scopedOrderedAccounts: [Account] {
        let byId = Dictionary(activeDigitalAccounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = localAssociation.candidates.compactMap { byId[$0] }
        let rest = activeDigitalAccounts.filter { acc in !ordered.contains(where: { $0.id == acc.id }) }
        return showAllOtherAccounts || localAssociation.scopeEmpty ? ordered + rest : ordered
    }
    private var hasOtherUnlinkedAccounts: Bool {
        !localAssociation.scopeEmpty && activeDigitalAccounts.contains { !scopeAccountIDs.contains($0.id) }
    }
    private var selectedAccountOutsideScope: Bool {
        guard let id = accountID else { return false }
        return activeDigitalAccounts.contains(where: { $0.id == id }) && !scopeAccountIDs.contains(id)
    }
    private var accountID: UUID? {
        if localAssociation.locked, let id = localAssociation.accountId { return id }
        return selectedAccountID
    }
    private var fromID: UUID? { recordedTransfer?.debit?.account?.id ?? endpoints.debit.accountID ?? debitID }
    private var toID: UUID? { recordedTransfer?.credit?.account?.id ?? endpoints.credit.accountID ?? creditID }

    init(draft: BankDraftItem, accounts: [Account], categories: [Category], currencyCode: String,
         suggestsTransfer: Bool = false, recordedTransfer: TransferPresentation? = nil,
         prefilledCreditAccountId: UUID? = nil) {
        self.draft = draft
        self.accounts = accounts
        self.categories = categories
        self.currencyCode = currencyCode
        self.recordedTransfer = recordedTransfer
        _name = State(initialValue: draft.displayName)
        if let recordedDebit = recordedTransfer?.debit {
            let needsReview = draft.foreignAmount(in: currencyCode) != nil || draft.decimalAmount != recordedDebit.amount
            _amountText = State(initialValue: needsReview ? "" : "\(recordedDebit.amount)")
        } else if let cents = draft.amountCents, draft.foreignAmount(in: currencyCode) == nil {
            let dec = Decimal(cents) / Decimal(100)
            _amountText = State(initialValue: "\(dec)")
        } else {
            _amountText = State(initialValue: "")
        }
        _direction = State(initialValue: draft.direction)
        // Regola d'oro §27.2: precompila SOLO se verified o probable; nel dubbio (choose/conflict) resta nil.
        let initialAssoc = BankDraftAccounts(accounts: accounts, snapshot: BankInboxViewModel.shared.snapshot)
            .resolveAssociation(draft)
        _selectedAccountID = State(initialValue: initialAssoc.state == .probable ? initialAssoc.accountId : nil)
        _ownTransfer = State(initialValue: recordedTransfer != nil || suggestsTransfer || prefilledCreditAccountId != nil)
        _debitID = State(initialValue: prefilledCreditAccountId != nil && draft.direction == .out ? initialAssoc.accountId : nil)
        _creditID = State(initialValue: prefilledCreditAccountId)
        _selectedCategory = State(initialValue: draft.suggestedCategory ?? "Altro")
        _date = State(initialValue: Date(timeIntervalSince1970: TimeInterval(draft.eventAtEpochSeconds)))
    }

    private var parsedDecimal: Decimal? {
        let normalized = amountText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard normalized.range(of: #"^[0-9]+(?:\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let d = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), d > 0 else {
            return nil
        }
        return d
    }

    var body: some View {
        NavigationStack {
            Form {
                if !ownTransfer, let orig = draft.cleanedMerchant, !orig.isEmpty {
                    Section {
                        LabeledContent(L("bank_notif_original_merchant", "Esercente originale"), value: orig)
                    }
                }
                Section {
                    if draft.awaitsSettlement == true {
                        Text(L("bank_notif_awaits_settlement", "In attesa di contabilizzazione"))
                    }
                    if transferNeedsReview {
                        Text(ownTransfer ? L("bank_notif_transfer_review", "Giroconto non salvato. Controlla i conti e le notifiche collegate.")
                             : L("bank_accounts_confirm_review", "Ricontrolla i dati della bozza e il conto."))
                            .foregroundStyle(DS.negative)
                    }
                    if draft.accountEvidence?.settlement == true {
                        Text("bank_accounts_settlement_check").foregroundStyle(DS.plannedText)
                    }
                    if let fx = draft.foreignAmount(in: currencyCode) {
                        Text(String(format: L("bank_notif_fx_notice", "%@: inserisci l'importo addebitato nella tua valuta"), fx))
                    }
                    if recordedTransfer != nil {
                        Text(L("bank_notif_transfer_already_recorded", "Giroconto già registrato"))
                    } else {
                        Toggle(NSLocalizedString("Trasferimento tra conti", comment: ""), isOn: $ownTransfer)
                            .accessibilityIdentifier("bank_draft_own_transfer")
                    }
                    if !ownTransfer {
                        TextField(NSLocalizedString("Nome", comment: ""), text: $name)
                    }
                    if let recordedDebit {
                        LabeledContent(
                            L("bank_notif_transfer_recorded_amount", "Importo registrato"), value: recordedDebit.amount.currencyFormatted
                        )
                        if needsAmountReview {
                            Text("bank_notif_transfer_amount_review").foregroundStyle(DS.plannedText)
                            TextField("bank_notif_transfer_amount_to_confirm", text: $amountText)
                                .keyboardType(.decimalPad)
                        }
                    } else {
                        TextField(NSLocalizedString("Importo", comment: ""), text: $amountText)
                            .keyboardType(.decimalPad)
                    }
                    if !ownTransfer {
                        Picker(NSLocalizedString("Tipo", comment: ""), selection: $direction) {
                            Text("—").tag(BankMovementDirection.unknown)
                            Text(NSLocalizedString("Uscita", comment: "")).tag(BankMovementDirection.out)
                            Text(NSLocalizedString("Entrata", comment: "")).tag(BankMovementDirection.in)
                        }
                        .pickerStyle(.segmented)
                    }
                    if let recordedDebit {
                        LabeledContent(NSLocalizedString("Data", comment: "")) {
                            Text(recordedDebit.date, format: .dateTime.day().month().year().hour().minute())
                        }
                    } else {
                        DatePicker(NSLocalizedString("Data", comment: ""), selection: $date, displayedComponents: [.date, .hourAndMinute])
                    }
                }
                if ownTransfer {
                    Section {
                        if let recordedTransfer {
                            LabeledContent(NSLocalizedString("Trasferimento", comment: ""), value: recordedTransfer.route)
                            if !canLinkToRecorded {
                                if draft.accountEvidence?.ambiguous == true {
                                    Text("bank_accounts_confirm_review").font(DS.Typo.caption).foregroundStyle(DS.plannedText)
                                } else {
                                    associationHelp([], requiresRuleChange: true)
                                }
                            }
                        } else {
                            accountField("Da", resolution: endpoints.debit, selection: $debitID,
                                         identifier: "bank_draft_transfer_from")
                            accountField("A", resolution: endpoints.credit, selection: $creditID,
                                         identifier: "bank_draft_transfer_to")
                            associationHelp([endpoints.debit, endpoints.credit], requiresRuleChange: endpoints.contradictsVerifiedRoute)
                            if let evidence = draft.accountEvidence, !evidence.ambiguous, !evidence.settlement,
                               [evidence.debit, evidence.credit, evidence.local].contains(where: { $0.count == 1 }) {
                                Toggle("bank_accounts_remember_candidate", isOn: $rememberAccount)
                            }
                        }
                    }
                } else {
                    Section {
                        singleAccountField()
                        if hasOtherUnlinkedAccounts && !showAllOtherAccounts && !localAssociation.locked {
                            Button(L("bank_notif_other_account", "Un altro conto…")) {
                                showAllOtherAccounts = true
                            }
                            .tint(DS.accent)
                            .accessibilityIdentifier("bank_draft_other_account")
                        }
                        associationHelp([local])
                        if !localAssociation.locked,
                           let firstId = localAssociation.unknownIdentifiers.first ?? draft.accountEvidence?.local.first,
                           draft.accountEvidence?.ambiguous != true, draft.accountEvidence?.settlement != true {
                            let label: String = firstId.kind == .alias
                                ? String.localizedStringWithFormat(L("bank_notif_remember_alias", "Ricorda %@ per questo conto"), firstId.suffix)
                                : String.localizedStringWithFormat(L("bank_notif_remember_card_suffix", "Ricorda ••%@ per questo conto"), firstId.suffix)
                            Toggle(label, isOn: $rememberAccount)
                                .accessibilityIdentifier("bank_draft_remember_identifier")
                        }
                        if !localAssociation.locked && BankAccountDirectory.isConcreteSource(draft.sourceId) &&
                           (localAssociation.scopeEmpty || selectedAccountOutsideScope) {
                            Toggle(
                                String.localizedStringWithFormat(
                                    L("bank_notif_link_account_to_source", "Collega questo conto a %@"),
                                    draft.sourceLabel
                                ),
                                isOn: $linkAccountToSource
                            )
                            .accessibilityIdentifier("bank_draft_link_to_source")
                        }
                        Picker(NSLocalizedString("Categoria", comment: ""), selection: $selectedCategory) {
                            ForEach(categories.map(\.name), id: \.self) { cat in
                                Text(cat).tag(cat)
                            }
                        }
                        if draft.cleanedMerchant != nil {
                            Toggle(L("bank_notif_remember_merchant", "Ricorda nome e categoria per questo esercente"), isOn: $rememberMerchant)
                        }
                    }
                }
            }
            .sheet(isPresented: $showAccountDirectory) {
                BankAccountCatalogSheet(initialAccountID: ownTransfer ? (fromID ?? toID) : accountID)
            }
            .navigationTitle(L("bank_notif_edit_title", "Modifica bozza"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Annulla", comment: "")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(recordedTransfer == nil
                           ? L("bank_notif_confirm_cta", "Conferma")
                           : L("bank_notif_transfer_link", "Collega avviso")) {
                        guard let dec = confirmationAmount else { return }
                        if ownTransfer {
                            guard let debit = activeAccounts.first(where: { $0.id == fromID }),
                                  let credit = activeAccounts.first(where: { $0.id == toID }) else { return }
                            Task {
                                let ok = await BankDraftConfirmationService.confirmOwnTransfer(
                                    draft, amount: dec, date: date, debit: debit, credit: credit,
                                    currency: currencyCode, rememberAccounts: rememberAccount, context: context
                                )
                                if ok { dismiss() } else { transferNeedsReview = true }
                            }
                            return
                        }
                        guard let acc = activeAccounts.first(where: { $0.id == accountID }) else { return }
                        let hasUnknownIdentifier = !localAssociation.locked &&
                            !(localAssociation.unknownIdentifiers.isEmpty && (draft.accountEvidence?.local.isEmpty ?? true))
                        let shouldLinkScope = !localAssociation.locked && BankAccountDirectory.isConcreteSource(draft.sourceId) &&
                            (localAssociation.scopeEmpty || selectedAccountOutsideScope) && linkAccountToSource
                        Task {
                            let tx = await BankDraftConfirmationService.confirmDraft(
                                draft,
                                name: name,
                                amount: dec,
                                direction: direction,
                                categoryName: selectedCategory,
                                date: date,
                                account: acc,
                                enteredCurrency: currencyCode,
                                verifyIdentifierOnConfirm: hasUnknownIdentifier && rememberAccount,
                                linkAccountToSource: shouldLinkScope,
                                rememberAccount: rememberAccount,
                                rememberMerchant: rememberMerchant,
                                categories: categories,
                                context: context
                            )
                            if tx != nil { dismiss() } else { transferNeedsReview = true }
                        }
                    }
                    .disabled(draft.awaitsSettlement == true || draft.possibleDuplicateOfId != nil || confirmationAmount == nil ||
                              (ownTransfer ? fromID == nil || toID == nil || fromID == toID ||
                                           (recordedTransfer == nil ? endpoints.contradictsVerifiedRoute : !canLinkToRecorded)
                                           : accountID == nil || direction == .unknown))
                    .accessibilityIdentifier("bank_draft_confirm")
                }
            }
        }
    }

    @ViewBuilder
    private func singleAccountField() -> some View {
        let title = NSLocalizedString("Conto", comment: "")
        if localAssociation.locked, let id = localAssociation.accountId, let account = activeAccounts.first(where: { $0.id == id }) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
                Text(title)
                Spacer(minLength: DS.Space.s)
                Image(systemName: "lock")
                    .accessibilityHidden(true)
                Text(account.name)
                    .multilineTextAlignment(.trailing)
            }
            .foregroundStyle(DS.ink)
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text("bank_accounts_verified"))
            .accessibilityIdentifier("bank_draft_account_locked")
        } else {
            Picker(title, selection: $selectedAccountID) {
                Text("—").tag(nil as UUID?)
                ForEach(scopedOrderedAccounts) { account in
                    Text(account.name).tag(Optional(account.id))
                }
            }
            .accessibilityIdentifier("bank_draft_account")
            if localAssociation.state == .probable, selectedAccountID == localAssociation.accountId {
                Label(
                    localAssociation.reason == .assumedWalletCard
                        ? L("bank_notif_probable_wallet_assumed", "Carta Wallet presunta")
                        : String.localizedStringWithFormat(L("bank_notif_probable_unique_source", "Unico conto collegato a %@"), draft.sourceLabel),
                    systemImage: "lock.open"
                )
                .font(DS.Typo.caption)
                .foregroundStyle(DS.plannedText)
            }
        }
    }

    @ViewBuilder
    private func accountField(_ label: String, resolution: BankAccountDirectory.Resolution,
                              selection: Binding<UUID?>, identifier: String) -> some View {
        let title = NSLocalizedString(label, comment: "")
        if let id = resolution.accountID, let account = activeAccounts.first(where: { $0.id == id }) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
                Text(title)
                Spacer(minLength: DS.Space.s)
                Image(systemName: "lock")
                    .accessibilityHidden(true)
                Text(account.name)
                    .multilineTextAlignment(.trailing)
            }
            .foregroundStyle(DS.ink)
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text("bank_accounts_verified"))
            .accessibilityIdentifier(identifier + "_locked")
        } else {
            Picker(title, selection: selection) {
                Text("—").tag(nil as UUID?)
                ForEach(activeAccounts) { account in
                    Text(account.name).tag(Optional(account.id))
                }
            }
            .accessibilityIdentifier(identifier)
        }
    }

    @ViewBuilder
    private func associationHelp(_ resolutions: [BankAccountDirectory.Resolution], requiresRuleChange: Bool = false) -> some View {
        if requiresRuleChange {
            Text("bank_accounts_transfer_conflict").font(DS.Typo.caption).foregroundStyle(DS.plannedText)
        } else if resolutions.contains(.conflict) {
            Text("bank_accounts_conflict_hint").font(DS.Typo.caption).foregroundStyle(DS.plannedText)
        } else if resolutions.contains(where: { $0.accountID != nil }) {
            Text("bank_accounts_verified_hint").font(DS.Typo.caption).foregroundStyle(DS.smoke)
        }
        if requiresRuleChange || resolutions.contains(.conflict) || resolutions.contains(where: { $0.accountID != nil }) {
            Button("bank_accounts_manage") { showAccountDirectory = true }
                .tint(DS.accent)
                .accessibilityIdentifier("bank_draft_manage_accounts")
        }
    }

    private var confirmationAmount: Decimal? {
        guard let recordedDebit else { return parsedDecimal }
        return !needsAmountReview || parsedDecimal == recordedDebit.amount ? recordedDebit.amount : nil
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// Entry point from an account or from the bank inbox.
struct BankSetupGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    var bank: String? = nil

    var body: some View {
        NavigationStack {
            AutomationPage("bank_notif_guide_title") {
                BankAutomationGuide(bank: bank)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Chiudi") { dismiss() }
                        .accessibilityIdentifier("btn_bankGuideClose")
                }
            }
        }
    }
}

struct BankReceptionToggle: View {
    @State private var showDisableConfirm = false
    private var vm: BankInboxViewModel { .shared }

    var body: some View {
        AutomationCard {
            Toggle(isOn: Binding(
                get: { vm.snapshot.enabled },
                set: { enabled in
                    if !enabled && !vm.snapshot.activeDrafts.isEmpty {
                        showDisableConfirm = true
                    } else {
                        Task { await vm.setEnabled(enabled) }
                    }
                }
            )) {
                Label("bank_notif_enable_toggle", systemImage: "bell.badge")
                    .font(DS.Typo.rowName.weight(.semibold))
            }
            .tint(DS.accent)
            .frame(minHeight: 44)
            .accessibilityIdentifier("bank_notif_enable_toggle")
        }
        .alert(L("bank_notif_disable_title", "Disattivare le notifiche bancarie?"), isPresented: $showDisableConfirm) {
            Button(L("bank_notif_keep_drafts", "Tieni le bozze")) {
                Task { await vm.setEnabled(false, clearDraftsOnDisable: false) }
            }
            Button(L("bank_notif_delete_drafts", "Cancella le bozze"), role: .destructive) {
                Task { await vm.setEnabled(false, clearDraftsOnDisable: true) }
            }
            Button(NSLocalizedString("Annulla", comment: ""), role: .cancel) {}
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// Sezione «Movimenti dalla banca (Beta)» in `SettingsView` + lista S-83n «Nomi memorizzati».
struct BankSettingsSection: View {
    @State private var showInbox = false
    @State private var showGuide = false
    @State private var showAccountDirectory = false
    @State private var showMemoryList = false
    @State private var showClearAllConfirm = false

    private var vm: BankInboxViewModel { BankInboxViewModel.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            BankReceptionToggle()
            block("bank_notif_open_guide_cta", icon: "gearshape", identifier: "btn_bankOpenGuide") { showGuide = true }
            block("bank_notif_open_inbox", icon: "tray.and.arrow.down", count: vm.snapshot.activeDrafts.count,
                  identifier: "btn_bankOpenInbox") { showInbox = true }
            block("bank_accounts_title", icon: "building.columns", identifier: "btn_bankAccounts") { showAccountDirectory = true }
            block("bank_notif_merchant_memory_row", icon: "person.text.rectangle", count: vm.snapshot.merchantMemory.count,
                  identifier: "btn_bankOpenMemory") { showMemoryList = true }
            if !vm.snapshot.drafts.isEmpty || !vm.snapshot.merchantMemory.isEmpty ||
                !(vm.snapshot.accountLinks ?? []).isEmpty || !(vm.snapshot.accountConnections ?? [:]).isEmpty {
                block("bank_notif_clear_all", icon: "trash", identifier: "btn_bankClearAll", destructive: true) {
                    showClearAllConfirm = true
                }
            }
        }
        .sheet(isPresented: $showAccountDirectory) { BankAccountCatalogSheet() }
        .sheet(isPresented: $showInbox) { BankInboxSheet() }
        .sheet(isPresented: $showGuide) { BankSetupGuideSheet() }
        .sheet(isPresented: $showMemoryList) { BankMerchantMemorySheet() }
        .alert(NSLocalizedString("Elimina", comment: ""), isPresented: $showClearAllConfirm) {
            Button(NSLocalizedString("Annulla", comment: ""), role: .cancel) {}
            Button(NSLocalizedString("Elimina", comment: ""), role: .destructive) {
                Task { await vm.clearAll() }
            }
        } message: {
            Text(L("bank_notif_clear_all", "Cancella tutte le bozze e le regole"))
        }
        .task {
            await vm.reload()
        }
    }

    private func block(_ title: LocalizedStringKey, icon: String, count: Int? = nil,
                       identifier: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            AutomationCard {
                HStack(spacing: DS.Space.s) {
                    Label(title, systemImage: icon)
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(destructive ? DS.danger : DS.ink)
                    Spacer(minLength: DS.Space.xs)
                    if let count {
                        Text(count.formatted()).font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                    }
                    Image(systemName: "chevron.right").foregroundStyle(DS.smoke).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// Lista S-83n «Nomi esercenti memorizzati» visibile e cancellabile da Impostazioni.
struct BankMerchantMemorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pendingDelete: DeleteConfirmationItem?
    private var vm: BankInboxViewModel { BankInboxViewModel.shared }

    var body: some View {
        NavigationStack {
            List {
                if vm.snapshot.merchantMemory.isEmpty {
                    Text(Bundle.main.localizedString(
                        forKey: "bank_notif_merchant_memory_empty",
                        value: "Quando rinomini un movimento arrivato dalla banca o ne cambi la categoria, Bucktrail lo ricorderà qui.",
                        table: nil
                    ))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                } else {
                    ForEach(vm.snapshot.merchantMemory) { rule in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.customName).font(DS.Typo.rowName.weight(.semibold)).foregroundStyle(DS.ink)
                                Text("\(rule.rawExample)\(rule.categoryName.map { " · \($0)" } ?? "")")
                                    .font(DS.Typo.caption)
                                    .foregroundStyle(DS.smoke)
                            }
                            Spacer()
                            Button(role: .destructive) {
                                pendingDelete = .merchantRule(name: rule.customName) {
                                    Task { await vm.deleteMerchantMemory(rule.merchantKey) }
                                }
                            } label: {
                                Image(systemName: "trash").foregroundStyle(DS.danger)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .deleteConfirmationAlert($pendingDelete)
            .navigationTitle(Bundle.main.localizedString(
                forKey: "bank_notif_merchant_memory_row",
                value: "Nomi esercenti memorizzati",
                table: nil
            ))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) { dismiss() }
                }
            }
        }
    }
}

/// Editor per una coppia trasferimento fusa (§28.4 T1, mockup 06).
/// Rispetta rigorosamente §27.2: nessuna preselezione conto se lo stato non è `verified` o `probable`.
struct BankTransferPairEditorSheet: View {
    let pair: BankTransferPair
    let debitDraft: BankDraftItem
    let creditDraft: BankDraftItem
    let accounts: [Account]
    let categories: [Category]
    let currencyCode: String
    let viewModel: BankInboxViewModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var debitID: UUID?
    @State private var creditID: UUID?
    @State private var date: Date
    @State private var recordFeeAsExpense: Bool

    private var activeDigitalAccounts: [Account] {
        accounts.filter { !$0.isArchived && $0.accountType != .contanti }
    }
    private var rules: BankDraftAccounts {
        BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
    }
    private var debitAssoc: BankAccountAssociation { rules.resolveAssociation(debitDraft) }
    private var creditAssoc: BankAccountAssociation { rules.resolveAssociation(creditDraft) }
    private var effectiveDebitID: UUID? { debitAssoc.locked ? debitAssoc.accountId : debitID }
    private var effectiveCreditID: UUID? { creditAssoc.locked ? creditAssoc.accountId : creditID }

    private var hasFee: Bool { (pair.feeCents ?? 0) > 0 }
    private var feeDecimal: Decimal? { pair.feeCents.map { Decimal($0) / Decimal(100) } }
    private var transferDecimal: Decimal? {
        hasFee ? (creditDraft.decimalAmount ?? debitDraft.decimalAmount) : (debitDraft.decimalAmount ?? creditDraft.decimalAmount)
    }

    init(
        pair: BankTransferPair,
        debitDraft: BankDraftItem,
        creditDraft: BankDraftItem,
        accounts: [Account],
        categories: [Category],
        currencyCode: String,
        recordFeeAsExpense: Bool = true,
        viewModel: BankInboxViewModel = .shared
    ) {
        self.pair = pair
        self.debitDraft = debitDraft
        self.creditDraft = creditDraft
        self.accounts = accounts
        self.categories = categories
        self.currencyCode = currencyCode
        self.viewModel = viewModel
        let r = BankDraftAccounts(accounts: accounts, snapshot: viewModel.snapshot)
        let dA = r.resolveAssociation(debitDraft)
        let cA = r.resolveAssociation(creditDraft)
        _debitID = State(initialValue: (dA.state == .verified || dA.state == .probable) ? dA.accountId : nil)
        _creditID = State(initialValue: (cA.state == .verified || cA.state == .probable) ? cA.accountId : nil)
        _date = State(initialValue: Date(timeIntervalSince1970: TimeInterval(debitDraft.eventAtEpochSeconds)))
        _recordFeeAsExpense = State(initialValue: recordFeeAsExpense)
    }

    var body: some View {
        let canSave: Bool = {
            guard let fromId = effectiveDebitID, let toId = effectiveCreditID, fromId != toId,
                  let amt = transferDecimal, amt > 0 else { return false }
            return debitDraft.foreignAmount(in: currencyCode) == nil && creditDraft.foreignAmount(in: currencyCode) == nil
        }()

        NavigationStack {
            Form {
                Section(L("bank_notif_transfer_pair_title", "Trasferimento tra i tuoi conti")) {
                    if let amt = transferDecimal {
                        LabeledContent(NSLocalizedString("Importo", comment: ""), value: amt.currencyFormatted)
                    }
                    DatePicker(NSLocalizedString("Data", comment: ""), selection: $date, displayedComponents: .date)
                }

                Section(L("bank_notif_transfer_accounts_section", "Conti")) {
                    if debitAssoc.locked, let id = debitAssoc.accountId, let acc = accounts.first(where: { $0.id == id }) {
                        LabeledContent(L("bank_notif_transfer_from_short", "Da")) {
                            Label(acc.name, systemImage: "lock")
                                .foregroundStyle(DS.smoke)
                        }
                    } else {
                        Picker(L("bank_notif_transfer_from_short", "Da"), selection: $debitID) {
                            Text(L("bank_notif_transfer_choose_account", "Scegli conto")).tag(UUID?.none)
                            ForEach(activeDigitalAccounts) { acc in
                                Text(acc.name).tag(UUID?.some(acc.id))
                            }
                        }
                    }

                    if creditAssoc.locked, let id = creditAssoc.accountId, let acc = accounts.first(where: { $0.id == id }) {
                        LabeledContent(L("bank_notif_transfer_to_short", "A")) {
                            Label(acc.name, systemImage: "lock")
                                .foregroundStyle(DS.smoke)
                        }
                    } else {
                        Picker(L("bank_notif_transfer_to_short", "A"), selection: $creditID) {
                            Text(L("bank_notif_transfer_choose_account", "Scegli conto")).tag(UUID?.none)
                            ForEach(activeDigitalAccounts) { acc in
                                Text(acc.name).tag(UUID?.some(acc.id))
                            }
                        }
                    }
                }

                if hasFee, let feeDecimal {
                    Section {
                        Toggle(isOn: $recordFeeAsExpense) {
                            Text(String.localizedStringWithFormat(
                                L("bank_notif_transfer_record_fee_toggle", "Registra %@ come commissione"),
                                feeDecimal.currencyFormatted
                            ))
                        }
                        .tint(DS.transfer)
                    }
                }
            }
            .navigationTitle(L("bank_notif_transfer_pair_title", "Trasferimento tra i tuoi conti"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(NSLocalizedString("Annulla", comment: "")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("bank_notif_confirm_cta", "Conferma")) {
                        guard let fromId = effectiveDebitID,
                              let toId = effectiveCreditID,
                              let from = accounts.first(where: { $0.id == fromId }),
                              let to = accounts.first(where: { $0.id == toId }),
                              let amt = transferDecimal else { return }
                        Task {
                            let ok = await BankDraftConfirmationService.confirmTransferPair(
                                pair,
                                debit: from,
                                credit: to,
                                transferAmount: amt,
                                date: date,
                                recordFeeAsExpense: recordFeeAsExpense,
                                categories: categories,
                                currency: currencyCode,
                                context: context,
                                viewModel: viewModel
                            )
                            if ok {
                                await viewModel.reconcileTransferPairs(accounts: accounts)
                                dismiss()
                            }
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}

private func L(_ key: String, _ fallback: String) -> String {
    Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
}
