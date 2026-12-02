import SwiftData
import SwiftUI

/// «Segna come da rimborsare» (progetto S-80 §6.2): divide una spesa già salvata riusando `SplitEditor`.
/// Crea solo lo `Split` (nessun campo nuovo su `Transaction`, A1); il movimento resta invariato.
struct MarkForReimbursementSheet: View {
    let transaction: Transaction

    @Query private var splits: [Split]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hideBalance") private var hideBalance: Bool = false

    @State private var draft = SplitEditorDraft()
    @State private var didPrepareDraft = false
    @State private var showSaveError = false

    private var currencyCode: String { Decimal.activeCurrencyCode }

    private var evaluation: SplitEditorEvaluation {
        draft.evaluate(
            amount: transaction.amount,
            expenseId: transaction.id,
            expenseDate: transaction.date,
            isDone: transaction.isDone,
            templateId: transaction.templateId,
            recurringFrequency: transaction.recurringFrequency,
            existingSplit: nil,
            payments: [],
            transactions: [],
            currencyCode: currencyCode
        )
    }

    /// Ricontrollo al salvataggio: un altro dispositivo potrebbe aver diviso la spesa nel frattempo.
    private var isStillEligible: Bool {
        let index = SplitSnapshotAdapter.buildIndex(
            splits: splits.filter { $0.expenseTransactionId == transaction.id },
            payments: [],
            transactions: [transaction],
            currencyCode: currencyCode
        )
        return index.canMarkForReimbursement(transaction)
    }

    private var isSaveDisabled: Bool {
        evaluation.validationKey != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    expenseHeader

                    SplitEditor(
                        draft: $draft,
                        amount: transaction.amount,
                        expenseId: transaction.id,
                        expenseDate: transaction.date,
                        isDone: transaction.isDone,
                        templateId: transaction.templateId,
                        recurringFrequency: transaction.recurringFrequency,
                        existingSplit: nil,
                        payments: [],
                        transactions: [],
                        currencyCode: currencyCode,
                        recentNames: AddTransactionView.recentParticipantNames(from: splits, limit: 8),
                        onRemoveDivision: {}
                    )

                    VStack(spacing: DS.Space.s) {
                        PrimaryButton(title: "split_save") { save() }
                            .disabled(isSaveDisabled)
                            .accessibilityIdentifier("btn_saveMarkReimbursement")
                        if let validationKey = evaluation.validationKey {
                            Text(String(
                                format: NSLocalizedString("split_save_blocked", comment: ""),
                                NSLocalizedString(validationKey, comment: "")
                            ))
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(DS.danger)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .accessibilityIdentifier("markReimbursement_saveBlocked")
                        }
                    }
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.top, DS.Space.l)
                .padding(.bottom, DS.Space.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DS.paper)
            .accessibilityIdentifier("markReimbursement_sheet")
            .navigationTitle("Segna come da rimborsare")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Annulla") { dismiss() }
                        .accessibilityIdentifier("btn_cancelMarkReimbursement")
                }
            }
            .alert("split_mark_error_title", isPresented: $showSaveError) {
                Button("OK", role: .cancel) { dismiss() }
            } message: {
                Text("split_mark_error_message")
            }
            .onAppear(perform: prepareDraftIfNeeded)
        }
    }

    private var expenseHeader: some View {
        let tint = CategoryTint.tint(for: transaction.category)
        let amountText = hideBalance ? "•••• \(Decimal.currencySymbol)" : transaction.amount.currencyFormatted
        let subtitle = [NSLocalizedString(transaction.category, comment: ""), transaction.date.dayMonthFormatted]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return HStack(spacing: DS.Space.m) {
            Image(systemName: OverduePlannedMovements.resolvedCategorySymbol(for: transaction))
                .font(DS.Typo.rowName)
                .foregroundStyle(tint.foreground)
                .frame(width: 42, height: 42)
                .background(tint.background, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.name)
                    .font(DS.Typo.rowName)
                    .foregroundStyle(DS.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
            Spacer(minLength: DS.Space.s)
            Text("−\(amountText)")
                .font(DS.Typo.rowAmount)
                .foregroundStyle(DS.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(14)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("markReimbursement_expense")
    }

    private func prepareDraftIfNeeded() {
        guard !didPrepareDraft else { return }
        didPrepareDraft = true
        // Come nel form (§6.1): «Quota a testa» precompilata in parti uguali.
        draft.quotaText = SplitMath.computeEqualShares(
            expenseAmount: transaction.amount,
            participantCount: draft.participants.count,
            includeMe: draft.includeMe,
            currencyCode: currencyCode
        ).participantShares.first?.editableString ?? ""
    }

    private func save() {
        guard FullAccessGate.allowWrite() else { return }
        guard !isSaveDisabled else { return }
        guard isStillEligible else {
            showSaveError = true
            return
        }
        let participants = draft.participants.enumerated().map { index, participant in
            SplitParticipant(
                id: participant.id,
                name: String(participant.name
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(SplitLimits.maxParticipantNameLength)),
                owed: draft.mode == SplitLimits.modeCustom ? Decimal.parseAmount(participant.owedText) : nil,
                settledAt: participant.settledAt,
                order: index
            )
        }
        let split = Split(
            id: draft.id,
            expenseTransactionId: transaction.id,
            mode: draft.mode,
            includeMe: draft.includeMe,
            participants: participants
        )
        context.insert(split)
        guard context.safeSave() else {
            context.delete(split)
            showSaveError = true
            return
        }
        haptic(.success)
        dismiss()
    }
}
