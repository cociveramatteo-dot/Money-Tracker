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
            EmptyTrail()
                .padding(.bottom, 14)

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

/// Il Sentiero ancora da percorrere: si disegna quando lo stato vuoto compare.
private struct EmptyTrail: View {
    var body: some View {
        Filling(value: 1) { drawn in
            ZStack {
                TrailCurve().trim(from: 0, to: drawn)
                    .stroke(DS.smoke.opacity(0.55), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 7]))
                TrailCurve().trim(from: 0, to: min(drawn, 0.02))
                    .stroke(DS.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                Circle().strokeBorder(DS.accent, lineWidth: 2)
                    .frame(width: 10, height: 10)
                    .position(x: 116, y: 6)
                    .opacity(drawn > 0.95 ? 1 : 0)
            }
        }
        .frame(width: 120, height: 34)
        .accessibilityHidden(true)
    }
}

private struct TrailCurve: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 4, y: rect.maxY - 6))
        path.addCurve(to: CGPoint(x: rect.maxX - 4, y: 6),
                      control1: CGPoint(x: rect.width * 0.45, y: rect.maxY + 6),
                      control2: CGPoint(x: rect.width * 0.5, y: -4))
        return path
    }
}
