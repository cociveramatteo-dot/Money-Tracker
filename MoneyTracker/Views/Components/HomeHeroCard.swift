import SwiftUI

/// Stato del footer della card Sentiero: il saldo atteso usa `appliedCredits`,
/// mentre il badge «Da recuperare» compare per ogni residuo di crediti aperti > 0.
struct HomeHeroFooterState: Equatable {
    private static let plannedEpsilon = Decimal(sign: .plus, exponent: -3, significand: 1)

    let expectedBalance: Decimal?
    let openCreditsTotal: Decimal?

    var hasFooter: Bool { expectedBalance != nil || openCreditsTotal != nil }

    /// Il sentiero c'è solo finché resta una spesa fissa da confermare, anche scaduta dai mesi prima
    /// (decisione di Matteo, 14/12): confermata o cancellata l'ultima, svanisce.
    /// Fa eccezione un conto o un totale che va in rosso: in quel caso si vede comunque.
    func showsTrail(hasPendingFixedExpense: Bool, hasRisk: Bool = false) -> Bool { hasPendingFixedExpense || hasRisk }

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

/// Importo che segue il punto del sentiero; a disegno finito è il saldo esatto.
private struct CountingAmount: View, @MainActor Animatable {
    let trail: BalanceTrail
    let total: Decimal
    var reveal: Double
    let money: (Decimal) -> String

    var animatableData: Double {
        get { reveal }
        set { reveal = newValue }
    }

    var body: some View {
        let walked = TrailReveal.actual(reveal)
        Text(money(walked < 1 ? TrailReveal.balance(of: trail, at: walked) : total))
    }
}

/// Hero della Home: saldo attuale, TrailView, saldo atteso (+ eventuali crediti da recuperare). Riceve testi già formattati.
struct HomeHeroCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Saldo attuale; `money` lo formatta (o lo oscura).
    let total: Decimal
    let money: (Decimal) -> String
    let trail: BalanceTrail
    /// `false` = card compatta: niente sentiero.
    var showsTrail: Bool = true
    /// Crediti inclusi nel saldo atteso, per l'ultima nuvoletta del sentiero.
    var appliedCredits: Decimal = 0
    /// Giorni in cui un conto o il totale va sotto zero; il primo è scritto sotto il sentiero.
    var risks: [TrailRisk] = []
    /// Apre il trasferimento già compilato.
    var onFix: (TrailRisk.Move) -> Void = { _ in }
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

    @ObservedObject private var appReveal = AppReveal.shared
    @State private var drawn: Double = AppReveal.shared.isPending && !Motion.isOff ? 0 : 1

    private func playReveal() {
        guard appReveal.isPending, !Motion.isOff, !reduceMotion else { drawn = 1; return }
        guard appReveal.isReady else { drawn = 0; return }
        drawn = 0
        withAnimation(.easeInOut(duration: 1.3).delay(0.12)) { drawn = 1 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text("Saldo attuale").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
            // Il saldo conta insieme al punto che percorre il sentiero.
            CountingAmount(trail: trail, total: total, reveal: showsTrail ? drawn : 1, money: money)
                .font(DS.Typo.heroAmount).tracking(DS.Typo.heroAmountTracking)
                .foregroundStyle(DS.heroText).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityIdentifier("home_actualBalance")
                .onLongPressGesture(minimumDuration: 0.45) { onHoldAmount() }
            if showsTrail {
                TrailView(trail: trail, monthStart: monthStart, monthEnd: monthEnd, reveal: drawn,
                          money: money, credits: appliedCredits, risks: risks)
                    .padding(.top, DS.Space.m)
                    .guideAnchor(.homeTrailChart, cornerRadius: 12, padding: 4)
                    .transition(.opacity)
                if let risk = risks.first {
                    riskRow(risk).padding(.top, DS.Space.s)
                }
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
        .onAppear(perform: playReveal)
        .onChange(of: appReveal.isReady) { _, _ in playReveal() }
        .onChange(of: appReveal.isPending) { _, pending in if pending { playReveal() } }
    }

    @ViewBuilder
    private func riskRow(_ risk: TrailRisk) -> some View {
        let date = Calendar.current.date(byAdding: .day, value: risk.day - 1, to: monthStart) ?? monthStart
        let day = date.formatted(.dateTime.day().month(.wide))
        let row = HStack(spacing: DS.Space.s) {
            Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
            Group {
                if risk.total == nil, let account = risk.account {
                    Text("Il \(day) \(account.name) va in rosso")
                } else {
                    Text("Il \(day) vai in rosso")
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if risk.move != nil {
                Text("Trasferisci").fontWeight(.semibold).underline()
            }
        }
        .font(DS.Typo.caption)
        .foregroundStyle(DS.heroDanger)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(DS.heroDanger.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))

        if let move = risk.move {
            Button { haptic(.soft); onFix(move) } label: { row }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home_riskTransfer")
        } else {
            row.accessibilityElement(children: .combine).accessibilityIdentifier("home_risk")
        }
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
