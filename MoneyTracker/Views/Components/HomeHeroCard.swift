import SwiftUI

/// Stato del footer della card Sentiero: il saldo atteso usa `appliedCredits`,
/// mentre il badge «Da recuperare» compare per ogni residuo di crediti aperti > 0.
struct HomeHeroFooterState: Equatable {
    private static let plannedEpsilon = Decimal(sign: .plus, exponent: -3, significand: 1)

    let expectedBalance: Decimal?
    let openCreditsTotal: Decimal?

    var hasFooter: Bool { expectedBalance != nil || openCreditsTotal != nil }

    /// Il sentiero ha senso solo se c'è qualcosa da prevedere: una spesa fissa nel mese (anche già pagata,
    /// così la card non si richiude a fine mese), un pianificato o un credito da recuperare.
    /// Senza niente di tutto ciò la card mostra solo il saldo.
    func showsTrail(hasFixedExpenses: Bool) -> Bool { hasFixedExpenses || hasFooter }

    static func make(
        plannedDelta: Decimal,
        expectedBalance: Decimal,
        appliedCredits: Decimal,
        openCreditsTotal: Decimal
    ) -> HomeHeroFooterState {
        let hasPlanned = abs(plannedDelta) > plannedEpsilon
        let showExpected = hasPlanned || appliedCredits > 0
        return HomeHeroFooterState(
            expectedBalance: showExpected ? expectedBalance + appliedCredits : nil,
            openCreditsTotal: openCreditsTotal > 0 ? openCreditsTotal : nil
        )
    }
}

/// Hero della Home: saldo attuale, TrailView, saldo atteso (+ eventuali crediti da recuperare). Riceve testi già formattati.
struct HomeHeroCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let amount: Text
    let trail: BalanceTrail
    /// `false` = card compatta: solo «Saldo attuale» e importo, con lo stesso margine sopra e sotto.
    var showsTrail: Bool = true
    let monthStart: Date
    let monthEnd: Date
    /// Presenti solo se ci sono pianificati o crediti aperti inclusi nella previsione.
    var expectedAmount: Text? = nil
    /// Presente ogni volta che esistono crediti aperti residui (> 0), anche con previsione crediti spenta.
    var creditsAmount: Text? = nil
    /// Apre Movimenti → Da rimborsare → Aperti (riusa la navigazione di «Vedi tutti»).
    var onOpenCredits: () -> Void = {}
    /// Tieni premuto il saldo: nasconde o mostra gli importi.
    var onHoldAmount: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text("Saldo attuale").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
            amount.font(DS.Typo.heroAmount).tracking(DS.Typo.heroAmountTracking)
                .foregroundStyle(DS.heroText).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityIdentifier("home_actualBalance")
                .onLongPressGesture(minimumDuration: 0.45) { onHoldAmount() }
            if showsTrail {
                TrailView(trail: trail, monthStart: monthStart, monthEnd: monthEnd)
                    .padding(.top, DS.Space.m)
                    .guideAnchor(.homeTrailChart, cornerRadius: 12, padding: 4)
                    .transition(.opacity)
            }
            if expectedAmount != nil || creditsAmount != nil {
                Rectangle().fill(DS.heroDivider).frame(height: 1)
                    .padding(.top, DS.Space.m).accessibilityHidden(true)
                expectedFooter
                    .padding(.top, DS.Space.s)
            }
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, showsTrail ? DS.Space.l : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.85), value: showsTrail)
        .background(DS.hero, in: RoundedRectangle(cornerRadius: 26))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var expectedFooter: some View {
        switch (expectedAmount, creditsAmount) {
        case let (expected?, credits?):
            let leading = expectedBlock(expected)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s))
                : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Space.s))
            layout {
                leading.frame(maxWidth: .infinity, alignment: .leading)
                creditsPill(credits)
            }
        case let (expected?, nil):
            expectedBlock(expected)
        case let (nil, credits?):
            creditsPill(credits)
        case (nil, nil):
            EmptyView()
        }
    }

    private func expectedBlock(_ expectedAmount: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Saldo atteso a fine mese").font(DS.Typo.caption).foregroundStyle(DS.heroSecondary)
            expectedAmount.font(DS.Typo.sectionTitle).foregroundStyle(DS.heroPlanned)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityIdentifier("home_expectedBalance")
        }
    }

    private func creditsPill(_ amount: Text) -> some View {
        Button {
            haptic(.soft)
            onOpenCredits()
        } label: {
            HStack(spacing: DS.Space.s) {
                Image(systemName: "person.2.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Da recuperare").font(DS.Typo.caption)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    amount.font(DS.Typo.sectionTitle).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
            }
            .foregroundStyle(DS.heroPlanned)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(DS.heroPlanned.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(
                        DS.heroPlanned.opacity(0.65),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home_openCredits")
        .guideAnchor(.homeHeroCreditsBadge, cornerRadius: 16, padding: 4)
    }
}
