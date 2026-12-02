import SwiftUI

/// Banner compatto in Home per P2 (ultimi 2 giorni di prova, D9), P3 (sola lettura) e Pending (S-92e).
struct StoreHomeBannerView: View {
    @AppStorage("store_trial_banner_dismissed_day") private var dismissedDay: String = ""
    private var store: EntitlementStore { EntitlementStore.shared }

    private var todayStamp: String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    var body: some View {
        if !StoreConfig.isPaywallEnabled {
            EmptyView()
        } else if store.purchasePending {
            bannerRow(
                icon: "clock.badge.checkmark",
                text: L("store_pending_short", "Richiesta inviata · in attesa di approvazione"),
                cta: nil,
                dismissible: false,
                identifier: "store_banner_pending"
            )
        } else {
            switch store.access {
            case .expired:
                bannerRow(
                    icon: "lock",
                    text: L("store_banner_readonly", "Sola lettura"),
                    cta: L("store_banner_unlock", "Sblocca"),
                    dismissible: false,
                    identifier: "store_banner_readonly"
                ) {
                    store.presentedPaywallContext = .expired
                }
            case .notStarted:
                bannerRow(
                    icon: "sparkles",
                    text: L("store_banner_not_started", "Prova gratis 7 giorni"),
                    cta: L("store_banner_start", "Inizia"),
                    dismissible: false,
                    identifier: "store_banner_notStarted"
                ) {
                    store.presentedPaywallContext = .onboarding
                }
            case .trial(_, let remaining):
                if EntitlementPolicy.shouldShowHomeTrialBanner(remainingSeconds: remaining),
                   dismissedDay != todayStamp {
                    let label = Self.trialShortLabel(remainingSeconds: remaining)
                    bannerRow(
                        icon: "hourglass",
                        text: label,
                        cta: L("store_banner_buy", "Acquista"),
                        dismissible: true,
                        identifier: "store_banner_trialEnding"
                    ) {
                        store.presentedPaywallContext = .settingsUpgrade
                    }
                }
            case .full, .loading:
                EmptyView()
            }
        }
    }

    private func bannerRow(
        icon: String,
        text: String,
        cta: String?,
        dismissible: Bool,
        identifier: String,
        action: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: DS.Space.s) {
            Image(systemName: icon)
                .scaledFont(size: 14, weight: .semibold)
                .foregroundStyle(DS.accent)
            Text(text)
                .font(DS.Typo.secondary.weight(.medium))
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DS.Space.xs)
            if let cta, let action {
                Button(action: action) {
                    Text(cta)
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(DS.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(identifier)_cta")
            }
            if dismissible {
                Button {
                    dismissedDay = todayStamp
                } label: {
                    Image(systemName: "xmark")
                        .scaledFont(size: 11, weight: .semibold)
                        .foregroundStyle(DS.smoke)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("store_dismiss_banner", "Chiudi avviso"))
            }
        }
        .padding(.horizontal, DS.Space.m)
        .padding(.vertical, DS.Space.s)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(DS.divider, lineWidth: 1)
        )
        .padding(.horizontal, DS.Layout.margin)
        .padding(.bottom, DS.Space.s)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    static func trialShortLabel(remainingSeconds: TimeInterval) -> String {
        switch EntitlementPolicy.remainingDisplay(remainingSeconds: remainingSeconds) {
        case .lessThanOneDay:
            return Bundle.main.localizedString(
                forKey: "store_trial_last_day",
                value: "Ultimo giorno di prova",
                table: nil
            )
        case .days(let n):
            return String.localizedStringWithFormat(
                Bundle.main.localizedString(
                    forKey: "store_trial_days_remaining",
                    value: "Prova: %lld giorni rimasti",
                    table: nil
                ),
                Int64(n)
            )
        }
    }

    private func L(_ key: String, _ fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

/// P5 · Schermata «Grazie!» mostrata una sola volta al primo sblocco (§14.1).
struct StoreThankYouSheet: View {
    let reason: FullAccessReason
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: DS.Space.l) {
            ZStack {
                Circle()
                    .fill(DS.accent.opacity(0.16))
                    .frame(width: 68, height: 68)
                Image(systemName: "checkmark.seal.fill")
                    .scaledFont(size: 32, weight: .semibold)
                    .foregroundStyle(DS.accent)
            }

            Text(Bundle.main.localizedString(
                forKey: "store_p5_title",
                value: "Grazie! Bucktrail è tuo per sempre.",
                table: nil
            ))
            .font(DS.Typo.screenTitle)
            .foregroundStyle(DS.ink)
            .multilineTextAlignment(.center)

            Text(reason == .otherPlatform
                 ? Bundle.main.localizedString(
                    forKey: "store_p5_subtitle_other_platform",
                    value: "Il tuo acquisto su Android è attivo anche su questo iPhone.",
                    table: nil
                 )
                 : Bundle.main.localizedString(
                    forKey: "store_p5_subtitle",
                    value: "Tutte le funzioni sono attive senza abbonamento.",
                    table: nil
                 ))
            .font(DS.Typo.rowName)
            .foregroundStyle(DS.smoke)
            .multilineTextAlignment(.center)

            Button {
                EntitlementStore.shared.consumeThankYou()
                dismiss()
            } label: {
                Text(Bundle.main.localizedString(forKey: "store_p5_cta", value: "Continua", table: nil))
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(DS.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("store_p5_continue")
        }
        .padding(DS.Space.xl)
        .background(DS.paper)
        .accessibilityIdentifier("store_thank_you_sheet")
    }
}
