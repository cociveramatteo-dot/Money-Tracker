import SwiftUI

/// Hero della Home: saldo attuale, TrailView, saldo atteso (+ eventuali crediti da recuperare). Riceve testi già formattati.
struct HomeHeroCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let amount: Text
    let trail: BalanceTrail
    let monthStart: Date
    let monthEnd: Date
    /// Presenti solo se ci sono pianificati o crediti aperti inclusi nella previsione.
    var expectedAmount: Text? = nil
    var plannedSummary: Text? = nil
    /// Presente solo se esistono crediti aperti (> 0) e l'impostazione «Includi nelle previsioni» è attiva (§6.3, mockup 05/06).
    var creditsSummary: Text? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text("Saldo attuale").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
            amount.font(DS.Typo.heroAmount).tracking(DS.Typo.heroAmountTracking)
                .foregroundStyle(DS.heroText).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityIdentifier("home_actualBalance")
            TrailView(trail: trail, monthStart: monthStart, monthEnd: monthEnd)
                .padding(.top, DS.Space.m)
            if let expectedAmount {
                Rectangle().fill(DS.heroDivider).frame(height: 1)
                    .padding(.top, DS.Space.m).accessibilityHidden(true)
                expectedFooter(expectedAmount: expectedAmount)
                    .padding(.top, DS.Space.s)
            }
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, DS.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.hero, in: RoundedRectangle(cornerRadius: 26))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func expectedFooter(expectedAmount: Text) -> some View {
        let leading = VStack(alignment: .leading, spacing: 2) {
            Text("Saldo atteso a fine mese").font(DS.Typo.caption).foregroundStyle(DS.heroSecondary)
            expectedAmount.font(DS.Typo.sectionTitle).foregroundStyle(DS.heroPlanned)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityIdentifier("home_expectedBalance")
        }
        let hasTrailing = plannedSummary != nil || creditsSummary != nil

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                leading
                if let plannedSummary {
                    plannedSummary.font(DS.Typo.caption).foregroundStyle(DS.heroSecondary)
                        .multilineTextAlignment(.leading)
                }
                if let creditsSummary {
                    creditsPill(creditsSummary)
                }
            }
        } else {
            HStack(alignment: .top, spacing: DS.Space.m) {
                leading
                if hasTrailing {
                    Spacer(minLength: DS.Space.s)
                    VStack(alignment: .trailing, spacing: 6) {
                        if let plannedSummary {
                            plannedSummary.font(DS.Typo.caption).foregroundStyle(DS.heroSecondary)
                                .multilineTextAlignment(.trailing)
                        }
                        if let creditsSummary {
                            creditsPill(creditsSummary)
                        }
                    }
                }
            }
        }
    }

    private func creditsPill(_ text: Text) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "person.2.fill")
                .scaledFont(size: 11, weight: .semibold)
                .accessibilityHidden(true)
            text
                .font(DS.Typo.caption.weight(.medium))
                .monospacedDigit()
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(DS.heroPlanned)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(DS.heroPlanned.opacity(0.12), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(
                    DS.heroPlanned.opacity(0.65),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home_openCredits")
    }
}
