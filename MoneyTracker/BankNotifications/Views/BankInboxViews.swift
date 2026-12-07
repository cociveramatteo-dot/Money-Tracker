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
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @AppStorage("currencyCode") private var currencyCode = "EUR"

    @State private var editingDraft: BankDraftItem?
    @State private var showSetupGuide = false
    @State private var showConfirmAllAlert = false
    @State private var pendingDelete: DeleteConfirmationItem?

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

    private func readyDrafts(using rules: BankDraftAccounts) -> [BankDraftItem] {
        let pairedIds = Set(rules.walletPairs().flatMap { [$0.walletDraftId, $0.bankDraftId] })
        return rules.snapshot.activeDrafts.filter { d in
            !pairedIds.contains(d.id) &&
            d.status == .pending && d.transferReferenceHash == nil && d.accountEvidence?.settlement != true && d.suggestsOwnTransfer != true && !d.preauthSuspect && d.foreignAmount(in: currencyCode) == nil &&
            d.direction != .unknown &&
            (d.amountCents ?? 0) > 0 &&
            d.possibleDuplicateOfId == nil &&
            existingMatches(for: d, ownTransfer: false).isEmpty &&
            !d.parsedWithProvisionalFormat && rules.resolveAssociation(d).eligibleForConfirmAll
        }
    }

    var body: some View {
        let snapshot = vm.snapshot
        let index = BankTransferDraft.ReferenceIndex(snapshot.drafts)
        let rules = BankDraftAccounts(accounts: accounts, snapshot: snapshot, referenceIndex: index)
        let walletPairs = rules.walletPairs()
        let pairedIds = Set(walletPairs.flatMap { [$0.walletDraftId, $0.bankDraftId] })
        let standaloneDrafts = snapshot.activeDrafts.filter { !pairedIds.contains($0.id) }
        let ready = readyDrafts(using: rules)
        let excludedFromConfirmAllCount = standaloneDrafts.filter { d in
            d.status == .pending && !ready.contains(where: { $0.id == d.id }) &&
            rules.resolveAssociation(d).state == .probable
        }.count + walletPairs.count
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Space.m) {
                    if snapshot.activeDrafts.isEmpty {
                        emptyStateCard
                    } else {
                        if !walletPairs.isEmpty {
                            walletPairsExcludedBanner
                        }
                        if ready.count > 1 || (ready.count >= 1 && excludedFromConfirmAllCount > 0) {
                            confirmAllSection(count: ready.count, excludedCount: excludedFromConfirmAllCount)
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
            .sheet(item: $editingDraft) { draft in
                BankDraftEditorSheet(
                    draft: draft,
                    accounts: accounts,
                    categories: categories,
                    currencyCode: currencyCode,
                    suggestsTransfer: suggestsOwnTransfer(draft, using: rules),
                    recordedTransfer: BankDraftConfirmationService.recordedTransfer(
                        for: draft, in: index.candidates(for: draft), context: context
                    )
                )
                .id(currencyCode)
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
            .task {
                await vm.reload()
                let activeDigital = Set(accounts.filter { !$0.isArchived && $0.accountType != .contanti }.map(\.id))
                await vm.reconcileWalletPairs(activeAccountIDs: activeDigital)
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
        let canQuickConfirm = draft.status == .pending && draft.transferReferenceHash == nil && draft.accountEvidence?.settlement != true && !ownTransfer && !draft.preauthSuspect && draft.foreignAmount(in: currencyCode) == nil &&
            draft.direction != .unknown &&
            (draft.decimalAmount ?? 0) > 0 &&
            account != nil &&
            association.inlineQuestion == nil &&
            draft.possibleDuplicateOfId == nil &&
            existing.isEmpty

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
            if draft.possibleDuplicateOfId == nil, let match = existing.first {
                existingMatchBanner(draft: draft, match: match)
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
                                    categoryName: draft.suggestedCategory ?? "Altro",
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
    private func existingMatchBanner(draft: BankDraftItem, match: Transaction) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            warningPill(L("bank_notif_maybe_registered", "Forse l'hai già registrato"))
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
        for draft in readyDrafts(using: rules) {
            let assoc = rules.resolveAssociation(draft)
            guard let amt = draft.decimalAmount,
                  let accId = assoc.accountId,
                  let acc = accounts.first(where: { $0.id == accId }) else { continue }
            _ = await BankDraftConfirmationService.confirmDraft(
                draft,
                name: draft.displayName,
                amount: amt,
                direction: draft.direction,
                categoryName: draft.suggestedCategory ?? "Altro",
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
         suggestsTransfer: Bool = false, recordedTransfer: TransferPresentation? = nil) {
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
        _ownTransfer = State(initialValue: recordedTransfer != nil || suggestsTransfer)
        _debitID = State(initialValue: nil)
        _creditID = State(initialValue: nil)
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
