import SwiftData
import SwiftUI

/// Entry point from an account or from the bank inbox.
struct BankSetupGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    var bank: String? = nil

    var body: some View {
        NavigationStack {
            AutomationPage(BankFeatureFlags.genericNotificationsEnabled ? "bank_notif_guide_title" : "wallet_guide_title") {
                BankAutomationGuide(bank: bank)
            }
            .themedNavBar()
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
                    if !enabled && !vm.snapshot.visibleActiveDrafts.isEmpty {
                        showDisableConfirm = true
                    } else {
                        Task { await vm.setEnabled(enabled) }
                    }
                }
            )) {
                Label(
                    BankFeatureFlags.genericNotificationsEnabled ? "bank_notif_enable_toggle" : "wallet_notif_enable_toggle",
                    systemImage: BankFeatureFlags.genericNotificationsEnabled ? "bell.badge" : "wallet.bifold"
                )
                    .font(DS.Typo.rowName.weight(.semibold))
            }
            .tint(DS.accent)
            .frame(minHeight: 44)
            .accessibilityIdentifier("bank_notif_enable_toggle")
        }
        .alert(
            BankFeatureFlags.genericNotificationsEnabled
                ? L("bank_notif_disable_title", "Disattivare le notifiche bancarie?")
                : L("wallet_notif_disable_title", "Disattivare i pagamenti Wallet?"),
            isPresented: $showDisableConfirm
        ) {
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

/// Sezione «Pagamenti con il telefono» (o «Movimenti dalla banca» se generico attivo) in `SettingsView`.
struct BankSettingsSection: View {
    @State private var showInbox = false
    @State private var showGuide = false
    @State private var showAccountDirectory = false
    @State private var showMemoryList = false
    @State private var showClearAllConfirm = false

    private var vm: BankInboxViewModel { BankInboxViewModel.shared }

    private var hasAnyStoredData: Bool {
        if BankFeatureFlags.genericNotificationsEnabled {
            return !vm.snapshot.drafts.isEmpty || !vm.snapshot.merchantMemory.isEmpty ||
                !(vm.snapshot.accountLinks ?? []).isEmpty || !(vm.snapshot.accountConnections ?? [:]).isEmpty
        }
        return !vm.snapshot.visibleActiveDrafts.isEmpty || !vm.snapshot.merchantMemory.isEmpty ||
            (vm.snapshot.walletAccounts?.values.contains { $0.enabled || !$0.digits.isEmpty } == true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            BankReceptionToggle()
            block(
                BankFeatureFlags.genericNotificationsEnabled ? "bank_notif_open_guide_cta" : "wallet_notif_open_guide_cta",
                icon: "gearshape",
                identifier: "btn_bankOpenGuide"
            ) { showGuide = true }
            block("bank_notif_open_inbox", icon: "tray.and.arrow.down", count: vm.snapshot.visibleActiveDrafts.count,
                  identifier: "btn_bankOpenInbox") { showInbox = true }
            block("bank_accounts_title", icon: "building.columns", identifier: "btn_bankAccounts") { showAccountDirectory = true }
            block("bank_notif_merchant_memory_row", icon: "person.text.rectangle", count: vm.snapshot.merchantMemory.count,
                  identifier: "btn_bankOpenMemory") { showMemoryList = true }
            if hasAnyStoredData {
                block("bank_notif_clear_all", icon: "trash", identifier: "btn_bankClearAll", destructive: true) {
                    showClearAllConfirm = true
                }
            }
        }
        .guideAnchor(.walletSettingsCard, cornerRadius: 16, padding: 6)
        .sheet(isPresented: $showAccountDirectory) {
            if BankFeatureFlags.genericNotificationsEnabled {
                BankAccountCatalogSheet()
            } else {
                WalletLinkedAccountsSheet()
            }
        }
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
                    Text(BankFeatureFlags.genericNotificationsEnabled
                         ? Bundle.main.localizedString(
                             forKey: "bank_notif_merchant_memory_empty",
                             value: "Quando rinomini un movimento arrivato dalla banca o ne cambi la categoria, Bucktrail lo ricorderà qui.",
                             table: nil
                         )
                         : Bundle.main.localizedString(
                             forKey: "wallet_notif_merchant_memory_empty",
                             value: "Quando rinomini un pagamento arrivato da Wallet o ne cambi la categoria, Bucktrail lo ricorderà qui.",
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
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("Chiudi", comment: "")) { dismiss() }
                }
            }
        }
    }
}

private func L(_ key: String, _ fallback: String) -> String {
    Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
}
