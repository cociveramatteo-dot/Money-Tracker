import SwiftUI
import SwiftData

// MARK: - RecurringSeriesDetailView
//
// Sheet di dettaglio per una serie ricorrente: card riassuntiva + storico completo
// delle occorrenze. Ha un proprio @Query così si aggiorna da solo dopo modifica o
// cancellazione, senza binding da far tornare indietro a TransactionsView.

struct RecurringSeriesDetailView: View {
    let seriesID: String

    @Query(sort: [SortDescriptor(\Transaction.date, order: .reverse), SortDescriptor(\Transaction.createdAt, order: .reverse)]) private var all: [Transaction]
    @Query private var rules: [RecurringRule]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hideBalance") private var hideBalance: Bool = false
    @AppStorage("currencyCode") private var currencyCode: String = "EUR"

    @State private var editing: Transaction? = nil
    @State private var recurrenceSelection: RecurrenceSelection? = nil
    @State private var pendingSplitDeletion: SplitDeletion.PendingConfirmation? = nil
    @State private var pendingDelete: DeleteConfirmationItem? = nil
    @State private var splitIndexCache = SplitIndexCache()

    private var series: RecurringSeries? {
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: all,
            currencyCode: currencyCode
        )
        return SplitConsumers.habits(from: all, splitIndex: splitIndex).first { $0.id == seriesID }
    }

    var body: some View {
        // Calcolata una sola volta per render: `series` ricalcola il rilevamento
        // su tutte le transazioni (RecurringSeriesDetector.detect), quindi va
        // riusata invece di essere riletta più volte nella stessa `body`.
        let series = self.series
        return NavigationStack {
            Group {
                if let series {
                    List {
                        Section {
                            RecurringSeriesCard(series: series)
                                .padding(.horizontal, DS.Layout.margin)
                                .padding(.vertical, DS.Space.m)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(DS.paper)
                                .listRowSeparator(.hidden)
                        }
                        let rowLookup = SplitDeletion.makeRowLookup(
                            splits: splits,
                            payments: splitPayments,
                            transactions: all
                        )
                        Section {
                            ForEach(series.occurrences.sortedForDisplay()) { t in
                                let needsConfirm = rowLookup.requiresConfirmation(for: t.id)
                                MovementRow(
                                    name: t.name,
                                    metadata: [NSLocalizedString(t.category, comment: ""), t.account?.name ?? "", t.date.dayMonthFormatted]
                                        .filter { !$0.isEmpty }.joined(separator: " · "),
                                    amount: t.amount.currencyFormatted(hidden: hideBalance),
                                    categoryName: t.category,
                                    categorySymbol: t.categoryIcon.isEmpty ? DS.categoryIcon(for: t.category) : t.categoryIcon,
                                    kind: t.isTransfer ? .transfer : t.transactionType == .entrata ? .income : .expense,
                                    isPlanned: !t.isDone
                                )
                                .padding(.horizontal, DS.Layout.margin)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    FullAccessGate.run {
                                        if let selection = RecurrenceSelection.resolve(t, rules: rules) {
                                            recurrenceSelection = selection
                                        } else {
                                            editing = t
                                        }
                                    }
                                }
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(DS.surface)
                                .listRowSeparatorTint(DS.divider)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button {
                                        haptic(.medium)
                                        FullAccessGate.run {
                                            if let selection = RecurrenceSelection.resolve(t, rules: rules) {
                                                recurrenceSelection = selection
                                            } else if rowLookup.requiresConfirmation(for: t.id) {
                                                deleteTransaction(t)
                                            } else {
                                                pendingDelete = .transaction(t, hideBalance: hideBalance) {
                                                    deleteTransaction(t)
                                                }
                                            }
                                        }
                                    } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                    .tint(.red)
                                }
                            }
                        } header: {
                            SectionLabel(text: "Storico")
                                .padding(.horizontal, DS.Layout.margin)
                                .padding(.bottom, DS.Space.xs)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(DS.paper)
                                .listRowInsets(EdgeInsets())
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.hidden)
                } else {
                    EmptyStateView(
                        icon: "arrow.triangle.2.circlepath",
                        title: "Serie eliminata",
                        subtitle: "Tutte le occorrenze di questo pagamento ricorrente sono state cancellate."
                    )
                    .onAppear { dismiss() }
                }
            }
            .background(DS.paper)
            .navigationTitle(series?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fine") { dismiss() }
                        .scaledFont(size: 15, weight: .medium)
                        .foregroundStyle(DS.ink)
                }
            }
            .sheet(item: $editing) { AddTransactionView(editing: $0) }
            .sheet(item: $recurrenceSelection) { RecurrenceEditorView(selection: $0) }
            .splitDeletionDialogs(
                pending: $pendingSplitDeletion,
                splits: splits,
                payments: splitPayments,
                transactions: all,
                hideBalance: hideBalance
            )
            .deleteConfirmationAlert($pendingDelete)
        }
    }

    private func deleteTransaction(_ t: Transaction) {
        SplitDeletion.requestOrDeleteTransaction(
            t,
            splits: splits,
            payments: splitPayments,
            transactions: all,
            currencyCode: currencyCode,
            context: context,
            pendingConfirmation: $pendingSplitDeletion
        )
    }
}
