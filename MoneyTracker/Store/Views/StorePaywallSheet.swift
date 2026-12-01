import SafariServices
import SwiftUI

/// Paywall unificato P1 (inizio prova), P3 (scadenza / tentativo scrittura) e P4 (stati acquisto) — Variante C Adaptive Sentiero (S-92e).
struct StorePaywallSheet: View {
    let context: PaywallContext
    var onOpenExport: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @ObservedObject private var auth = SupabaseManager.shared
    @State private var safariURL: URL?

    private var store: EntitlementStore { EntitlementStore.shared }

    private var isFirstStart: Bool {
        context == .onboarding || store.access == .notStarted
    }

    private var priceText: String? {
        store.fullProduct?.displayPrice
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.l) {
                    heroCard
                    if store.purchasePending {
                        pendingBanner
                    }
                    if let error = store.lastError {
                        feedbackBox(text: error.localizedText, isError: true)
                    } else if let status = store.statusBannerMessage {
                        feedbackBox(text: status, isError: false)
                    }
                    actionButtons
                    secondaryLinks
                    legalFooter
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.vertical, DS.Space.l)
            }
            .background(DS.paper)
            .scrollIndicators(.hidden)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .scaledFont(size: 14, weight: .semibold)
                            .foregroundStyle(DS.smoke)
                            .frame(width: 30, height: 30)
                            .background(DS.fog, in: Circle())
                    }
                    .accessibilityLabel(L("store_not_now", "Non ora"))
                    .accessibilityIdentifier("store_paywall_close")
                }
            }
            .sheet(item: $safariURL) { url in
                StoreSafariSheet(url: url)
                    .ignoresSafeArea()
            }
            .task {
                if store.fullProduct == nil {
                    await store.loadProducts()
                }
            }
            .onChange(of: store.access) { _, newAccess in
                if case .full = newAccess {
                    dismiss()
                } else if case .trial = newAccess, isFirstStart {
                    dismiss()
                }
            }
        }
        .accessibilityIdentifier("store_paywall_sheet")
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(DS.accent.opacity(0.14))
                    .frame(width: 48, height: 48)
                Image(systemName: isFirstStart ? "sparkles" : "lock.open")
                    .scaledFont(size: 22, weight: .semibold)
                    .foregroundStyle(DS.accent)
            }
            .accessibilityHidden(true)

            Text(isFirstStart
                 ? L("store_p1_title", "Prova Bucktrail gratis per 7 giorni")
                 : L("store_p3_title", "La prova è finita"))
                .font(DS.Typo.screenTitle)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)

            if isFirstStart {
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    valueRow(L("store_value_1", "Conti, budget, obiettivi e spese divise in un'app."))
                    valueRow(L("store_value_2", "Paghi una volta sola, niente abbonamento."))
                    valueRow(L("store_value_3", "I tuoi dati restano tuoi ed esportabili sempre."))
                }
            } else {
                Text(L("store_p3_body", "I tuoi dati sono al sicuro: puoi vederli ed esportarli quando vuoi. Per aggiungere o modificare movimenti sblocca Bucktrail completo."))
                    .font(DS.Typo.rowName)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                if let price = priceText {
                    Text(String(
                        format: isFirstStart
                            ? L("store_p1_price_line", "7 giorni gratis. Poi %@ una volta sola, niente abbonamento.")
                            : L("store_p3_price_line", "%@ una volta sola, niente abbonamento."),
                        price
                    ))
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(L("store_price_unavailable", "Prezzo non disponibile, riprova."))
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                }

                Text(L("store_after_trial_disclosure", "Dopo 7 giorni potrai sempre vedere ed esportare i tuoi dati; per aggiungerli o modificarli serve l'acquisto."))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(DS.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.fog, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(DS.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(DS.divider, lineWidth: 1)
        )
    }

    private func valueRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s) {
            Image(systemName: "checkmark")
                .scaledFont(size: 13, weight: .bold)
                .foregroundStyle(DS.accent)
                .padding(.top, 3)
            Text(text)
                .font(DS.Typo.rowName)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var pendingBanner: some View {
        HStack(alignment: .top, spacing: DS.Space.s) {
            Image(systemName: "clock.badge.checkmark")
                .foregroundStyle(DS.accent)
            Text(L("store_pending_message", "Richiesta inviata. Quando verrà approvata, Bucktrail si sbloccherà da solo."))
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityIdentifier("store_pending_banner")
    }

    private func feedbackBox(text: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? DS.danger : DS.accent)
            Text(text)
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder((isError ? DS.danger : DS.accent).opacity(0.4), lineWidth: 1)
        )
    }

    private var actionButtons: some View {
        VStack(spacing: DS.Space.s) {
            if isFirstStart {
                Button {
                    Task { await store.startTrial(userID: auth.userID) }
                } label: {
                    buttonLabel(L("store_start_trial_cta", "Inizia 7 giorni gratis"), loading: store.isPurchasing)
                        .foregroundStyle(DS.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(DS.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(store.isPurchasing || store.isRestoring || store.trialProduct == nil)
                .opacity((store.isPurchasing || store.trialProduct == nil) ? 0.55 : 1)
                .accessibilityIdentifier("store_btn_startTrial")

                buyNowButton(isPrimary: false)
            } else {
                buyNowButton(isPrimary: true)

                if let onOpenExport {
                    Button {
                        dismiss()
                        onOpenExport()
                    } label: {
                        Text(L("store_export_my_data", "Esporta i miei dati"))
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.ink)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DS.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(DS.divider, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("store_btn_exportData")
                }
            }
        }
    }

    @ViewBuilder
    private func buyNowButton(isPrimary: Bool) -> some View {
        let title: String = {
            if let price = priceText {
                return String(format: L("store_buy_now_cta", "Acquista ora · %@"), price)
            }
            return L("store_price_unavailable", "Prezzo non disponibile, riprova.")
        }()

        Button {
            Task { await store.purchaseFull(userID: auth.userID) }
        } label: {
            buttonLabel(title, loading: store.isPurchasing)
                .foregroundStyle(isPrimary ? DS.onAccent : DS.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(isPrimary ? DS.accent : DS.surface, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isPrimary ? Color.clear : DS.divider, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(store.isPurchasing || store.isRestoring || priceText == nil)
        .opacity((store.isPurchasing || priceText == nil) ? 0.55 : 1)
        .accessibilityLabel(priceText.map {
            String(format: L("store_buy_now_a11y", "Acquista ora, %@, acquisto unico"), $0)
        } ?? title)
        .accessibilityIdentifier("store_btn_buyFull")
    }

    private func buttonLabel(_ title: String, loading: Bool) -> some View {
        HStack(spacing: DS.Space.s) {
            if loading {
                ProgressView()
                    .tint(.primary)
            }
            Text(title)
                .font(DS.Typo.rowName.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, DS.Space.m)
        }
    }

    private var secondaryLinks: some View {
        HStack(spacing: DS.Space.l) {
            Button {
                Task { await store.restorePurchases() }
            } label: {
                Text(L("store_restore_cta", "Ripristina acquisti"))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.accent)
            }
            .buttonStyle(.plain)
            .disabled(store.isPurchasing || store.isRestoring)
            .accessibilityIdentifier("store_btn_restore")

            if isFirstStart {
                Button {
                    demoModeEnabled = true
                    dismiss()
                } label: {
                    Text(L("store_try_demo_cta", "Guarda la demo"))
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.accent)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("store_btn_demo")
            } else {
                Button {
                    dismiss()
                } label: {
                    Text(L("store_not_now", "Non ora"))
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("store_btn_notNow")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, DS.Space.xs)
    }

    private var legalFooter: some View {
        HStack(spacing: DS.Space.s) {
            Button(L("auth_privacy", "Privacy")) {
                safariURL = StoreConfig.privacyURL
            }
            Text("·")
            Button(L("auth_terms", "Termini")) {
                safariURL = StoreConfig.termsURL
            }
        }
        .font(DS.Typo.caption)
        .foregroundStyle(DS.smoke)
        .frame(maxWidth: .infinity)
        .padding(.top, DS.Space.xs)
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

private struct StoreSafariSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
