import SwiftUI
import SwiftData

/// Dettaglio completo di una spesa divisa / credito da recuperare (§6.4, mockup 07, casi 9–11, 33–34, 51, A14).
struct SplitDetailView: View {
    let splitId: UUID

    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Query(sort: [SortDescriptor(\Transaction.date, order: .reverse), SortDescriptor(\Transaction.createdAt, order: .reverse)]) private var transactions: [Transaction]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @AppStorage("hideBalance") private var hideBalance: Bool = false
    @AppStorage("currencyCode") private var currencyCode: String = "EUR"

    @State private var splitIndexCache = SplitIndexCache()
    @State private var showEditExpense = false
    @State private var paymentSheetParticipant: PaymentSheetTarget? = nil
    @State private var paymentToDelete: SplitPayment? = nil

    private struct PaymentSheetTarget: Identifiable {
        let id = UUID()
        let participantId: UUID?
    }

    private func money(_ value: Decimal) -> String {
        hideBalance ? "•••• \(Decimal.currencySymbol)" : value.currencyFormatted
    }

    private var split: Split? {
        splits.first { $0.id == splitId }
    }

    private func expense(for split: Split) -> Transaction? {
        transactions.first { $0.id == split.expenseTransactionId }
    }

    var body: some View {
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )

        Group {
            if let split, let expense = expense(for: split), let result = splitIndex.result(for: split.id) {
                detailList(split: split, expense: expense, result: result, splitIndex: splitIndex)
            } else {
                // §6.4 Orfani: se la spesa o lo split non esistono più il dettaglio si chiude subito.
                Color.clear
                    .background(DS.paper)
                    .onAppear { dismiss() }
            }
        }
        .background(DS.paper)
        .navigationTitle("Dettaglio credito")
        .navigationBarTitleDisplayMode(.inline)
        .themedNavBar()
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if let split, expense(for: split) != nil,
               let result = splitIndex.result(for: split.id),
               !result.isReadOnlyFuture {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Modifica") {
                        haptic(.soft)
                        FullAccessGate.run { showEditExpense = true }
                    }
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.accent)
                    .accessibilityIdentifier("btn_splitDetail_editTop")
                }
            }
        }
        .sheet(isPresented: $showEditExpense) {
            if let split, let expense = expense(for: split) {
                AddTransactionView(editing: expense)
            }
        }
        .sheet(item: $paymentSheetParticipant) { target in
            if let split, let expense = expense(for: split) {
                AddSplitPaymentSheet(
                    split: split,
                    expense: expense,
                    initialParticipantId: target.participantId
                )
            }
        }
        .alert(
            NSLocalizedString("Elimina", comment: "Delete alert title"),
            isPresented: Binding(
                get: { paymentToDelete != nil },
                set: { if !$0 { paymentToDelete = nil } }
            )
        ) {
            if let payment = paymentToDelete {
                Button("Elimina", role: .destructive) {
                    haptic(.medium)
                    SplitDeletion.deleteSplitPayment(
                        payment,
                        allPayments: splitPayments,
                        transactions: transactions,
                        context: context
                    )
                    paymentToDelete = nil
                }
                .accessibilityIdentifier("btn_splitDetail_confirmDeletePayment")
                Button("Annulla", role: .cancel) { paymentToDelete = nil }
            }
        } message: {
            if let payment = paymentToDelete {
                Text(
                    payment.kind == SplitLimits.paymentKindOffset
                        ? "split_delete_offset_message"
                        : "split_delete_money_payment_message"
                )
            }
        }
    }

    // MARK: - Main List

    static func transactionsById(_ transactions: [Transaction]) -> [UUID: Transaction] {
        Dictionary(transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func detailList(
        split: Split,
        expense: Transaction,
        result: SplitResult,
        splitIndex: SplitIndex
    ) -> some View {
        let paymentsForSplit = splitPayments
            .filter { $0.splitId == split.id }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date > rhs.date }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        let outcomeByPaymentId = Dictionary(result.paymentOutcomes.map { ($0.paymentId, $0) }, uniquingKeysWith: { first, _ in first })
        let txById = Self.transactionsById(transactions)
        let hasDuplicate = splitIndex.hasDuplicateSplits(forExpenseId: expense.id)
        let primarySplitId = splitIndex.primarySplitIdByExpenseId[expense.id]

        return ScrollViewReader { scrollProxy in
        List {
            // Testata
            headerCard(split: split, expense: expense, result: result)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(DS.paper)
                .listRowSeparator(.hidden)

            // Banner A14 / caso 51 / §4.2 / caso 34
            if result.isReadOnlyFuture {
                infoBanner(
                    icon: "lock.fill",
                    title: NSLocalizedString("split_future_readonly_title", comment: "Future version read-only banner"),
                    message: NSLocalizedString("split_future_readonly_message", comment: "Future version read-only message"),
                    tone: .neutral
                )
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(DS.paper)
                .listRowSeparator(.hidden)
            } else if hasDuplicate, let primaryId = primarySplitId {
                duplicateSplitBanner(expenseId: expense.id, keepingSplitId: primaryId)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(DS.paper)
                    .listRowSeparator(.hidden)
            }

            if !result.isValid && !result.isReadOnlyFuture {
                invalidSplitBanner()
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(DS.paper)
                    .listRowSeparator(.hidden)
            } else if result.hasExcess {
                infoBanner(
                    icon: "exclamationmark.triangle.fill",
                    title: NSLocalizedString("Ricevuto più del dovuto", comment: "Excess received banner title"),
                    message: String(
                        format: NSLocalizedString("split_excess_warning", comment: "Excess counted as income"),
                        money(result.totalExcess)
                    ),
                    tone: .amber
                )
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(DS.paper)
                .listRowSeparator(.hidden)
            }

            // PERSONE
            if result.isValid && !result.participants.isEmpty {
                let totalParts = result.participants.count + (split.includeMe ? 1 : 0)
                let modeLabel = split.mode == SplitLimits.modeEqual
                    ? String.localizedStringWithFormat(NSLocalizedString("split_detail_equal_parts", comment: "Equal parts count"), totalParts)
                    : String.localizedStringWithFormat(NSLocalizedString("split_detail_custom_parts", comment: "Custom parts count"), totalParts)

                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(format: NSLocalizedString("split_detail_people_header", comment: "People section header"), result.participants.count))
                                .textCase(.uppercase)
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(DS.smoke)
                                .tracking(1.1)
                            Text(modeLabel)
                                .font(DS.Typo.caption)
                                .foregroundStyle(DS.smoke)
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline) {
                            Text(String(format: NSLocalizedString("split_detail_people_header", comment: "People section header"), result.participants.count))
                                .textCase(.uppercase)
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(DS.smoke)
                                .tracking(1.1)
                            Spacer(minLength: 8)
                            Text(modeLabel)
                                .font(DS.Typo.caption)
                                .foregroundStyle(DS.smoke)
                                .lineLimit(1)
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 8, trailing: 20))
                .listRowBackground(DS.paper)
                .listRowSeparator(.hidden)

                VStack(spacing: 0) {
                    ForEach(Array(result.participants.enumerated()), id: \.element.id) { idx, participant in
                        participantRow(
                            participant,
                            split: split,
                            expense: expense,
                            result: result
                        )
                        if idx < result.participants.count - 1 {
                            Rectangle()
                                .fill(DS.divider)
                                .frame(height: 1)
                                .padding(.horizontal, 16)
                        }
                    }
                }
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(DS.fog.opacity(0.6)))
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(DS.paper)
                .listRowSeparator(.hidden)
            }

            // INCASSI REGISTRATI
            HStack(alignment: .firstTextBaseline) {
                Text(String(format: NSLocalizedString("split_detail_payments_header", comment: "Payments section header"), paymentsForSplit.count))
                    .textCase(.uppercase)
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(DS.smoke)
                    .tracking(1.1)
                Spacer(minLength: 8)
                if !paymentsForSplit.isEmpty && !result.isReadOnlyFuture {
                    Text("split_detail_swipe_delete")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .lineLimit(1)
                }
            }
            .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 8, trailing: 20))
            .listRowBackground(DS.paper)
            .listRowSeparator(.hidden)

            if paymentsForSplit.isEmpty {
                Text("split_detail_no_payments")
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(DS.paper)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(Array(paymentsForSplit.enumerated()), id: \.element.id) { index, payment in
                    let isFirst = index == 0
                    let isLast = index == paymentsForSplit.count - 1
                    paymentRow(
                        payment: payment,
                        outcome: outcomeByPaymentId[payment.id],
                        participants: result.participants,
                        txById: txById
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(
                        UnevenRoundedRectangle(
                            topLeadingRadius: isFirst ? 18 : 0,
                            bottomLeadingRadius: isLast ? 18 : 0,
                            bottomTrailingRadius: isLast ? 18 : 0,
                            topTrailingRadius: isFirst ? 18 : 0
                        )
                        .fill(DS.surface)
                        .padding(.horizontal, 16)
                    )
                    .listRowSeparator(isLast ? .hidden : .visible)
                    .listRowSeparatorTint(DS.divider)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if !result.isReadOnlyFuture {
                            Button {
                                haptic(.medium)
                                FullAccessGate.run { paymentToDelete = payment }
                            } label: {
                                Label("Elimina", systemImage: "trash")
                            }
                            .tint(.red)
                            .accessibilityIdentifier("btn_splitDetail_deletePayment")
                        }
                    }
                    .contextMenu {
                        if !result.isReadOnlyFuture {
                            Button(role: .destructive) {
                                haptic(.medium)
                                FullAccessGate.run { paymentToDelete = payment }
                            } label: {
                                Label("Elimina", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            // AZIONI IN FONDO
            if !result.isReadOnlyFuture {
                bottomActionsRow(split: split, result: result)
                    .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 24, trailing: 16))
                    .listRowBackground(DS.paper)
                    .listRowSeparator(.hidden)
            }

            Color.clear
                .frame(height: 24)
                .listRowBackground(DS.paper)
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("split_detail_list")
        .onChange(of: GuideStore.shared.requestedScrollNonce) { _, _ in
            if GuideStore.shared.requestedScrollAnchor == .splitDetailRegisterPaymentRow {
                withAnimation(.easeInOut(duration: 0.3)) {
                    scrollProxy.scrollTo(GuideAnchorID.splitDetailRegisterPaymentRow, anchor: .center)
                }
            }
        }
        }
    }

    // MARK: - Header Card (Mockup 07)

    @ViewBuilder
    private func headerCard(split: Split, expense: Transaction, result: SplitResult) -> some View {
        let tint = CategoryTint.tint(for: expense.category)
        let symbol = OverduePlannedMovements.resolvedCategorySymbol(for: expense)
        let accountName = expense.account?.name ?? ""
        let localizedCategory = NSLocalizedString(expense.category, comment: "")
        let subtitle = [expense.date.dayMonthFormatted, accountName, localizedCategory]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        let iconBg: Color = result.isReadOnlyFuture ? DS.divider : !result.isValid ? DS.dangerSoft : result.status == .archived ? DS.divider : tint.background
        let iconFg: Color = result.isReadOnlyFuture ? DS.smoke : !result.isValid ? DS.danger : result.status == .archived ? DS.smoke : tint.foreground

        let progressStyle: SplitProgressBar.Style = {
            switch result.status {
            case .archived: return .archived
            case .settled: return .settled
            case .open:
                let frac = result.totalOwed > 0 ? (result.totalReceived / result.totalOwed).asDouble : 0
                return .open(receivedFraction: frac)
            }
        }()

        let pct: Int = {
            guard result.isValid, result.totalOwed > 0 else { return 0 }
            if result.status == .settled { return 100 }
            let raw = (result.totalReceived / result.totalOwed * 100).asDouble
            return max(0, min(100, Int(raw.rounded())))
        }()

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .scaledFont(size: 18, weight: .medium)
                    .foregroundStyle(iconFg)
                    .frame(width: 44, height: 44)
                    .background(iconBg, in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(expense.name)
                        .font(DS.Typo.sectionTitle)
                        .foregroundStyle(DS.ink)
                        .lineLimit(2)
                        .accessibilityIdentifier("splitDetail_expenseName")
                    Text(subtitle)
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                }

                Spacer(minLength: 4)

                statusBadge(result: result)
            }

            // 3 KPI tiles
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    kpiTile(title: "split_detail_total_expense", value: money(result.expenseAmount), valueColor: DS.ink, identifier: "splitDetail_kpi_total")
                    kpiTile(title: "split_detail_your_share", value: money(result.countedExpense), valueColor: DS.ink, identifier: "splitDetail_kpi_share")
                    kpiTile(title: "Da recuperare", value: money(result.openCredit), valueColor: result.openCredit > 0 ? DS.plannedText : DS.smoke, identifier: "splitDetail_kpi_remaining")
                }
            } else {
                HStack(spacing: 8) {
                    kpiTile(title: "split_detail_total_expense", value: money(result.expenseAmount), valueColor: DS.ink, identifier: "splitDetail_kpi_total")
                    kpiTile(title: "split_detail_your_share", value: money(result.countedExpense), valueColor: DS.ink, identifier: "splitDetail_kpi_share")
                    kpiTile(title: "Da recuperare", value: money(result.openCredit), valueColor: result.openCredit > 0 ? DS.plannedText : DS.smoke, identifier: "splitDetail_kpi_remaining")
                }
            }

            if result.isValid {
                let barA11y = String(
                    format: NSLocalizedString("split_received_of", comment: "Received X of O"),
                    money(result.totalReceived),
                    money(result.totalOwed)
                )
                SplitProgressBar(style: progressStyle, height: 6, accessibilityText: barA11y)

                ViewThatFits(in: .horizontal) {
                    HStack {
                        receivedSummaryText(received: result.totalReceived, totalOwed: result.totalOwed)
                        Spacer(minLength: 8)
                        Text("\(pct)%")
                            .font(DS.Typo.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(result.status == .settled ? DS.accent : result.status == .archived ? DS.smoke : DS.plannedText)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        receivedSummaryText(received: result.totalReceived, totalOwed: result.totalOwed)
                        Text("\(pct)%")
                            .font(DS.Typo.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(result.status == .settled ? DS.accent : result.status == .archived ? DS.smoke : DS.plannedText)
                    }
                }
            }
        }
        .padding(16)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.fog.opacity(0.6)))
    }

    private func receivedSummaryText(received: Decimal, totalOwed: Decimal) -> some View {
        let receivedFormatted = money(received)
        let full = String(
            format: NSLocalizedString("split_received_of", comment: "Received X of O"),
            receivedFormatted,
            money(totalOwed)
        )
        var attributed = AttributedString(full)
        attributed.foregroundColor = DS.smoke
        if received > 0, let range = attributed.range(of: receivedFormatted) {
            attributed[range].foregroundColor = DS.accent
            attributed[range].inlinePresentationIntent = .stronglyEmphasized
        }
        return Text(attributed)
            .font(DS.Typo.caption)
            .monospacedDigit()
    }

    private func kpiTile(title: LocalizedStringKey, value: String, valueColor: Color, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(DS.Typo.rowAmount)
                .foregroundStyle(valueColor)
                .contentTransition(.numericText())
                .animation(Motion.draw, value: value)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.paper, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func statusBadge(result: SplitResult) -> some View {
        if result.isReadOnlyFuture {
            HStack(spacing: 4) {
                Image(systemName: "lock.fill")
                    .scaledFont(size: 10)
                    .accessibilityHidden(true)
                Text("split_future_readonly_title")
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.smoke)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(DS.divider, in: Capsule())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("splitDetail_statusBadge")
        } else if !result.isValid {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .scaledFont(size: 10)
                    .accessibilityHidden(true)
                Text("Da sistemare")
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.danger)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(DS.dangerSoft, in: Capsule())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("splitDetail_statusBadge")
        } else {
            switch result.status {
            case .open:
                Text("split_status_open")
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.plannedText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(DS.plannedSoft, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(DS.planned, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    )
                    .accessibilityIdentifier("splitDetail_statusBadge")
            case .settled:
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .scaledFont(size: 11)
                        .accessibilityHidden(true)
                    Text("Saldato")
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(DS.accentSoft, in: Capsule())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("splitDetail_statusBadge")
            case .archived:
                Text("Archiviato")
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.smoke)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(DS.divider, in: Capsule())
                    .accessibilityIdentifier("splitDetail_statusBadge")
            }
        }
    }

    // MARK: - Participant Row (Mockup 07)

    @ViewBuilder
    private func participantRow(
        _ participant: SplitParticipantResult,
        split: Split,
        expense: Transaction,
        result: SplitResult
    ) -> some View {
        let displayName = SplitDeletion.participantDisplayName(name: participant.name, order: participant.order)
        let avatarLabel: String = {
            let trimmed = participant.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let first = trimmed.first { return String(first).uppercased() }
            return "\(participant.order + 1)"
        }()
        let baseSubtitle = String(
            format: NSLocalizedString("split_person_owed_received", comment: "Owed X · Received Y"),
            money(participant.owed),
            money(participant.received)
        )
        let subtitle = participant.excess > 0
            ? "\(baseSubtitle) (+\(money(participant.excess)))"
            : baseSubtitle

        let statusPill = Group {
            if participant.isSettled {
                HStack(spacing: 4) {
                    Filling(value: 1, delay: 0.2) { drawn in
                        DrawnCheckShape().trim(from: 0, to: drawn)
                            .stroke(DS.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                    .frame(width: 11, height: 8)
                    .accessibilityHidden(true)
                    Text("Saldato")
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(DS.accentSoft, in: Capsule())
                .fixedSize()
            } else {
                Text(money(participant.remaining))
                    .font(DS.Typo.caption.weight(.semibold))
                    .monospacedDigit()
                    .rollingNumber(participant.remaining)
                    .foregroundStyle(DS.plannedText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(DS.plannedSoft, in: Capsule())
                    .fixedSize()
            }
        }

        VStack(alignment: .leading, spacing: 12) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text(avatarLabel)
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(participant.isSettled ? DS.accent : DS.plannedText)
                            .frame(width: 36, height: 36)
                            .background(participant.isSettled ? DS.accentSoft : DS.plannedSoft, in: RoundedRectangle(cornerRadius: 11))
                            .accessibilityHidden(true)
                        Text(displayName)
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.ink)
                    }
                    statusPill
                    Text(subtitle)
                        .font(DS.Typo.caption)
                        .monospacedDigit()
                        .foregroundStyle(DS.smoke)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Text(avatarLabel)
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(participant.isSettled ? DS.accent : DS.plannedText)
                        .frame(width: 36, height: 36)
                        .background(participant.isSettled ? DS.accentSoft : DS.plannedSoft, in: RoundedRectangle(cornerRadius: 11))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(displayName)
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.ink)
                        Text(subtitle)
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                    }

                    Spacer(minLength: 6)

                    statusPill
                }
            }

            if !result.isReadOnlyFuture && result.status != .archived {
                let firstUnsettledId = result.participants.first(where: { !$0.isSettled })?.id
                participantActions(participant: participant, displayName: displayName, split: split, expense: expense)
                    .modifier(ConditionalGuideAnchor(
                        enabled: participant.id == firstUnsettledId,
                        id: .splitDetailRegisterPaymentRow,
                        cornerRadius: 12,
                        padding: 6
                    ))
                    .id(participant.id == firstUnsettledId ? GuideAnchorID.splitDetailRegisterPaymentRow : nil)
            }
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("splitDetail_person_\(participant.order)")
    }

    @ViewBuilder
    private func participantActions(
        participant: SplitParticipantResult,
        displayName: String,
        split: Split,
        expense: Transaction
    ) -> some View {
        if !participant.isSettled {
            let recordButton = Button {
                haptic(.soft)
                FullAccessGate.run { paymentSheetParticipant = PaymentSheetTarget(participantId: participant.id) }
            } label: {
                Text("Registra incasso")
                    .font(DS.Typo.tabLabelActive)
                    .foregroundStyle(DS.onAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 36)
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                    .background(DS.accent, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("btn_splitDetail_recordPayment_\(participant.order)")

            let reminderButton = ShareLink(item: reminderMessage(name: displayName, expense: expense, remaining: participant.remaining)) {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.arrow.up")
                        .scaledFont(size: 11, weight: .medium)
                    Text("Promemoria")
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .font(DS.Typo.tabLabelActive)
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 9)
                .frame(minHeight: 36)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                .background(DS.paper, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DS.fog))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("btn_splitDetail_reminder_\(participant.order)")

            let markSettledButton = Button {
                haptic(.soft)
                setParticipantSettled(participant.id, settledAt: Date(), on: split)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                        .scaledFont(size: 11, weight: .semibold)
                    Text("Segna saldato")
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .font(DS.Typo.tabLabelActive)
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 9)
                .frame(minHeight: 36)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                .background(DS.paper, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DS.fog))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("btn_splitDetail_markSettled_\(participant.order)")

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    recordButton
                    reminderButton
                    markSettledButton
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        recordButton
                        reminderButton
                        markSettledButton
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            recordButton
                            reminderButton
                        }
                        markSettledButton
                    }
                }
            }
        } else if participant.settledAt != nil {
            Button {
                haptic(.soft)
                setParticipantSettled(participant.id, settledAt: nil, on: split)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.counterclockwise")
                        .scaledFont(size: 11, weight: .medium)
                    Text("Riapri")
                }
                .font(DS.Typo.caption.weight(.medium))
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(DS.paper, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DS.fog))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("btn_splitDetail_reopenPerson_\(participant.order)")
        }
    }

    // MARK: - Payment Row (Mockup 07)

    @ViewBuilder
    private func paymentRow(
        payment: SplitPayment,
        outcome: SplitPaymentOutcome?,
        participants: [SplitParticipantResult],
        txById: [UUID: Transaction]
    ) -> some View {
        let isOffset = payment.kind == SplitLimits.paymentKindOffset
        let linkedTx = payment.transactionId.flatMap { txById[$0] }
        let payerName: String = {
            if let pid = payment.participantId,
               let p = participants.first(where: { $0.id == pid }) {
                return SplitDeletion.participantDisplayName(name: p.name, order: p.order)
            }
            return NSLocalizedString("Altri incassi", comment: "Unassigned payment")
        }()
        let placeName = isOffset
            ? NSLocalizedString("Compensato", comment: "Offset payment")
            : (linkedTx?.account?.name ?? NSLocalizedString("Conto", comment: "Account fallback"))
        let title = "\(payerName) · \(placeName)"
        let kindLabel = isOffset
            ? NSLocalizedString("Compensato", comment: "Offset payment")
            : NSLocalizedString("split_payment_income_row", comment: "Income movement label")
        let dateStr = payment.date.formatted(date: .abbreviated, time: .omitted)
        let displayAmount = outcome?.effectiveAmount ?? linkedTx?.amount ?? payment.amount
        let isEffective = outcome?.isEffective ?? (displayAmount > 0)
        let excess = outcome?.excess ?? .zero

        HStack(alignment: .center, spacing: 12) {
            Image(systemName: isOffset ? "arrow.left.arrow.right" : "arrow.uturn.down")
                .scaledFont(size: 14, weight: .semibold)
                .foregroundStyle(isOffset || !isEffective ? DS.smoke : DS.accent)
                .frame(width: 38, height: 38)
                .background(isOffset || !isEffective ? DS.divider : DS.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(DS.Typo.rowName)
                    .foregroundStyle(isEffective ? DS.ink : DS.smoke)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                Text("\(dateStr) · \(kindLabel)")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                if !isEffective {
                    Text("split_payment_ignored_note")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.plannedText)
                }
                if excess > 0 {
                    Text(String(format: NSLocalizedString("split_payment_excess_badge", comment: "Excess badge"), money(excess)))
                        .font(DS.Typo.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(DS.plannedText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 8))
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 6)

            Text("+\(money(displayAmount))")
                .font(DS.Typo.rowAmount)
                .foregroundStyle(isOffset || !isEffective ? DS.smoke : DS.accent)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("splitDetail_payment_\(payment.id.uuidString)")
    }

    // MARK: - Bottom Actions (Mockup 07)

    @ViewBuilder
    private func bottomActionsRow(split: Split, result: SplitResult) -> some View {
        if !result.isValid {
            Button {
                haptic(.soft)
                FullAccessGate.run { showEditExpense = true }
            } label: {
                Text("Sistema")
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(DS.accent, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("btn_splitDetail_fixBottom")
        } else {
            let hasManualSettled = result.participants.contains { $0.settledAt != nil }
            let editBtn = actionTile(
                title: "Modifica",
                symbol: "pencil",
                background: DS.surface,
                foreground: DS.ink,
                border: DS.fog,
                identifier: "btn_splitDetail_edit"
            ) {
                FullAccessGate.run { showEditExpense = true }
            }

            let buttons: [AnyView] = {
                switch result.status {
                case .open:
                    return [
                        AnyView(actionTile(
                            title: "Saldato",
                            symbol: "checkmark",
                            background: DS.accentSoft,
                            foreground: DS.accent,
                            border: nil,
                            identifier: "btn_splitDetail_settleAll"
                        ) {
                            markAllRemainingSettled(on: split, result: result)
                        }),
                        AnyView(actionTile(
                            title: "Archivia",
                            symbol: "archivebox",
                            background: DS.surface,
                            foreground: DS.ink,
                            border: DS.fog,
                            identifier: "btn_splitDetail_archive"
                        ) {
                            setArchived(true, on: split)
                        }),
                        AnyView(editBtn)
                    ]
                case .settled:
                    var list: [AnyView] = []
                    if hasManualSettled {
                        list.append(AnyView(actionTile(
                            title: "Riapri",
                            symbol: "arrow.counterclockwise",
                            background: DS.surface,
                            foreground: DS.ink,
                            border: DS.fog,
                            identifier: "btn_splitDetail_reopen"
                        ) {
                            reopenAllManualSettled(on: split)
                        }))
                    }
                    list.append(AnyView(actionTile(
                        title: "Archivia",
                        symbol: "archivebox",
                        background: DS.surface,
                        foreground: DS.ink,
                        border: DS.fog,
                        identifier: "btn_splitDetail_archive"
                    ) {
                        setArchived(true, on: split)
                    }))
                    list.append(AnyView(editBtn))
                    return list
                case .archived:
                    return [
                        AnyView(actionTile(
                            title: "Ripristina",
                            symbol: "arrow.uturn.left",
                            background: DS.accentSoft,
                            foreground: DS.accent,
                            border: nil,
                            identifier: "btn_splitDetail_restore"
                        ) {
                            setArchived(false, on: split)
                        }),
                        AnyView(editBtn)
                    ]
                }
            }()

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    ForEach(buttons.indices, id: \.self) { idx in
                        buttons[idx]
                    }
                }
            } else {
                HStack(spacing: 10) {
                    ForEach(buttons.indices, id: \.self) { idx in
                        buttons[idx]
                    }
                }
            }
        }
    }

    private func actionTile(
        title: LocalizedStringKey,
        symbol: String,
        background: Color,
        foreground: Color,
        border: Color?,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            haptic(.soft)
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .scaledFont(size: 13, weight: .semibold)
                Text(title)
                    .font(DS.Typo.secondary.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.horizontal, 8)
            .background(background, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                if let border {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(border)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Banners (A14, Caso 51, §4.2, Caso 34)

    private enum BannerTone { case amber, danger, neutral }

    private func infoBanner(icon: String, title: String, message: String, tone: BannerTone) -> some View {
        let bg: Color = tone == .amber ? DS.plannedSoft : tone == .danger ? DS.dangerSoft : DS.surface
        let fg: Color = tone == .amber ? DS.plannedText : tone == .danger ? DS.danger : DS.smoke
        let border: Color = tone == .amber ? DS.planned.opacity(0.4) : tone == .danger ? DS.danger.opacity(0.4) : DS.fog

        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .scaledFont(size: 14, weight: .semibold)
                .foregroundStyle(fg)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(fg)
                Text(message)
                    .font(DS.Typo.caption)
                    .foregroundStyle(fg)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bg, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(border))
    }

    private func duplicateSplitBanner(expenseId: UUID, keepingSplitId: UUID) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(DS.danger)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Da sistemare")
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.danger)
                    Text("split_duplicate_message")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.danger)
                }
            }
            Button {
                haptic(.medium)
                SplitDeletion.deleteDuplicateSplits(
                    forExpenseId: expenseId,
                    keepingSplitId: keepingSplitId,
                    splits: splits,
                    payments: splitPayments,
                    context: context
                )
            } label: {
                Text("Elimina duplicato")
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.danger)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DS.danger.opacity(0.4)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("btn_splitDetail_deleteDuplicate")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.danger.opacity(0.4)))
    }

    private func invalidSplitBanner() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(DS.danger)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Da sistemare")
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(DS.danger)
                    Text("split_invalid_message")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.danger)
                }
            }
            Button {
                haptic(.soft)
                FullAccessGate.run { showEditExpense = true }
            } label: {
                Text("Sistema")
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.danger)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DS.danger.opacity(0.4)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("btn_splitDetail_fix")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.danger.opacity(0.4)))
    }

    // MARK: - Mutations (§5)

    private func setArchived(_ archived: Bool, on split: Split) {
        guard FullAccessGate.allowWrite() else { return }
        split.archivedAt = archived ? Date() : nil
        context.safeSave()
    }

    private func setParticipantSettled(_ participantId: UUID, settledAt: Date?, on split: Split) {
        guard FullAccessGate.allowWrite() else { return }
        guard var list = split.decodedParticipants,
              let idx = list.firstIndex(where: { $0.id == participantId }) else { return }
        list[idx].settledAt = settledAt
        split.setParticipants(list)
        context.safeSave()
    }

    private func markAllRemainingSettled(on split: Split, result: SplitResult) {
        guard FullAccessGate.allowWrite() else { return }
        guard var list = split.decodedParticipants else { return }
        let remainingIds = Set(result.participants.filter { $0.remaining > 0 }.map(\.id))
        let now = Date()
        for idx in list.indices where remainingIds.contains(list[idx].id) {
            list[idx].settledAt = now
        }
        split.setParticipants(list)
        context.safeSave()
    }

    private func reopenAllManualSettled(on split: Split) {
        guard FullAccessGate.allowWrite() else { return }
        guard var list = split.decodedParticipants else { return }
        for idx in list.indices where list[idx].settledAt != nil {
            list[idx].settledAt = nil
        }
        split.setParticipants(list)
        context.safeSave()
    }

    /// Testo condivisione promemoria singolo (§6.7): include sempre l'importo reale (azione esplicita).
    private func reminderMessage(name: String, expense: Transaction, remaining: Decimal) -> String {
        let dateText = expense.date.formatted(.dateTime.day().month(.twoDigits))
        return String(
            format: NSLocalizedString("split_share_single_reminder", comment: "Single credit share reminder"),
            name,
            expense.name,
            dateText,
            remaining.currencyFormatted
        )
    }
}
