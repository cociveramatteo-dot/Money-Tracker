import SwiftUI

/// Blocco stato vuoto Sentiero che insegna cosa fare (S-91i, tavole `Vuoti1.png` e `Vuoti2.png`).
/// Titolo in Space Grotesk, testo breve centrato, 1 o 2 pulsanti adattivi chiaro/scuro e AX-safe.
struct GuideEmptyStateView: View {
    let title: String
    let bodyText: String
    let primaryTitle: String
    let primaryAction: () -> Void
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil
    var primaryIdentifier: String? = nil
    var secondaryIdentifier: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(DS.Typo.sectionTitle)
                .foregroundStyle(DS.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(bodyText)
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300)
                .padding(.top, 6)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    buttons
                }
                VStack(spacing: 10) {
                    buttons
                }
            }
            .padding(.top, 16)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var buttons: some View {
        Button {
            haptic(.soft)
            primaryAction()
        } label: {
            Text(primaryTitle)
                .font(DS.Typo.rowName.weight(.semibold))
                .foregroundStyle(DS.paper)
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .background(DS.ink, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(primaryIdentifier ?? "guide_empty_primary")

        if let secondaryTitle, let secondaryAction {
            Button {
                haptic(.soft)
                secondaryAction()
            } label: {
                Text(secondaryTitle)
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(DS.fog, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(secondaryIdentifier ?? "guide_empty_secondary")
        }
    }
}
