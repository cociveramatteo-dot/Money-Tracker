import SwiftUI

/// Sezione «Bucktrail completo» dentro `SettingsView` (§14.1, S-92e).
struct StoreSettingsSection: View {
    private var store: EntitlementStore { EntitlementStore.shared }

    var body: some View {
        if StoreConfig.isPaywallEnabled {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                SectionLabel(text: LocalizedStringKey(L("store_settings_section", "Bucktrail completo")))

                HStack {
                    Text(L("store_settings_status_label", "Stato"))
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.smoke)
                    Spacer()
                    Text(statusText)
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .multilineTextAlignment(.trailing)
                }
                .accessibilityIdentifier("store_settings_status")

                if store.purchasePending {
                    Text(L("store_pending_message", "Richiesta inviata. Quando verrà approvata, Bucktrail si sbloccherà da solo."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.accent)
                }

                if let error = store.lastError {
                    Text(error.localizedText)
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.danger)
                } else if let banner = store.statusBannerMessage {
                    Text(banner)
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.accent)
                }

                if !isUnlocked {
                    Button {
                        store.presentedPaywallContext = .settingsUpgrade
                    } label: {
                        HStack {
                            Image(systemName: "sparkles")
                                .scaledFont(size: 15)
                            Text(upgradeButtonTitle)
                                .scaledFont(size: 15, weight: .semibold)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .scaledFont(size: 12)
                        }
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, DS.Space.m)
                        .frame(minHeight: DS.Layout.buttonHeight)
                        .background(DS.accent, in: RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("store_settings_buyButton")
                }

                Button {
                    Task { await store.restorePurchases() }
                } label: {
                    HStack {
                        Image(systemName: "arrow.clockwise")
                            .scaledFont(size: 15)
                        Text(L("store_restore_cta", "Ripristina acquisti"))
                            .scaledFont(size: 15, weight: .medium)
                        Spacer()
                        if store.isRestoring {
                            ProgressView()
                        }
                    }
                    .foregroundStyle(DS.ink)
                }
                .buttonStyle(.plain)
                .disabled(store.isRestoring || store.isPurchasing)
                .accessibilityIdentifier("store_settings_restoreButton")
            }
            .task {
                if store.fullProduct == nil {
                    await store.loadProducts()
                }
            }
        }
    }

    private var isUnlocked: Bool {
        if case .full(let reason) = store.access, reason != .demo {
            return true
        }
        return false
    }

    private var upgradeButtonTitle: String {
        if let price = store.fullProduct?.displayPrice {
            return String(format: L("store_buy_now_cta", "Acquista ora · %@"), price)
        }
        return L("store_settings_unlock_cta", "Sblocca Bucktrail completo")
    }

    private var statusText: String {
        switch store.access {
        case .loading:
            return L("store_status_loading", "Verifica in corso…")
        case .full(.demo):
            return L("store_status_demo", "Modalità demo")
        case .full(.purchased), .full(.cached):
            return L("store_status_purchased", "Acquistato")
        case .full(.otherPlatform):
            return L("store_status_other_platform_ios", "Acquistato su Android")
        case .full(.grant):
            return L("store_status_purchased", "Acquistato")
        case .trial(_, let remaining):
            switch EntitlementPolicy.remainingDisplay(remainingSeconds: remaining) {
            case .lessThanOneDay:
                return L("store_trial_less_than_day", "Prova: meno di un giorno rimasto")
            case .days(let n):
                return String.localizedStringWithFormat(
                    L("store_trial_days_remaining", "Prova: %lld giorni rimasti"),
                    Int64(n)
                )
            }
        case .notStarted:
            return L("store_status_not_started", "Prova non ancora avviata")
        case .expired:
            return L("store_status_expired", "Prova scaduta (sola lettura)")
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}
