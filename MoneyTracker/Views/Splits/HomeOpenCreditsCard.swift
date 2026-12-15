import SwiftUI

/// Elemento pronto per la card Home «Da recuperare» (§6.3, mockup 05–06).
struct HomeOpenCreditItem: Identifiable {
    let splitId: UUID
    let expenseName: String
    let expenseDate: Date
    let categoryName: String
    let categorySymbol: String
    let remaining: Decimal
    let totalOwed: Decimal
    let totalReceived: Decimal
    let pendingPeopleSummary: String

    var id: UUID { splitId }

    var receivedFraction: Double {
        guard totalOwed > 0 else { return 0 }
        return min(1, max(0, (totalReceived / totalOwed).asDouble))
    }
}

/// Sezione a tendina «Da recuperare» in Home (§6.3, mockup 05 chiusa / 06 aperta).
/// Visibile solo quando esiste almeno un credito aperto e valido; stato aperto/chiuso persistito in `@AppStorage`.
struct HomeOpenCreditsCard: View {
    let items: [HomeOpenCreditItem]
    let totalCount: Int
    let totalRemaining: Decimal
    let hideBalance: Bool
    let onSelectSplit: (UUID) -> Void
    let onSeeAll: () -> Void
    /// «Per persona» (§6.6): apre il riepilogo raggruppato per nome.
    var onShowPeople: () -> Void = {}

    @AppStorage("homeOpenCreditsExpanded") private var isExpanded: Bool = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func money(_ value: Decimal) -> String {
        value.currencyFormatted(hidden: hideBalance)
    }

    private var countSubtitle: String {
        String.localizedStringWithFormat(
            NSLocalizedString("split_open_credits_count", comment: "Open credits count pluralized"),
            totalCount
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                haptic(.soft)
                if GuideStore.shared.currentStep?.expectedGesture == .tapOpenCredits {
                    GuideStore.shared.handleInteractiveGesture(.tapOpenCredits)
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        isExpanded.toggle()
                    }
                }
            } label: {
                headerContent
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home_openCreditsCard_toggle")
            .accessibilityValue(Text(isExpanded ? "Aperto" : "Chiuso"))

            if isExpanded {
                VStack(spacing: 10) {
                    ForEach(items) { item in
                        Button {
                            haptic(.soft)
                            onSelectSplit(item.splitId)
                        } label: {
                            creditRowCard(item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home_openCreditRow_\(item.expenseName)")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .transition(.opacity.combined(with: .move(edge: .top)))

                Rectangle()
                    .fill(DS.divider)
                    .frame(height: 1)
                    .padding(.horizontal, 14)

                HStack(spacing: DS.Space.s) {
                    Button {
                        haptic(.soft)
                        onShowPeople()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "person.2.fill")
                                .scaledFont(size: 12, weight: .semibold)
                            Text("Per persona")
                        }
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.accent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home_openCredits_perPerson")
                    Spacer(minLength: DS.Space.s)
                    Button {
                        haptic(.soft)
                        onSeeAll()
                    } label: {
                        HStack(spacing: 4) {
                            Text("Vedi tutti")
                            Image(systemName: "chevron.right")
                                .scaledFont(size: 11, weight: .semibold)
                        }
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.accent)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home_openCredits_seeAll")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(DS.planned.opacity(0.35), lineWidth: 1)
        )
        // S-91r: il buco del giro prende solo il blocco (senza i margini esterni della Home).
        .guideAnchor(.homeOpenCreditsCard, cornerRadius: 20, padding: 2)
        .padding(.horizontal, 16)
        .padding(.top, DS.Space.l)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home_openCreditsCard")
    }

    @ViewBuilder
    private var headerContent: some View {
        let iconBox = Image(systemName: "person.2.fill")
            .scaledFont(size: 16, weight: .semibold)
            .foregroundStyle(DS.plannedText)
            .frame(width: 40, height: 40)
            .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 13))
            .accessibilityHidden(true)

        let titleBlock = VStack(alignment: .leading, spacing: 2) {
            Text("Da recuperare")
                .font(DS.Typo.sectionTitle)
                .foregroundStyle(DS.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.7)
            Text(countSubtitle)
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .lineLimit(1)
        }

        let amountAndChevron = HStack(spacing: 8) {
            Text(money(totalRemaining))
                .font(DS.Typo.sectionTitle)
                .monospacedDigit()
                .foregroundStyle(DS.plannedText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("home_openCreditsCard_total")
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .scaledFont(size: 13, weight: .semibold)
                .foregroundStyle(DS.smoke)
                .accessibilityHidden(true)
        }

        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    HStack(spacing: DS.Space.m) {
                        iconBox
                        titleBlock
                    }
                    HStack {
                        Spacer()
                        amountAndChevron
                    }
                }
            } else {
                HStack(spacing: DS.Space.m) {
                    iconBox
                    titleBlock
                    Spacer(minLength: DS.Space.s)
                    amountAndChevron
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func creditRowCard(_ item: HomeOpenCreditItem) -> some View {
        let tint = CategoryTint.tint(for: item.categoryName)
        let barA11y = String(
            format: NSLocalizedString("split_received_of", comment: "Received X of O"),
            money(item.totalReceived),
            money(item.totalOwed)
        )
        let ofTotalText = String(
            format: NSLocalizedString("split_of_total", comment: "of total O"),
            money(item.totalOwed)
        )
        let subtitle = [item.expenseDate.dayMonthFormatted, item.pendingPeopleSummary]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        VStack(alignment: .leading, spacing: 10) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.expenseName)
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.ink)
                    Text(subtitle)
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(money(item.remaining))
                            .font(DS.Typo.rowAmount)
                            .foregroundStyle(DS.plannedText)
                        Text(ofTotalText)
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                    }
                }
            } else {
                HStack(spacing: DS.Space.m) {
                    Image(systemName: item.categorySymbol)
                        .font(DS.Typo.rowName)
                        .foregroundStyle(tint.foreground)
                        .frame(width: 38, height: 38)
                        .background(tint.background, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.expenseName)
                            .font(DS.Typo.rowName)
                            .foregroundStyle(DS.ink)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                            .lineLimit(1)
                    }

                    Spacer(minLength: DS.Space.s)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(money(item.remaining))
                            .font(DS.Typo.rowAmount)
                            .foregroundStyle(DS.plannedText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(ofTotalText)
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .layoutPriority(1)
                }
            }

            SplitProgressBar(
                style: .open(receivedFraction: item.receivedFraction),
                height: 5,
                accessibilityText: barA11y
            )
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.paper, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
