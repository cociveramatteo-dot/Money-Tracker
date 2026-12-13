import SwiftUI

/// Contenuto del filtro «Da rimborsare» in Movimenti (progetto S-80 §6.2, mockup 10):
/// segmento Aperti · Saldati · Archiviati, barra «Da recuperare» con «Per persona» e lista delle spese divise.
/// Tutti i numeri arrivano da `SplitIndex.creditList` (nessun calcolo nella vista).
struct SplitCreditsFilterView: View {
    let splitIndex: SplitIndex
    let expensesById: [UUID: Transaction]
    let query: String
    let hideBalance: Bool
    @Binding var segment: SplitCreditSegment
    let onSelectSplit: (UUID) -> Void
    let onShowPeople: () -> Void
    var onEdit: ((Transaction) -> Void)? = nil
    var onDelete: ((Transaction) -> Void)? = nil
    var onToggleDone: ((Transaction) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// R-12: «Pianificato / Conferma» disponibile solo per spese NON fisse.
    static func canTogglePlanned(isFixed: Bool) -> Bool {
        !isFixed
    }

    private func money(_ value: Decimal) -> String {
        hideBalance ? "•••• \(Decimal.currencySymbol)" : value.currencyFormatted
    }

    var body: some View {
        let expenseInfo = expensesById.mapValues {
            SplitCreditExpenseInfo(id: $0.id, name: $0.name, date: $0.date, createdAt: $0.createdAt)
        }
        let list = splitIndex.creditList(segment: segment, expenses: expenseInfo, query: query)
        let rows: [(SplitResult, Transaction)] = list.results.compactMap { res in
            guard let tx = expensesById[res.expenseTransactionId] else { return nil }
            return (res, tx)
        }

        List {
            Section {
                segmentPicker(list: list)
                    .listRowInsets(EdgeInsets(top: DS.Space.xs, leading: 16, bottom: DS.Space.m, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                if segment == .open, list.openTotal > 0 {
                    totalBanner(list.openTotal)
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: DS.Space.m, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if rows.isEmpty {
                    EmptyStateView(
                        icon: "person.2",
                        title: segment == .open && query.isEmpty ? "guide_empty_splits_open_title" : emptyTitle,
                        subtitle: segment == .open && query.isEmpty ? "guide_empty_splits_open_body" : "split_filter_empty_subtitle"
                    )
                    .padding(.top, DS.Space.xl)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }

            if !rows.isEmpty {
                Section {
                    ForEach(Array(rows.enumerated()), id: \.element.0.splitId) { offset, pair in
                        let result = pair.0
                        let expense = pair.1
                        let isFirst = offset == 0
                        let isLast = offset == rows.count - 1
                        let allowPlanToggle = Self.canTogglePlanned(isFixed: expense.isFixed) && onToggleDone != nil

                        row(expense)
                            .padding(.horizontal, 14)
                            .contentShape(Rectangle())
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("splitFilter_row_\(expense.name)")
                            .onTapGesture {
                                haptic(.soft)
                                onSelectSplit(result.splitId)
                            }
                            .alignmentGuide(.listRowSeparatorLeading) { _ in 14 }
                            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                            .listRowBackground(
                                UnevenRoundedRectangle(
                                    topLeadingRadius: isFirst ? 20 : 0,
                                    bottomLeadingRadius: isLast ? 20 : 0,
                                    bottomTrailingRadius: isLast ? 20 : 0,
                                    topTrailingRadius: isFirst ? 20 : 0
                                )
                                .fill(DS.surface)
                                .padding(.horizontal, 16)
                            )
                            .listRowSeparatorTint(DS.divider)
                            .listRowSeparator(isLast ? .hidden : .visible, edges: .bottom)
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                if allowPlanToggle, let onToggleDone {
                                    Button {
                                        haptic(.soft)
                                        FullAccessGate.run { onToggleDone(expense) }
                                    } label: {
                                        Label(
                                            expense.isDone ? "Pianificato" : "Conferma",
                                            systemImage: expense.isDone ? "clock" : "checkmark.circle.fill"
                                        )
                                    }
                                    .tint(expense.isDone ? DS.smoke : DS.accent)
                                    .accessibilityIdentifier("btn_splitFilterToggleDone")
                                }
                                if expense.isFixed, let onEdit {
                                    Button {
                                        haptic(.soft)
                                        FullAccessGate.run { onEdit(expense) }
                                    } label: {
                                        Label("Modifica", systemImage: "pencil")
                                    }
                                    .tint(DS.ink)
                                    .accessibilityIdentifier("btn_splitFilterEdit")
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                if let onDelete {
                                    Button {
                                        haptic(.medium)
                                        FullAccessGate.run { onDelete(expense) }
                                    } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                    .tint(.red)
                                    .accessibilityIdentifier("btn_splitFilterDelete")
                                }
                                if !expense.isFixed, let onEdit {
                                    Button {
                                        haptic(.soft)
                                        FullAccessGate.run { onEdit(expense) }
                                    } label: {
                                        Label("Modifica", systemImage: "pencil")
                                    }
                                    .tint(DS.ink)
                                    .accessibilityIdentifier("btn_splitFilterEdit")
                                }
                            }
                            .contextMenu {
                                if let onEdit {
                                    Button {
                                        haptic(.soft)
                                        FullAccessGate.run { onEdit(expense) }
                                    } label: {
                                        Label("Modifica", systemImage: "pencil")
                                    }
                                    .accessibilityIdentifier("btn_splitFilterEdit")
                                }
                                if allowPlanToggle, let onToggleDone {
                                    Button {
                                        haptic(.soft)
                                        FullAccessGate.run { onToggleDone(expense) }
                                    } label: {
                                        Label(
                                            expense.isDone ? "Pianificato" : "Conferma",
                                            systemImage: expense.isDone ? "clock" : "checkmark.circle.fill"
                                        )
                                    }
                                    .accessibilityIdentifier("btn_splitFilterToggleDone")
                                }
                                if let onDelete {
                                    Button(role: .destructive) {
                                        haptic(.medium)
                                        FullAccessGate.run { onDelete(expense) }
                                    } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                    .accessibilityIdentifier("btn_splitFilterDelete")
                                }
                            }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .contentMargins(.bottom, 110, for: .scrollContent)
        .accessibilityIdentifier("splitFilter_scroll")
    }

    private var emptyTitle: LocalizedStringKey {
        switch segment {
        case .open: return "split_filter_empty_open"
        case .settled: return "split_filter_empty_settled"
        case .archived: return "split_filter_empty_archived"
        }
    }

    // MARK: - Segmento

    private func segmentTitle(_ value: SplitCreditSegment, count: Int) -> String {
        let base: String
        switch value {
        case .open: base = NSLocalizedString("Aperti", comment: "Open credits segment")
        case .settled: base = NSLocalizedString("Saldati", comment: "Settled credits segment")
        case .archived: base = NSLocalizedString("Archiviati", comment: "Archived credits segment")
        }
        return value == segment && count > 0 ? "\(base) · \(count)" : base
    }

    private func segmentPicker(list: SplitCreditList) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4))
            : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            ForEach(SplitCreditSegment.allCases, id: \.self) { value in
                let isSelected = value == segment
                Button {
                    haptic(.soft)
                    segment = value // senza animazione sulla lista
                } label: {
                    Text(segmentTitle(value, count: list.count(value)))
                        .font(DS.Typo.secondary.weight(isSelected ? .semibold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? DS.ink : DS.smoke)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(
                            isSelected ? DS.surface : Color.clear,
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .animation(.easeInOut(duration: 0.15), value: segment)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier("splitFilter_segment_\(value.rawValue)")
            }
        }
        .padding(4)
        .background(DS.fog.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Barra totale

    private func totalBanner(_ total: Decimal) -> some View {
        let amount = VStack(alignment: .leading, spacing: 2) {
            Text("Da recuperare")
                .textCase(.uppercase)
                .font(DS.Typo.caption.weight(.semibold))
                .tracking(1.0)
                .foregroundStyle(DS.plannedText)
            Text(money(total))
                .font(DS.Typo.heroAmountXs)
                .tracking(DS.Typo.heroAmountXsTracking)
                .foregroundStyle(DS.plannedText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("splitFilter_total")
        }
        let peopleButton = Button {
            haptic(.soft)
            onShowPeople()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "person.2.fill")
                    .scaledFont(size: 13, weight: .semibold)
                Text("Per persona")
                    .font(DS.Typo.secondary.weight(.semibold))
                Image(systemName: "chevron.right")
                    .scaledFont(size: 11, weight: .semibold)
            }
            .foregroundStyle(DS.accent)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("splitFilter_perPerson")

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Space.m) { amount; peopleButton }
            } else {
                HStack(alignment: .center, spacing: DS.Space.m) {
                    amount
                    Spacer(minLength: DS.Space.s)
                    peopleButton
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(DS.planned.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("splitFilter_banner")
    }

    // MARK: - Righe

    private func row(_ expense: Transaction) -> some View {
        MovementRow(
            name: expense.name,
            metadata: expense.date.dayMonthFormatted,
            amount: money(expense.amount),
            categoryName: expense.category,
            categorySymbol: OverduePlannedMovements.resolvedCategorySymbol(for: expense),
            kind: .expense,
            isPlanned: !expense.isDone,
            compact: true,
            splitPresentation: MovementRow.SplitPresentation.make(for: expense, splitIndex: splitIndex, money: money)
        )
    }
}
