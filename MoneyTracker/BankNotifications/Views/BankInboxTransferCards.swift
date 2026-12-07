import SwiftData
import SwiftUI

extension BankInboxSheet {
    // MARK: - Strato 4 · Schede trasferimenti (§28.4-28.6, mockup 06 & 07)

    func conversionUndoBanner(token: BankTransferConversionUndoToken) -> some View {
        HStack(spacing: DS.Space.s) {
            Image(systemName: "arrow.left.arrow.right.circle.fill")
                .foregroundStyle(DS.transfer)
                .accessibilityHidden(true)
            Text(L("bank_notif_transfer_converted_toast", "Trasformato in trasferimento"))
                .font(DS.Typo.secondary.weight(.semibold))
                .foregroundStyle(DS.ink)
            Spacer()
            Button(NSLocalizedString("Annulla", comment: "")) {
                Task {
                    let ok = await BankDraftConfirmationService.undoTransferConversion(token, context: context, viewModel: vm)
                    if ok {
                        lastConversionUndo = nil
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                }
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(DS.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(DS.transfer, lineWidth: 1))
            .buttonStyle(.plain)
            .accessibilityIdentifier("bank_transfer_undo_conversion")
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DS.transfer, lineWidth: 1.2))
        .accessibilityIdentifier("bank_transfer_undo_banner")
    }

    func pairReasonCaption(pair: BankTransferPair, debit: BankDraftItem, credit: BankDraftItem) -> String {
        let minutes = abs(credit.eventAtEpochSeconds - debit.eventAtEpochSeconds) / 60
        let timePart = minutes < 60
            ? "\(minutes) min"
            : "\(minutes / 60) h"
        switch pair.reason {
        case .sameReference:
            return L("bank_notif_transfer_reason_ref", "Stesso riferimento operazione")
        case .selfCounterparty:
            if let detail = pair.reasonDetail, !detail.isEmpty {
                return String.localizedStringWithFormat(
                    L("bank_notif_transfer_reason_self_named", "Intestatario «%@» · %@"),
                    detail, timePart
                )
            }
            return L("bank_notif_transfer_reason_self", "Stesso intestatario")
        case .institutionMatch:
            let inst = pair.reasonDetail ?? credit.sourceLabel
            return String.localizedStringWithFormat(
                L("bank_notif_transfer_reason_institution", "Beneficiario «%@» · %@"),
                inst, timePart
            )
        case .counterpartyIdentifier:
            return L("bank_notif_transfer_reason_iban", "IBAN del tuo conto verificato")
        case .learnedPair:
            return L("bank_notif_transfer_reason_learned", "Coppia di conti già usata")
        case .approxWithFee:
            return L("bank_notif_transfer_reason_fee", "Importo con commissione dichiarata")
        case .userPromoted:
            return L("bank_notif_transfer_reason_user", "Abbinato da te")
        case .amountAndTime:
            return String.localizedStringWithFormat(
                L("bank_notif_transfer_reason_amount_time", "Stesso importo · %@"),
                timePart
            )
        }
    }

    /// §28.4 T1 · Una sola bozza fusa «Trasferimento tra i tuoi conti» (mockup 06).
    func fusedTransferPairCard(
        pair: BankTransferPair,
        debit: BankDraftItem,
        credit: BankDraftItem,
        using rules: BankDraftAccounts
    ) -> some View {
        let debitAssoc = rules.resolveAssociation(debit)
        let creditAssoc = rules.resolveAssociation(credit)
        let debitAccount = debitAssoc.accountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let creditAccount = creditAssoc.accountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let hasFee = (pair.feeCents ?? 0) > 0
        let feeDecimal = pair.feeCents.map { Decimal($0) / Decimal(100) }
        let transferDecimal = hasFee ? (credit.decimalAmount ?? debit.decimalAmount) : (debit.decimalAmount ?? credit.decimalAmount)
        let recordFee = Binding<Bool>(
            get: { pairFeeToggles[pair.id] ?? true },
            set: { pairFeeToggles[pair.id] = $0 }
        )
        let canConfirmDirectly: Bool = {
            guard let from = debitAccount, let to = creditAccount, from.id != to.id,
                  let amt = transferDecimal, amt > 0 else { return false }
            return debit.foreignAmount(in: currencyCode) == nil && credit.foreignAmount(in: currencyCode) == nil
        }()

        return VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(alignment: .center) {
                Label(L("bank_notif_transfer_pair_badge", "2 avvisi abbinati"), systemImage: "arrow.left.arrow.right")
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.transfer)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(DS.transfer.opacity(0.12), in: Capsule())
                Spacer()
                if let amt = transferDecimal {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(amt.currencyFormatted)
                            .font(DS.Typo.rowAmount)
                            .foregroundStyle(DS.transfer)
                        if hasFee, let feeDecimal {
                            Text(String.localizedStringWithFormat(
                                L("bank_notif_transfer_fee_pill", "+%@ comm."),
                                feeDecimal.currencyFormatted
                            ))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(L("bank_notif_transfer_pair_title", "Trasferimento tra i tuoi conti"))
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.ink)
                Text(pairReasonCaption(pair: pair, debit: debit, credit: credit))
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }

            // Rotta Da -> A (nessuna preselezione fuori da §27.2)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(L("bank_notif_transfer_from_short", "Da"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                    Text(debitAccount?.name ?? L("bank_notif_transfer_choose_account", "Scegli conto"))
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(debitAccount != nil ? DS.ink : DS.plannedText)
                    Image(systemName: debitAssoc.state == .verified ? "lock" : "lock.open")
                        .scaledFont(size: 11)
                        .foregroundStyle(debitAssoc.state == .verified ? DS.accent : DS.plannedText)
                        .accessibilityHidden(true)
                }
                HStack(spacing: 6) {
                    Text(L("bank_notif_transfer_to_short", "A"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                    Text(creditAccount?.name ?? L("bank_notif_transfer_choose_account", "Scegli conto"))
                        .font(DS.Typo.secondary.weight(.semibold))
                        .foregroundStyle(creditAccount != nil ? DS.ink : DS.plannedText)
                    Image(systemName: creditAssoc.state == .verified ? "lock" : "lock.open")
                        .scaledFont(size: 11)
                        .foregroundStyle(creditAssoc.state == .verified ? DS.accent : DS.plannedText)
                        .accessibilityHidden(true)
                }
            }
            .padding(DS.Space.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.fog.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Riepilogo compatto dei 2 avvisi
            VStack(alignment: .leading, spacing: 3) {
                Text("↑ \(debit.sourceLabel) · \(debit.decimalAmount?.currencyFormatted ?? "—")")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                Text("↓ \(credit.sourceLabel) · \(credit.decimalAmount?.currencyFormatted ?? "—")")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }

            if hasFee, let feeDecimal {
                Toggle(isOn: recordFee) {
                    Text(String.localizedStringWithFormat(
                        L("bank_notif_transfer_record_fee_toggle", "Registra %@ come commissione"),
                        feeDecimal.currencyFormatted
                    ))
                    .font(DS.Typo.caption.weight(.medium))
                    .foregroundStyle(DS.ink)
                }
                .tint(DS.transfer)
                .accessibilityIdentifier("bank_transfer_fee_toggle")
            }

            HStack(spacing: DS.Space.s) {
                if canConfirmDirectly, let from = debitAccount, let to = creditAccount, let amt = transferDecimal {
                    Button {
                        Task {
                            let ok = await BankDraftConfirmationService.confirmTransferPair(
                                pair,
                                debit: from,
                                credit: to,
                                transferAmount: amt,
                                date: Date(timeIntervalSince1970: TimeInterval(debit.eventAtEpochSeconds)),
                                recordFeeAsExpense: pairFeeToggles[pair.id] ?? true,
                                categories: categories,
                                currency: currencyCode,
                                context: context,
                                viewModel: vm
                            )
                            if ok {
                                await vm.reconcileTransferPairs(accounts: accounts)
                            }
                        }
                    } label: {
                        Label(L("bank_notif_confirm_cta", "Conferma"), systemImage: "checkmark")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.onAccent)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(DS.transfer, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_transfer_pair_confirm")
                }

                Button(NSLocalizedString("Modifica", comment: "")) {
                    editingTransferPair = pair
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(DS.fog, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_pair_edit")

                Button(L("bank_notif_transfer_separate", "Separa")) {
                    Task {
                        await vm.rejectTransferPair(pairId: pair.id)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                }
                .font(DS.Typo.caption.weight(.medium))
                .foregroundStyle(DS.smoke)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_pair_separate")
            }
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.transfer, lineWidth: 1.4))
        .accessibilityIdentifier("bank_transfer_pair_fused_card")
    }

    /// §28.4 T2 · Cornice tratteggiata che collega due bozze separate (mockup 07).
    func suggestedTransferPairFrame(
        pair: BankTransferPair,
        debit: BankDraftItem,
        credit: BankDraftItem,
        using rules: BankDraftAccounts
    ) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(spacing: DS.Space.xs) {
                Image(systemName: "arrow.left.arrow.right")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(DS.transfer)
                    .accessibilityHidden(true)
                Text(L("bank_notif_transfer_suggested_banner", "Sembra un trasferimento tra i tuoi conti"))
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.transfer)
            }
            if let fee = pair.feeCents, fee > 0 {
                let feeDec = Decimal(fee) / Decimal(100)
                Text(String.localizedStringWithFormat(
                    L("bank_notif_transfer_suggested_fee_note", "Importi diversi per %@ di commissione dichiarata."),
                    feeDec.currencyFormatted
                ))
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
            }

            HStack(spacing: DS.Space.s) {
                Button {
                    Task {
                        await vm.promoteTransferPair(pairId: pair.id)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                } label: {
                    Text(L("bank_notif_transfer_yes_cta", "Sì, è un trasferimento"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(DS.transfer, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_suggested_yes")

                Button {
                    Task {
                        await vm.rejectTransferPair(pairId: pair.id)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                } label: {
                    Text(L("bank_notif_transfer_no_cta", "No, sono due movimenti"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(DS.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(DS.divider, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_transfer_suggested_no")
            }

            draftCard(debit, using: rules)
            draftCard(credit, using: rules)
        }
        .padding(DS.Space.m)
        .background(DS.transfer.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(DS.transfer, style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
        )
        .accessibilityIdentifier("bank_transfer_pair_suggested_frame")
    }

    /// §28.2.6 (T05) · Più candidati compatibili -> lista «Quale di questi?» senza fusione automatica.
    func ambiguousTransferChoiceCard(anchor: BankDraftItem, candidates: [BankDraftItem]) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Label(L("bank_notif_transfer_which_title", "Possibile trasferimento · Quale di questi?"), systemImage: "arrow.left.arrow.right")
                .font(DS.Typo.secondary.weight(.semibold))
                .foregroundStyle(DS.transfer)
            Text("\(anchor.sourceLabel) · \(anchor.decimalAmount?.currencyFormatted ?? "—")")
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
            ForEach(candidates) { candidate in
                Button {
                    let debitId = anchor.direction == .out ? anchor.id : candidate.id
                    let creditId = anchor.direction == .out ? candidate.id : anchor.id
                    Task {
                        await vm.promoteDraftsAsTransferPair(debitDraftId: debitId, creditDraftId: creditId)
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                } label: {
                    HStack {
                        Text("\(candidate.sourceLabel) · \(candidate.displayName)")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.ink)
                        Spacer()
                        Text(Date(timeIntervalSince1970: TimeInterval(candidate.eventAtEpochSeconds)).formatted(date: .omitted, time: .shortened))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                    }
                    .padding(DS.Space.s)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(DS.Space.m)
        .background(DS.transfer.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(DS.transfer, style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
        )
        .accessibilityIdentifier("bank_transfer_ambiguous_card")
    }

    /// §28.6 (T10 / T11) · Primo lato già registrato come spesa/entrata E.
    func singleSideTransferMatchBanner(
        draft: BankDraftItem,
        match: BankExistingSingleSideTransferMatch,
        resolvedAccount: Account?
    ) -> some View {
        let tx = match.transaction
        return VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(String.localizedStringWithFormat(
                L("bank_notif_transfer_maybe_of_existing", "Forse è il trasferimento di %@ del %@"),
                tx.name, tx.date.dayMonthFormatted
            ))
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)

            HStack(spacing: DS.Space.s) {
                if match.canConvert, let txAccount = tx.account, let localAccount = resolvedAccount, txAccount.id != localAccount.id {
                    let debitAcc = draft.direction == .in ? txAccount : localAccount
                    let creditAcc = draft.direction == .in ? localAccount : txAccount
                    Button {
                        Task {
                            if let token = await BankDraftConfirmationService.convertSingleSideToTransfer(
                                draft,
                                existingTransaction: tx,
                                debit: debitAcc,
                                credit: creditAcc,
                                splitIndex: splitIndex,
                                context: context,
                                viewModel: vm
                            ) {
                                lastConversionUndo = token
                                await vm.reconcileTransferPairs(accounts: accounts)
                            }
                        }
                    } label: {
                        Text(L("bank_notif_transfer_convert_cta", "Trasforma in trasferimento"))
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.onAccent)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(DS.transfer, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_transfer_convert_cta")
                } else {
                    Button {
                        Task { await vm.linkToExistingTransaction(draftId: draft.id, transactionId: tx.id.uuidString) }
                    } label: {
                        Text(String.localizedStringWithFormat(
                            L("bank_notif_transfer_link_existing_cta", "Collega a %@"),
                            tx.name
                        ))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(DS.fog, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_transfer_link_existing_cta")
                }
            }
        }
        .padding(DS.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.transfer.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// §28.6 (T12) · Trasferimento manuale già registrato A -> B.
    func manualTransferMatchBanner(draft: BankDraftItem, transfer: TransferPresentation) -> some View {
        let fromName = transfer.debit?.account?.name ?? "—"
        let toName = transfer.credit?.account?.name ?? "—"
        return VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(String.localizedStringWithFormat(
                L("bank_notif_transfer_manual_match", "Trasferimento già registrato: %@ → %@"),
                fromName, toName
            ))
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)
            Button {
                Task {
                    let ok = await BankDraftConfirmationService.linkNoticeToExistingTransfer(
                        draft,
                        transfer: transfer,
                        context: context,
                        viewModel: vm
                    )
                    if ok {
                        await vm.reconcileTransferPairs(accounts: accounts)
                    }
                }
            } label: {
                Text(L("bank_notif_transfer_link_notice_cta", "Collega avviso"))
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.onAccent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.transfer, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("bank_transfer_link_manual_cta")
        }
        .padding(DS.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.transfer.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// §28.6 (T16 / T25) · Suggerimento trasferimento su singolo avviso.
    func singleTransferHintBanner(draft: BankDraftItem, hint: BankSingleTransferHint) -> some View {
        let targetId: UUID
        let message: String
        switch hint {
        case .learnedPair(_, let creditId, _):
            targetId = creditId
            let targetName = accounts.first(where: { $0.id == creditId })?.name ?? "—"
            message = String.localizedStringWithFormat(
                L("bank_notif_transfer_last_time_hint", "L'ultima volta era un trasferimento verso %@"),
                targetName
            )
        case .cardSettlement(let cardId):
            targetId = cardId
            let cardName = accounts.first(where: { $0.id == cardId })?.name ?? "—"
            message = String.localizedStringWithFormat(
                L("bank_notif_transfer_card_settlement_hint", "Sembra il regolamento di %@"),
                cardName
            )
        }
        return HStack(spacing: DS.Space.s) {
            Text(message)
                .font(DS.Typo.caption.weight(.medium))
                .foregroundStyle(DS.transfer)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DS.Space.xs)
            Button(L("bank_notif_transfer_open_mode_cta", "Trasferimento")) {
                editingDraftPrefilledTransferTarget = targetId
                editingDraft = draft
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.transfer)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(DS.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(DS.transfer, lineWidth: 1))
            .buttonStyle(.plain)
            .accessibilityIdentifier("bank_transfer_hint_open")
        }
        .padding(DS.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.transfer.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    func warningPill(_ text: String) -> some View {
        Text(text)
            .font(DS.Typo.caption.weight(.medium))
            .foregroundStyle(DS.plannedText)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

}
