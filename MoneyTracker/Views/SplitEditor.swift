import SwiftUI

struct SplitEditorParticipant: Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String = ""
    var owedText: String = ""
    var settledAt: Date? = nil
}

struct SplitEditorDraft: Equatable {
    var id: UUID = UUID()
    var mode: String = SplitLimits.modeEqual
    var includeMe = true
    var quotaText = ""
    var participants = [SplitEditorParticipant(), SplitEditorParticipant()]
    var couldNotLoadExistingParticipants = false

    static func load(_ split: Split) -> SplitEditorDraft? {
        guard let participants = split.decodedParticipants else { return nil }
        return SplitEditorDraft(
            id: split.id,
            mode: split.mode,
            includeMe: split.includeMe,
            quotaText: "",
            participants: participants.map {
                SplitEditorParticipant(
                    id: $0.id,
                    name: $0.name,
                    owedText: $0.owed?.editableString ?? "",
                    settledAt: $0.settledAt
                )
            }
        )
    }

    func evaluate(
        amount: Decimal?,
        expenseId: UUID,
        expenseDate: Date,
        isDone: Bool,
        templateId: String,
        recurringFrequency: String,
        existingSplit: Split?,
        payments: [SplitPayment],
        transactions: [Transaction],
        currencyCode: String
    ) -> SplitEditorEvaluation {
        let expenseAmount = amount ?? 0
        let splitId = existingSplit?.id ?? id
        let draftParticipants = participants
        let participantSnapshots = draftParticipants.enumerated().map { index, participant in
            SplitParticipantSnapshot(
                id: participant.id,
                name: participant.name,
                owed: mode == SplitLimits.modeCustom ? Decimal.parseAmount(participant.owedText) : nil,
                settledAt: participant.settledAt,
                order: index
            )
        }
        let equalShares = SplitMath.computeEqualShares(
            expenseAmount: expenseAmount,
            participantCount: draftParticipants.count,
            includeMe: includeMe,
            currencyCode: currencyCode
        ).participantShares
        let requestedOwed = mode == SplitLimits.modeEqual
            ? equalShares.reduce(0, +)
            : draftParticipants.reduce(Decimal.zero) { total, participant in
                total + (Decimal.parseAmount(participant.owedText) ?? 0)
            }
        let split = SplitSnapshot(
            id: splitId,
            expenseTransactionId: expenseId,
            mode: mode,
            includeMe: includeMe,
            participantsJSON: SplitParticipantCodec.encode(participantSnapshots),
            createdAt: existingSplit?.createdAt ?? Date()
        )
        let expense = SplitTxSnapshot(
            id: expenseId,
            amount: expenseAmount,
            type: TransactionType.uscita.rawValue,
            date: expenseDate,
            isDone: isDone,
            templateId: templateId,
            recurringFrequency: recurringFrequency
        )
        let paymentSnapshots = payments.map(SplitSnapshotAdapter.snapshot(of:))
        let paymentTransactionIds = Set(paymentSnapshots.compactMap(\.transactionId))
        var transactionSnapshots = Dictionary(
            transactions
                .filter { paymentTransactionIds.contains($0.id) }
                .map { ($0.id, SplitSnapshotAdapter.snapshot(of: $0)) },
            uniquingKeysWith: { first, _ in first }
        )
        transactionSnapshots[expenseId] = expense
        var usedMoneyTransactionIds: Set<UUID> = []
        let result = SplitMath.evaluate(
            split: split,
            payments: paymentSnapshots,
            transactionsById: transactionSnapshots,
            scale: SplitMath.fractionDigits(forCurrencyCode: currencyCode),
            usedMoneyTransactionIds: &usedMoneyTransactionIds
        )
        let existingIndex = existingSplit.map {
            SplitSnapshotAdapter.buildIndex(
                splits: [$0],
                payments: payments,
                transactions: transactions,
                currencyCode: currencyCode
            )
        }
        let existingResult = existingIndex?.result(for: splitId)
        let participantReceived = Dictionary(
            (existingResult?.participants ?? []).map { ($0.id, $0.received) },
            uniquingKeysWith: { first, _ in first }
        )
        let invalidParticipants: [(Int, SplitEditorParticipant)] = mode == SplitLimits.modeCustom
            ? draftParticipants.enumerated().filter { _, participant in
                guard let owed = Decimal.parseAmount(participant.owedText) else { return true }
                return owed < 0 || owed > SplitLimits.maxAmount
            }
            : []
        let invalidCustomQuote = !invalidParticipants.isEmpty
        let sumExceeded = expenseAmount > 0 && requestedOwed > expenseAmount
        let validationKey: String?
        let secondaryValidationKey: String?
        if couldNotLoadExistingParticipants {
            validationKey = "split_error_invalid_quote"
            secondaryValidationKey = nil
        } else if amount == nil || expenseAmount <= 0 || expenseAmount > SplitLimits.maxAmount {
            validationKey = "split_error_missing_expense"
            secondaryValidationKey = nil
        } else if draftParticipants.count + (includeMe ? 1 : 0) < 2 {
            validationKey = "split_error_min_people"
            secondaryValidationKey = nil
        } else if invalidCustomQuote {
            validationKey = "split_error_invalid_quote"
            secondaryValidationKey = sumExceeded ? "split_error_sum_exceeds" : nil
        } else if sumExceeded {
            validationKey = "split_error_sum_exceeds"
            secondaryValidationKey = nil
        } else if !result.isValid {
            validationKey = "split_error_invalid_quote"
            secondaryValidationKey = nil
        } else {
            validationKey = nil
            secondaryValidationKey = nil
        }
        var validationMessages: [String] = []
        if couldNotLoadExistingParticipants {
            validationMessages.append(NSLocalizedString("split_error_invalid_quote", comment: ""))
        } else if amount == nil || expenseAmount <= 0 || expenseAmount > SplitLimits.maxAmount {
            validationMessages.append(NSLocalizedString("split_error_missing_expense", comment: ""))
        } else if draftParticipants.count + (includeMe ? 1 : 0) < 2 {
            validationMessages.append(NSLocalizedString("split_error_min_people", comment: ""))
        } else {
            if sumExceeded {
                let excess = requestedOwed - expenseAmount
                validationMessages.append(
                    String(
                        format: NSLocalizedString("split_error_sum_exceeds_detail", comment: ""),
                        excess.currencyFormatted,
                        requestedOwed.currencyFormatted,
                        expenseAmount.currencyFormatted
                    )
                )
            }
            for (index, participant) in invalidParticipants {
                let name = participant.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let displayName = name.isEmpty
                    ? String(format: NSLocalizedString("split_person_placeholder", comment: ""), index + 1)
                    : name
                validationMessages.append(
                    String(
                        format: NSLocalizedString("split_error_invalid_quote_detail", comment: ""),
                        displayName
                    )
                )
            }
            if !result.isValid && validationMessages.isEmpty {
                validationMessages.append(NSLocalizedString("split_error_invalid_quote", comment: ""))
            }
        }
        return SplitEditorEvaluation(
            result: result,
            validationKey: validationKey,
            secondaryValidationKey: secondaryValidationKey,
            requestedOwed: requestedOwed,
            requestedUserShare: max(0, expenseAmount - requestedOwed),
            received: existingResult?.totalReceived ?? 0,
            receivedByParticipant: participantReceived,
            validationMessages: validationMessages
        )
    }
}

struct SplitEditorEvaluation {
    let result: SplitResult
    let validationKey: String?
    let secondaryValidationKey: String?
    let requestedOwed: Decimal
    let requestedUserShare: Decimal
    let received: Decimal
    let receivedByParticipant: [UUID: Decimal]
    let validationMessages: [String]
}

struct SplitEditor: View {
    @Binding var draft: SplitEditorDraft
    let amount: Decimal?
    let expenseId: UUID
    let expenseDate: Date
    let isDone: Bool
    let templateId: String
    let recurringFrequency: String
    let existingSplit: Split?
    let payments: [SplitPayment]
    let transactions: [Transaction]
    let currencyCode: String
    let recentNames: [String]
    let onRemoveDivision: () -> Void

    @FocusState private var focusedParticipant: UUID?
    @FocusState private var owedParticipant: UUID?
    @FocusState private var quotaIsFocused: Bool
    @State private var participantRemovalError = ""

    private var evaluation: SplitEditorEvaluation {
        draft.evaluate(
            amount: amount,
            expenseId: expenseId,
            expenseDate: expenseDate,
            isDone: isDone,
            templateId: templateId,
            recurringFrequency: recurringFrequency,
            existingSplit: existingSplit,
            payments: payments,
            transactions: transactions,
            currencyCode: currencyCode
        )
    }

    private var equalShares: [Decimal] {
        guard let amount else { return [] }
        return SplitMath.computeEqualShares(
            expenseAmount: amount,
            participantCount: draft.participants.count,
            includeMe: draft.includeMe,
            currencyCode: currencyCode
        ).participantShares
    }

    private var equalShareText: String {
        equalShares.first.map(localizedAmountText) ?? ""
    }

    private var quotaTextBinding: Binding<String> {
        Binding(
            get: {
                guard !quotaIsFocused,
                      let amount = Decimal.parseAmount(draft.quotaText) else {
                    return draft.quotaText
                }
                return localizedAmountText(amount)
            },
            set: { draft.quotaText = $0 }
        )
    }

    private func localizedAmountText(_ amount: Decimal) -> String {
        let digits = SplitMath.fractionDigits(forCurrencyCode: currencyCode)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        return formatter.string(from: amount as NSDecimalNumber) ?? amount.editableString
    }

    private var totalPeople: Int { draft.participants.count + (draft.includeMe ? 1 : 0) }
    private var minimumPeople: Int { draft.includeMe ? 2 : 1 }
    private var duplicateNames: Bool {
        let names = draft.participants.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map(SplitIndex.normalizePersonName)
        return Set(names).count != names.count
    }
    private var userShareDescription: String {
        guard draft.includeMe else {
            return NSLocalizedString("split_user_not_included", comment: "")
        }
        guard draft.mode == SplitLimits.modeEqual else {
            return NSLocalizedString("split_user_share_auto", comment: "")
        }
        let remainder = max(0, evaluation.result.userShare - (equalShares.first ?? 0))
        return String(
            format: NSLocalizedString("split_user_remainder", comment: ""),
            remainder.currencyFormatted
        )
    }

    private var availableRecentNames: [String] {
        let entered = Set(
            draft.participants
                .map { SplitIndex.normalizePersonName($0.name) }
                .filter { !$0.isEmpty }
        )
        return recentNames
            .filter { !entered.contains(SplitIndex.normalizePersonName($0)) }
            .prefix(3)
            .map { $0 }
    }

    var body: some View {
        let result = evaluation.result
        let hasError = evaluation.validationKey != nil
        let expenseAmount = amount ?? 0
        let exceedsExpense = expenseAmount > 0 && evaluation.requestedOwed > expenseAmount
        let shareToDisplay = exceedsExpense ? expenseAmount : evaluation.requestedUserShare

        VStack(alignment: .leading, spacing: DS.Space.l) {
            HStack(alignment: .center, spacing: DS.Space.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exceedsExpense ? "split_summary_exceeds" : "split_summary_receivable")
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(hasError ? DS.danger : DS.plannedText)
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text((hasError ? evaluation.requestedOwed : result.openCredit).currencyFormatted)
                        .font(DS.Typo.heroAmountSm)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .foregroundStyle(hasError ? DS.danger : DS.plannedText)
                        .accessibilityIdentifier("split_receivable_amount")
                }
                Spacer(minLength: DS.Space.xs)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(exceedsExpense ? "split_summary_expense_total" : "split_summary_effective")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .layoutPriority(1)
                    Text(shareToDisplay.currencyFormatted)
                        .font(DS.Typo.rowAmount)
                        .lineLimit(1)
                        .foregroundStyle(DS.ink)
                        .accessibilityIdentifier("split_user_share")
                }
            }
            .padding(DS.Space.l)
            .background(hasError ? DS.dangerSoft : DS.plannedSoft, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(hasError ? DS.danger.opacity(0.5) : DS.planned.opacity(0.5)))
            .guideAnchor(.addTxSplitEditorArea, cornerRadius: 16, padding: 6)

            if evaluation.received > 0 {
                Text(String(format: NSLocalizedString("split_already_received", comment: ""), evaluation.received.currencyFormatted))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .accessibilityIdentifier("split_already_received")
            }

            if draft.mode == SplitLimits.modeCustom {
                HStack(alignment: .center, spacing: DS.Space.m) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("split_custom_shares")
                            .font(DS.Typo.rowName)
                            .foregroundStyle(DS.ink)
                        Text(String(format: NSLocalizedString("split_custom_summary", comment: ""), evaluation.requestedOwed.currencyFormatted, evaluation.requestedUserShare.currencyFormatted))
                            .font(DS.Typo.secondary)
                            .foregroundStyle(DS.smoke)
                    }
                    Spacer(minLength: DS.Space.s)
                    Button {
                        draft.mode = SplitLimits.modeEqual
                        draft.quotaText = equalShareText
                    } label: {
                        Label("split_equal_parts", systemImage: "arrow.counterclockwise")
                            .font(DS.Typo.secondary.weight(.semibold))
                            .foregroundStyle(DS.accent)
                            .padding(.horizontal, DS.Space.m)
                            .frame(minHeight: 40)
                            .background(DS.accentSoft, in: Capsule())
                    }
                    .accessibilityIdentifier("btn_split_equal_parts")
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("split_include_me").font(DS.Typo.rowName).foregroundStyle(DS.ink)
                    Text(userShareDescription)
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                }
                Spacer()
                Toggle("", isOn: $draft.includeMe)
                    .tint(DS.ink)
                    .labelsHidden()
                    .accessibilityIdentifier("split_include_me")
                    .onChange(of: draft.includeMe) { _, _ in
                        if draft.mode == SplitLimits.modeEqual { draft.quotaText = equalShareText }
                    }
            }
            .padding(.vertical, 2)

            ThinDivider()

            HStack(alignment: .center, spacing: DS.Space.s) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("split_people").font(DS.Typo.rowName).foregroundStyle(DS.ink)
                    Text(peopleSummary).font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                }
                Spacer(minLength: 4)
                HStack(spacing: DS.Space.xs) {
                    stepperButton("minus", id: "split_people_decrement", enabled: totalPeople > minimumPeople) {
                        removeLastParticipant()
                    }
                    Text("\(totalPeople)")
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(DS.ink)
                        .frame(minWidth: 28)
                        .accessibilityIdentifier("split_people_count")
                    stepperButton("plus", id: "split_people_increment", enabled: totalPeople < SplitLimits.maxParticipants) {
                        addParticipant()
                    }
                }
                .padding(4)
                .background(DS.paper, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.fog))
            }

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("split_per_person")
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.ink)
                    if draft.mode == SplitLimits.modeCustom {
                        Text("split_customized_for_person")
                            .font(DS.Typo.secondary)
                            .foregroundStyle(DS.smoke)
                    }
                }
                Spacer()
                if draft.mode == SplitLimits.modeEqual || quotaIsFocused {
                    HStack(spacing: 4) {
                        TextField("0", text: quotaTextBinding)
                            .font(DS.Typo.rowAmount)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numbersAndPunctuation)
                            .focused($quotaIsFocused)
                            .submitLabel(.done)
                            .onSubmit { quotaIsFocused = false }
                            .accessibilityIdentifier("tf_split_quota")
                        Text(Double.currencySymbol)
                            .font(DS.Typo.rowAmount)
                            .foregroundStyle(DS.smoke)
                    }
                        .padding(.horizontal, DS.Space.m)
                        .frame(minWidth: 104, minHeight: 44)
                        .background(DS.paper, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.fog))
                } else {
                    Text("split_customized_badge")
                        .font(DS.Typo.rowName.weight(.medium))
                        .foregroundStyle(DS.plannedText)
                        .padding(.horizontal, DS.Space.m)
                        .frame(minHeight: 44)
                        .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DS.planned))
                }
            }

            ThinDivider()

            VStack(spacing: DS.Space.s) {
                ForEach(Array(draft.participants.enumerated()), id: \.element.id) { index, participant in
                    participantRow(index: index, participant: participant, sumExceeded: exceedsExpense)
                }
            }

            if !duplicateNames,
               evaluation.validationKey == nil,
               evaluation.secondaryValidationKey == nil,
               !availableRecentNames.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DS.Space.s) {
                        Text("split_recent_names").font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                        ForEach(availableRecentNames, id: \.self) { name in
                            Button {
                                let target = focusedParticipant ?? draft.participants.first(where: { $0.name.isEmpty })?.id
                                if let target, let index = draft.participants.firstIndex(where: { $0.id == target }) {
                                    draft.participants[index].name = name
                                }
                            } label: {
                                Text(name)
                                    .font(DS.Typo.secondary)
                                    .foregroundStyle(DS.smoke)
                                    .padding(.horizontal, DS.Space.m)
                                    .frame(minHeight: 36)
                                    .background(DS.paper, in: Capsule())
                                    .overlay(Capsule().strokeBorder(DS.fog, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                            }
                            .accessibilityIdentifier("split_recent_\(name)")
                        }
                    }
                }
            }

            if duplicateNames {
                notice("split_duplicate_names", color: DS.plannedText, border: DS.planned, background: DS.plannedSoft, icon: "exclamationmark.triangle.fill")
                    .accessibilityIdentifier("split_duplicate_warning")
            }

            if !participantRemovalError.isEmpty {
                Text(participantRemovalError)
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.danger)
                    .accessibilityIdentifier("split_remove_participant_blocked")
            }

            if !evaluation.validationMessages.isEmpty {
                noticeMessages(evaluation.validationMessages, color: DS.danger, border: DS.danger, background: DS.dangerSoft, icon: "exclamationmark.triangle.fill")
                    .accessibilityIdentifier("split_validation_error")
            } else if let validationKey = evaluation.validationKey {
                notice(validationKey, color: DS.danger, border: DS.danger, background: DS.dangerSoft, icon: "exclamationmark.triangle.fill")
                    .accessibilityIdentifier("split_validation_error")
            }

            if result.totalExcess > 0 {
                Text(String(format: NSLocalizedString("split_excess_warning", comment: ""), result.totalExcess.currencyFormatted))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.plannedText)
                    .accessibilityIdentifier("split_excess_warning")
            }

            if existingSplit != nil {
                Button(action: onRemoveDivision) {
                    Label("split_remove_division", systemImage: "trash")
                        .font(DS.Typo.secondary.weight(.medium))
                        .foregroundStyle(DS.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("btn_remove_split")
            }
        }
        .padding(DS.Space.l)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.fog))
        .onAppear {
            if draft.mode == SplitLimits.modeEqual && draft.quotaText.isEmpty {
                draft.quotaText = equalShareText
            }
        }
        .onChange(of: amount) { _, _ in
            if draft.mode == SplitLimits.modeEqual { draft.quotaText = equalShareText }
        }
        .onChange(of: draft.participants.count) { _, _ in
            if draft.mode == SplitLimits.modeEqual { draft.quotaText = equalShareText }
        }
        .onChange(of: quotaIsFocused) { wasFocused, isFocused in
            guard wasFocused, !isFocused, draft.mode == SplitLimits.modeEqual else { return }
            let amount = Decimal.parseAmount(draft.quotaText) ?? 0
            guard amount != equalShares.first else { draft.quotaText = equalShareText; return }
            draft.mode = SplitLimits.modeCustom
            draft.quotaText = localizedAmountText(amount)
            for index in draft.participants.indices {
                draft.participants[index].owedText = localizedAmountText(amount)
            }
        }
        .onChange(of: owedParticipant) { previous, current in
            guard let previous, previous != current,
                  let index = draft.participants.firstIndex(where: { $0.id == previous }),
                  let amount = Decimal.parseAmount(draft.participants[index].owedText),
                  amount >= 0,
                  amount <= SplitLimits.maxAmount else { return }
            draft.participants[index].owedText = localizedAmountText(amount)
        }
    }

    private var peopleSummary: String {
        if draft.includeMe {
            String.localizedStringWithFormat(NSLocalizedString("split_people_with_me", comment: ""), draft.participants.count)
        } else {
            String.localizedStringWithFormat(NSLocalizedString("split_people_without_me", comment: ""), draft.participants.count)
        }
    }

    private func participantRow(index: Int, participant: SplitEditorParticipant, sumExceeded: Bool) -> some View {
        let invalidOwed = isInvalidOwed(participant.owedText)
        let parsedOwed = Decimal.parseAmount(participant.owedText)
        let exceedsOwed = draft.mode == SplitLimits.modeCustom && sumExceeded && (parsedOwed ?? 0) > 0
        let hasOwedError = invalidOwed || exceedsOwed
        let showCurrencySymbol = draft.mode == SplitLimits.modeEqual || !invalidOwed || parsedOwed != nil
        let duplicateName = isDuplicateName(participant)
        let trimmedName = participant.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let avatarText = trimmedName.first.map { String($0).uppercased() }
            ?? String(format: NSLocalizedString("split_person_avatar", comment: ""), index + 1)

        return HStack(spacing: DS.Space.s) {
            Text(avatarText)
                .font(DS.Typo.secondary.weight(.semibold))
                .foregroundStyle(duplicateName ? DS.plannedText : DS.accent)
                .frame(width: 42, height: 42)
                .background(duplicateName ? DS.plannedSoft : DS.accentSoft, in: RoundedRectangle(cornerRadius: 12))
            TextField(
                String(format: NSLocalizedString("split_person_placeholder", comment: ""), index + 1),
                text: binding(for: participant.id, keyPath: \.name)
            )
            .font(DS.Typo.rowName)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .padding(.horizontal, DS.Space.m)
            .frame(minHeight: 48)
            .background(DS.paper, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(duplicateName ? DS.planned : DS.fog))
            .focused($focusedParticipant, equals: participant.id)
            .submitLabel(.done)
            .onSubmit { focusedParticipant = nil }
            .accessibilityIdentifier("tf_split_person_\(index)")

            HStack(spacing: 3) {
                TextField(
                    "0",
                    text: draft.mode == SplitLimits.modeEqual
                        ? .constant(equalShares.indices.contains(index)
                            ? localizedAmountText(equalShares[index])
                            : "")
                        : binding(for: participant.id, keyPath: \.owedText)
                )
                .font(DS.Typo.rowAmount)
                .foregroundStyle(hasOwedError ? DS.danger : DS.ink)
                .multilineTextAlignment(.trailing)
                .keyboardType(.numbersAndPunctuation)
                .focused($owedParticipant, equals: participant.id)
                .submitLabel(.done)
                .onSubmit { owedParticipant = nil }
                .disabled(draft.mode == SplitLimits.modeEqual)
                .accessibilityIdentifier("tf_split_owed_\(index)")
                if showCurrencySymbol {
                    Text(Double.currencySymbol)
                        .font(DS.Typo.secondary)
                        .foregroundStyle(hasOwedError ? DS.danger : DS.smoke)
                }
            }
            .padding(.horizontal, DS.Space.s)
            .frame(width: 102, height: 48)
            .background(hasOwedError ? DS.dangerSoft : DS.paper, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(
                hasOwedError ? DS.danger
                    : draft.mode == SplitLimits.modeCustom ? DS.planned
                    : DS.fog
            ))
            .onChange(of: participant.owedText) { _, _ in
                if draft.mode == SplitLimits.modeEqual { draft.mode = SplitLimits.modeCustom }
            }
        }
    }

    private func binding(
        for id: UUID,
        keyPath: WritableKeyPath<SplitEditorParticipant, String>
    ) -> Binding<String> {
        Binding(
            get: { draft.participants.first(where: { $0.id == id })?[keyPath: keyPath] ?? "" },
            set: { value in
                guard let index = draft.participants.firstIndex(where: { $0.id == id }) else { return }
                draft.participants[index][keyPath: keyPath] = String(value.prefix(keyPath == \.name ? SplitLimits.maxParticipantNameLength : 32))
                if keyPath == \.owedText { draft.mode = SplitLimits.modeCustom }
            }
        )
    }

    private func isInvalidOwed(_ raw: String) -> Bool {
        guard let value = Decimal.parseAmount(raw) else { return draft.mode == SplitLimits.modeCustom }
        return value < 0 || value > SplitLimits.maxAmount
    }

    private func isDuplicateName(_ participant: SplitEditorParticipant) -> Bool {
        let name = SplitIndex.normalizePersonName(participant.name)
        guard !name.isEmpty else { return false }
        return draft.participants.filter { SplitIndex.normalizePersonName($0.name) == name }.count > 1
    }

    private func stepperButton(_ symbol: String, id: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(DS.Typo.rowName.weight(.semibold))
                .foregroundStyle(enabled ? DS.ink : DS.smoke.opacity(0.5))
                .frame(width: 36, height: 36)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DS.fog.opacity(0.7)))
                .contentShape(Rectangle())
        }
        .frame(minWidth: 40, minHeight: 40)
        .disabled(!enabled)
        .accessibilityIdentifier(id)
    }

    private func addParticipant() {
        let inheritedAmount = draft.mode == SplitLimits.modeCustom
            ? (draft.participants.last?.owedText ?? draft.quotaText)
            : equalShareText
        draft.participants.append(SplitEditorParticipant(owedText: inheritedAmount))
        participantRemovalError = ""
    }

    private func removeLastParticipant() {
        guard let participant = draft.participants.last else { return }
        let received = evaluation.receivedByParticipant[participant.id] ?? 0
        guard received <= 0 else {
            let name = participant.name.isEmpty
                ? String(format: NSLocalizedString("split_person_placeholder", comment: ""), draft.participants.count)
                : participant.name
            participantRemovalError = String(
                format: NSLocalizedString("split_remove_participant_received", comment: ""),
                name,
                received.currencyFormatted
            )
            return
        }
        draft.participants.removeLast()
        participantRemovalError = ""
    }

    private func notice(_ key: String, color: Color, border: Color, background: Color, icon: String) -> some View {
        noticeMessages([NSLocalizedString(key, comment: "")], color: color, border: border, background: background, icon: icon)
    }

    private func noticeMessages(_ messages: [String], color: Color, border: Color, background: Color, icon: String) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s) {
            Image(systemName: icon)
                .font(DS.Typo.secondary.weight(.semibold))
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(messages.enumerated()), id: \.offset) { _, message in
                    Text(verbatim: message)
                        .font(DS.Typo.secondary.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.m)
        .background(background, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(border.opacity(0.45)))
        // Un solo elemento: l'identificatore non si ripete su icona e righe (UI test «Multiple matching elements»).
        .accessibilityElement(children: .combine)
    }
}
