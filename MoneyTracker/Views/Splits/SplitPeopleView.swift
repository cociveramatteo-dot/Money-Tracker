import SwiftData
import SwiftUI

/// Testo dei promemoria da condividere (progetto S-80 §6.7). Contiene sempre l'importo reale:
/// la condivisione è un'azione esplicita; l'anteprima a video usa invece `money` oscurato.
enum SplitShareText {
    struct Line: Equatable {
        let expenseName: String
        let expenseDate: Date
        let remaining: Decimal
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.twoDigits))
    }

    /// Una spesa → testo singolo; più spese → elenco puntato e totale.
    static func message(personName: String, lines: [Line], money: (Decimal) -> String) -> String {
        guard let first = lines.first else { return "" }
        if lines.count == 1 {
            return String(
                format: NSLocalizedString("split_share_single_reminder", comment: "Single credit share reminder"),
                personName,
                first.expenseName,
                shortDate(first.expenseDate),
                money(first.remaining)
            )
        }
        let total = lines.reduce(Decimal.zero) { $0 + $1.remaining }
        let bullets = lines.map { line in
            String(
                format: NSLocalizedString("split_share_multi_line", comment: "Bullet line: expense (date): amount"),
                line.expenseName,
                shortDate(line.expenseDate),
                money(line.remaining)
            )
        }
        .joined(separator: "\n")
        return String(
            format: NSLocalizedString("split_share_multi_reminder", comment: "Multiple credits share reminder"),
            personName,
            money(total),
            bullets
        )
    }
}

/// Riepilogo «Per persona» dei crediti aperti (progetto S-80 §6.6, mockup 09).
/// Raggruppa per nome normalizzato tramite `SplitIndex.personSummaries()`; le persone senza nome restano per spesa.
struct SplitPeopleView: View {
    /// Apre il dettaglio credito nello stack del chiamante (una sola destinazione per stack).
    let onSelectSplit: (UUID) -> Void

    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Query private var transactions: [Transaction]
    @AppStorage("hideBalance") private var hideBalance: Bool = false
    @AppStorage("currencyCode") private var currencyCode: String = "EUR"
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var splitIndexCache = SplitIndexCache()
    @State private var expandedId: String?
    @State private var didSetDefaultExpansion = false

    private func money(_ value: Decimal) -> String {
        hideBalance ? "•••• \(Decimal.currencySymbol)" : value.currencyFormatted
    }

    var body: some View {
        let index = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        let expenseIds = Set(index.primarySplitIdByExpenseId.keys)
        let expensesById = Dictionary(
            transactions.lazy.filter { expenseIds.contains($0.id) }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        // Solo crediti la cui spesa esiste (orfani esclusi, A10).
        let summaries = index.personSummaries().compactMap { summary -> SplitPersonSummary? in
            let items = summary.items.filter { expensesById[$0.expenseTransactionId] != nil }
            guard !items.isEmpty else { return nil }
            return SplitPersonSummary(
                id: summary.id,
                displayName: summary.displayName,
                isNamed: summary.isNamed,
                totalRemaining: items.reduce(Decimal.zero) { $0 + $1.remaining },
                items: items
            )
        }
        let named = summaries.filter(\.isNamed)
        let unnamed = summaries.filter { !$0.isNamed }

        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                if summaries.isEmpty {
                    EmptyStateView(
                        icon: "person.2",
                        title: "split_people_empty_title",
                        subtitle: "split_people_empty_subtitle"
                    )
                    .padding(.top, DS.Space.xxl)
                } else {
                    heroCard(summaries: summaries)

                    if !named.isEmpty {
                        SectionLabel(text: "split_people_grouped_header")
                            .padding(.top, DS.Space.s)
                            .padding(.horizontal, 4)
                        ForEach(named, id: \.id) { summary in
                            namedCard(summary, expensesById: expensesById)
                        }
                    }

                    if !unnamed.isEmpty {
                        SectionLabel(text: "split_people_unnamed_header")
                            .padding(.top, DS.Space.s)
                            .padding(.horizontal, 4)
                        ForEach(unnamed, id: \.id) { summary in
                            unnamedCard(summary, expensesById: expensesById)
                        }
                    }

                    previewBox(summaries: summaries, expensesById: expensesById)
                        .padding(.top, DS.Space.s)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, DS.Space.s)
            .padding(.bottom, DS.Space.xxl)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("splitPeople_scroll")
        .navigationTitle("Per persona")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(DS.paper, for: .navigationBar)
        .onAppear {
            guard !didSetDefaultExpansion else { return }
            didSetDefaultExpansion = true
            expandedId = named.first?.id
        }
    }

    // MARK: - Hero

    private func heroCard(summaries: [SplitPersonSummary]) -> some View {
        let total = summaries.reduce(Decimal.zero) { $0 + $1.totalRemaining }
        let splitCount = Set(summaries.flatMap { $0.items.map(\.splitId) }).count
        let peopleText = String.localizedStringWithFormat(
            NSLocalizedString("split_people_count", comment: "N people"), summaries.count
        )
        let creditsText = String.localizedStringWithFormat(
            NSLocalizedString("split_open_expenses_count", comment: "N open expenses"), splitCount
        )
        let amount = VStack(alignment: .leading, spacing: 4) {
            Text("split_people_total_title")
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.heroSecondary)
            Text(money(total))
                .font(DS.Typo.heroAmount)
                .tracking(DS.Typo.heroAmountTracking)
                .foregroundStyle(DS.heroPlanned)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("splitPeople_total")
        }
        let counts = VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
            Text(peopleText)
                .font(DS.Typo.rowName.weight(.semibold))
                .foregroundStyle(DS.heroText)
            Text(creditsText)
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.heroSecondary)
        }
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Space.m) { amount; counts }
            } else {
                HStack(alignment: .center, spacing: DS.Space.m) {
                    amount
                    Spacer(minLength: DS.Space.s)
                    counts
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.hero, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("splitPeople_hero")
    }

    // MARK: - Card con nome (raggruppata)

    private func namedCard(_ summary: SplitPersonSummary, expensesById: [UUID: Transaction]) -> some View {
        let isExpanded = expandedId == summary.id
        let lines = shareLines(summary, expensesById: expensesById)
        let singleItemDetail: String? = {
            guard !isExpanded, summary.items.count == 1, let item = summary.items.first,
                  let expense = expensesById[item.expenseTransactionId] else { return nil }
            return "\(expense.name) · \(expense.date.dayMonthFormatted)"
        }()

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: DS.Space.m) {
                Button {
                    haptic(.soft)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        expandedId = isExpanded ? nil : summary.id
                    }
                } label: {
                    HStack(alignment: .center, spacing: DS.Space.m) {
                        avatar(text: String(summary.displayName.prefix(1)).uppercased(), named: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(summary.displayName)
                                .font(DS.Typo.sectionTitle)
                                .foregroundStyle(DS.ink)
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                            owesText(name: summary.displayName, total: summary.totalRemaining, count: summary.items.count)
                                .font(DS.Typo.secondary)
                                .foregroundStyle(DS.smoke)
                                .fixedSize(horizontal: false, vertical: true)
                            if let singleItemDetail {
                                Text(singleItemDetail)
                                    .font(DS.Typo.caption)
                                    .foregroundStyle(DS.smoke)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityValue(Text(isExpanded ? "Aperto" : "Chiuso"))
                .accessibilityIdentifier("splitPeople_person_\(summary.displayName)")

                shareButton(personName: summary.displayName, lines: lines, identifier: "btn_splitPeople_share_\(summary.displayName)")
            }

            if isExpanded {
                Rectangle().fill(DS.divider).frame(height: 1)
                VStack(spacing: 10) {
                    ForEach(summary.items, id: \.self) { item in
                        if let expense = expensesById[item.expenseTransactionId] {
                            itemRow(item, expense: expense)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(isExpanded ? DS.planned.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private func itemRow(_ item: SplitPersonCreditItem, expense: Transaction) -> some View {
        let tint = CategoryTint.tint(for: expense.category)
        let subtitle = String(
            format: NSLocalizedString("split_people_item_subtitle", comment: "date · expense X"),
            expense.date.dayMonthFormatted,
            money(expense.amount)
        )
        return Button {
            haptic(.soft)
            onSelectSplit(item.splitId)
        } label: {
            HStack(spacing: DS.Space.m) {
                if !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: OverduePlannedMovements.resolvedCategorySymbol(for: expense))
                        .font(DS.Typo.rowName)
                        .foregroundStyle(tint.foreground)
                        .frame(width: 38, height: 38)
                        .background(tint.background, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(expense.name)
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.ink)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    Text(subtitle)
                        .font(DS.Typo.caption)
                        .monospacedDigit()
                        .foregroundStyle(DS.smoke)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(money(item.remaining))
                            .font(DS.Typo.rowAmount)
                            .foregroundStyle(DS.plannedText)
                    }
                }
                Spacer(minLength: DS.Space.s)
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(money(item.remaining))
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(DS.plannedText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Image(systemName: "chevron.right")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(DS.smoke)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .background(DS.paper, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("splitPeople_item_\(expense.name)")
    }

    // MARK: - Card senza nome (per spesa)

    private func unnamedCard(_ summary: SplitPersonSummary, expensesById: [UUID: Transaction]) -> some View {
        let item = summary.items[0]
        let expense = expensesById[item.expenseTransactionId]
        let displayName = SplitDeletion.participantDisplayName(name: "", order: item.participantOrder)
        let avatarText = String(format: NSLocalizedString("split_person_avatar", comment: "P%d"), item.participantOrder + 1)
        let subtitle = expense.map { "\($0.name) · \($0.date.dayMonthFormatted)" } ?? ""

        return HStack(alignment: .center, spacing: DS.Space.m) {
            Button {
                haptic(.soft)
                onSelectSplit(item.splitId)
            } label: {
                HStack(alignment: .center, spacing: DS.Space.m) {
                    avatar(text: avatarText, named: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName)
                            .font(DS.Typo.sectionTitle)
                            .foregroundStyle(DS.ink)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(DS.Typo.secondary)
                            .foregroundStyle(DS.smoke)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                        if dynamicTypeSize.isAccessibilitySize {
                            Text(money(item.remaining))
                                .font(DS.Typo.rowAmount)
                                .foregroundStyle(DS.plannedText)
                        }
                    }
                    Spacer(minLength: DS.Space.s)
                    if !dynamicTypeSize.isAccessibilitySize {
                        Text(money(item.remaining))
                            .font(DS.Typo.sectionTitle)
                            .monospacedDigit()
                            .foregroundStyle(DS.plannedText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("splitPeople_unnamed_\(item.participantOrder)_\(expense?.name ?? "")")

            shareButton(
                personName: displayName,
                lines: shareLines(summary, expensesById: expensesById),
                identifier: "btn_splitPeople_share_unnamed_\(item.participantOrder)"
            )
        }
        .padding(14)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Anteprima promemoria

    @ViewBuilder
    private func previewBox(summaries: [SplitPersonSummary], expensesById: [UUID: Transaction]) -> some View {
        let target = summaries.first { $0.id == expandedId } ?? summaries.first
        if let target {
            let name = target.isNamed
                ? target.displayName
                : SplitDeletion.participantDisplayName(name: "", order: target.items.first?.participantOrder ?? 0)
            let text = SplitShareText.message(
                personName: name,
                lines: shareLines(target, expensesById: expensesById),
                money: money
            )
            Text("\(Text("split_people_preview_label").bold()) «\(text)»")
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(DS.fog, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                )
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("splitPeople_preview")
        }
    }

    // MARK: - Helpers

    private func shareLines(_ summary: SplitPersonSummary, expensesById: [UUID: Transaction]) -> [SplitShareText.Line] {
        summary.items.compactMap { item in
            guard let expense = expensesById[item.expenseTransactionId] else { return nil }
            return SplitShareText.Line(expenseName: expense.name, expenseDate: expense.date, remaining: item.remaining)
        }
    }

    private func shareButton(personName: String, lines: [SplitShareText.Line], identifier: String) -> some View {
        // Il testo condiviso contiene sempre l'importo reale (§6.7), anche con «oscura importi» acceso.
        let message = SplitShareText.message(personName: personName, lines: lines) { $0.currencyFormatted }
        return ShareLink(item: message) {
            Image(systemName: "square.and.arrow.up")
                .scaledFont(size: 16, weight: .semibold)
                .foregroundStyle(DS.accent)
                .frame(width: 48, height: 48)
                .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 14))
        }
        .accessibilityLabel(Text("Promemoria"))
        .accessibilityIdentifier(identifier)
    }

    private func avatar(text: String, named: Bool) -> some View {
        Text(text)
            .font(DS.Typo.sectionTitle)
            .foregroundStyle(named ? DS.plannedText : DS.smoke)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 48, height: 48)
            .background(named ? DS.plannedSoft : DS.paper, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }

    private func owesText(name: String, total: Decimal, count: Int) -> Text {
        let amount = money(total)
        let format = NSLocalizedString("split_person_owes_count", comment: "%1$@ owes you %2$@ on %3$d expenses")
        let full = String.localizedStringWithFormat(format, name, amount, count)
        var attributed = AttributedString(full)
        if let range = attributed.range(of: amount) {
            attributed[range].foregroundColor = DS.plannedText
            attributed[range].font = DS.Typo.secondary.weight(.semibold)
        }
        return Text(attributed)
    }
}
