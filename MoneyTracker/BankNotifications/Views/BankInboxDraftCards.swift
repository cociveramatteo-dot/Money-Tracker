import SwiftData
import SwiftUI

extension BankInboxSheet {
    /// §27.4 · Scheda unica «Stesso pagamento · Wallet e <banca>» (conforme al mockup 08-wallet-banca-tieni-uno).
    func walletPairCard(
        pair: BankWalletPairMatch,
        wallet: BankDraftItem,
        bank: BankDraftItem,
        using rules: BankDraftAccounts
    ) -> some View {
        let bankAccount = pair.bankAccountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let inheritedTitle = pair.inheritsMerchantFromWallet ? wallet.displayName : bank.displayName
        let timeStr = Date(timeIntervalSince1970: TimeInterval(bank.eventAtEpochSeconds))
            .formatted(date: .omitted, time: .shortened)
        let walletVerified = rules.resolveAssociation(wallet).state == .verified || pair.autoVerifyWalletSuffix != nil

        return VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack(alignment: .center) {
                Text(String.localizedStringWithFormat(
                    pair.kind == .exact
                        ? L("bank_wallet_pair_title", "Stesso pagamento · Wallet e %@")
                        : L("bank_wallet_pair_possible_title", "Possibile doppione · Wallet e %@"),
                    bank.sourceLabel
                ))
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.plannedText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(DS.plannedSoft, in: Capsule())
                Spacer()
                if pair.deviceCardQuestion != nil, let amt = bank.decimalAmount {
                    Text(amt.currencyFormatted)
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(DS.ink)
                } else {
                    Text(timeStr)
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                }
            }

            if pair.conflictOnBoth {
                HStack(alignment: .top, spacing: DS.Space.s) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(DS.danger)
                        .accessibilityHidden(true)
                    Text(L("bank_wallet_pair_conflict", "Conflitto: la carta Wallet e l'avviso banca puntano a conti diversi. Controlla entrambi."))
                        .font(DS.Typo.caption.weight(.medium))
                        .foregroundStyle(DS.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(DS.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("bank_wallet_pair_conflict_banner")

                HStack(spacing: DS.Space.s) {
                    Button(NSLocalizedString("Modifica", comment: "")) { editingDraft = bank }
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(DS.fog, in: Capsule())
                        .buttonStyle(.plain)
                    Button(L("bank_wallet_pair_separate", "Sono due pagamenti")) {
                        Task { await vm.separateWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(DS.fog, in: Capsule())
                    .buttonStyle(.plain)
                }
            } else if let q = pair.deviceCardQuestion {
                let accountName = bankAccount?.name ?? bank.sourceLabel
                Text("\(inheritedTitle) · \(timeStr) · \(wallet.sourceLabel) ••\(q.walletSuffix) + \(bank.sourceLabel) ••\(q.bankSuffix)")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: DS.Space.s) {
                    Text(String.localizedStringWithFormat(
                        L("bank_wallet_device_question", "Nel Wallet la carta ••%@ è la carta ••%@ di %@?"),
                        q.walletSuffix, q.bankSuffix, accountName
                    ))
                    .font(DS.Typo.secondary.weight(.medium))
                    .foregroundStyle(DS.ink)
                    .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: DS.Space.s) {
                        Button {
                            Task {
                                await vm.keepOneWalletPair(
                                    walletDraftId: wallet.id,
                                    bankDraftId: bank.id,
                                    verifyDeviceCard: (q.walletSourceId, q.walletSuffix, q.bankAccountId)
                                )
                            }
                        } label: {
                            Label(L("bank_wallet_device_yes_keep", "Sì, collega e tieni uno"), systemImage: "checkmark")
                                .font(DS.Typo.caption.weight(.semibold))
                                .foregroundStyle(DS.onAccent)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(DS.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("bank_wallet_device_yes")

                        Button {
                            Task { await vm.separateWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                        } label: {
                            Text(L("bank_wallet_device_no", "No"))
                                .font(DS.Typo.caption.weight(.semibold))
                                .foregroundStyle(DS.ink)
                                .padding(.horizontal, 16).padding(.vertical, 9)
                                .background(DS.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(DS.divider, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("bank_wallet_device_no")
                    }
                }
                .padding(DS.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(DS.planned, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )
            } else {
                // Scheda banca (resta questa · più dati)
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    HStack(alignment: .top, spacing: DS.Space.s) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(DS.accentSoft)
                            .frame(width: 38, height: 38)
                            .overlay(
                                Image(systemName: "building.columns")
                                    .scaledFont(size: 16, weight: .semibold)
                                    .foregroundStyle(DS.accent)
                                    .accessibilityHidden(true)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: DS.Space.xs) {
                                Text(inheritedTitle)
                                    .font(DS.Typo.rowName.weight(.semibold))
                                    .foregroundStyle(DS.ink)
                                    .lineLimit(2)
                                Spacer(minLength: DS.Space.xs)
                                if let amt = bank.decimalAmount {
                                    Text(amt.currencyFormatted)
                                        .font(DS.Typo.rowAmount)
                                        .foregroundStyle(DS.ink)
                                        .fixedSize()
                                }
                            }
                            HStack(spacing: 4) {
                                Text(bank.sourceLabel + (bank.last4.map { " · ••\($0)" } ?? ""))
                                    .font(DS.Typo.caption)
                                    .foregroundStyle(DS.smoke)
                                    .fixedSize(horizontal: true, vertical: false)
                                if let bankAccount {
                                    Image(systemName: "lock")
                                        .scaledFont(size: 10)
                                        .foregroundStyle(DS.smoke)
                                        .accessibilityHidden(true)
                                    Text(bankAccount.name)
                                        .font(DS.Typo.caption)
                                        .foregroundStyle(DS.smoke)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    HStack(spacing: DS.Space.s) {
                        Text(L("bank_wallet_pair_keep_badge", "Resta questa · più dati"))
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.accent)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(DS.accentSoft, in: Capsule())
                        if pair.inheritsMerchantFromWallet {
                            Text(L("bank_wallet_pair_merchant_inherited", "Esercente preso da Wallet"))
                                .font(DS.Typo.caption)
                                .foregroundStyle(DS.smoke)
                        }
                    }
                }
                .padding(DS.Space.m)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DS.accent, lineWidth: 1.2))

                // Scheda Wallet (segnata come doppione)
                HStack(alignment: .center, spacing: DS.Space.s) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(DS.divider)
                        .frame(width: 38, height: 38)
                        .overlay(
                            Image(systemName: "wallet.bifold")
                                .scaledFont(size: 16, weight: .semibold)
                                .foregroundStyle(DS.smoke)
                                .accessibilityHidden(true)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(wallet.sourceLabel + (wallet.last4.map { " · ••\($0)" } ?? ""))
                            .font(DS.Typo.secondary.weight(.semibold))
                            .foregroundStyle(DS.ink)
                        Text(walletVerified
                             ? L("bank_wallet_pair_dup_verified_subtitle", "Segnata come doppione · carta Wallet verificata")
                             : L("bank_wallet_pair_dup_subtitle", "Segnata come doppione"))
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: DS.Space.xs)
                    if let amt = wallet.decimalAmount {
                        Text(amt.currencyFormatted)
                            .font(DS.Typo.secondary.monospacedDigit())
                            .foregroundStyle(DS.smoke)
                    }
                }
                .padding(DS.Space.m)
                .background(DS.fog.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: DS.Space.s) {
                    Button {
                        Task { await vm.keepOneWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                    } label: {
                        Label(L("bank_wallet_pair_keep_one", "Tieni uno solo"), systemImage: "checkmark")
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(DS.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_wallet_pair_keep_one")

                    Button {
                        Task { await vm.separateWalletPair(walletDraftId: wallet.id, bankDraftId: bank.id) }
                    } label: {
                        Text(L("bank_wallet_pair_separate", "Sono due pagamenti"))
                            .font(DS.Typo.caption.weight(.semibold))
                            .foregroundStyle(DS.ink)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(DS.fog, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bank_wallet_pair_separate")
                }
            }
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
        .accessibilityIdentifier("bank_wallet_pair_card")
    }

    func draftCard(_ draft: BankDraftItem, using rules: BankDraftAccounts) -> some View {
        let association = rules.resolveAssociation(draft)
        let account = association.accountId.flatMap { id in accounts.first(where: { $0.id == id }) }
        let ownTransfer = suggestsOwnTransfer(draft, using: rules)
        let existing = existingMatches(for: draft, ownTransfer: ownTransfer)
        let recurring = ownTransfer ? nil : recurringMatch(for: draft, account: account)
        let refund = !ownTransfer && existing.isEmpty && association.inlineQuestion == nil && account != nil
            && currentProposal(for: draft)?.personIds.isEmpty == false ? refundCredit(for: draft, index: refundIndex) : nil
        let canQuickConfirm = draft.status == .pending && draft.transferReferenceHash == nil && draft.accountEvidence?.settlement != true && !ownTransfer && !draft.preauthSuspect && draft.foreignAmount(in: currencyCode) == nil &&
            draft.direction != .unknown &&
            (draft.decimalAmount ?? 0) > 0 &&
            account != nil &&
            association.inlineQuestion == nil &&
            draft.possibleDuplicateOfId == nil &&
            existing.isEmpty && recurring == nil && refund == nil

        return VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ownTransfer ? NSLocalizedString("Trasferimento", comment: "") : draft.displayName)
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.ink)
                    HStack(spacing: 6) {
                        Label(
                            directionLabel(draft.direction),
                            systemImage: draft.direction == .in ? "arrow.down.left" : (draft.direction == .out ? "arrow.up.right" : "questionmark.circle")
                        )
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(draft.direction == .in ? DS.accent : (draft.direction == .out ? DS.ink : DS.plannedText))
                        Text("· \(draft.sourceLabel)")
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                        if let l4 = draft.last4 {
                            Text("••\(l4)")
                                .font(DS.Typo.caption)
                                .foregroundStyle(DS.smoke)
                        }
                    }
                }
                Spacer()
                if let originalAmount = draft.foreignAmount(in: currencyCode) {
                    Text(originalAmount)
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(DS.plannedText)
                } else if let amt = draft.decimalAmount {
                    Text(amt.currencyFormatted)
                        .font(DS.Typo.rowAmount)
                        .foregroundStyle(draft.direction == .in ? DS.accent : DS.ink)
                } else {
                    Text(L("bank_notif_amount_missing", "Importo mancante"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.plannedText)
                }
            }

            if draft.awaitsSettlement == true {
                warningPill(L("bank_notif_awaits_settlement", "In attesa di contabilizzazione"))
            } else if draft.preauthSuspect {
                warningPill(L("bank_notif_preauth_warning", "Preautorizzazione: l'importo potrebbe non essere definitivo"))
            }
            if draft.amountUpdated == true {
                warningPill(L("bank_notif_amount_updated", "Importo aggiornato"))
            }
            if let fx = draft.foreignAmount(in: currencyCode) {
                warningPill(String(format: L("bank_notif_fx_notice", "%@: inserisci l'importo addebitato nella tua valuta"), fx))
            }
            if draft.isFromSms {
                warningPill(L("bank_notif_sms_notice", "Da SMS: verifica mittente e importo"))
            }
            if draft.possibleDuplicateOfId != nil {
                warningPill(L("bank_notif_possible_dup", "Possibile doppione di un'altra notifica"))
            }
            if !ownTransfer, let category = suggestedCategory(for: draft) {
                Text(String.localizedStringWithFormat(L("memory_category_proposal", "Categoria suggerita: %@"), category.name))
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
            if let recurring {
                existingMatchBanner(draft: draft, match: recurring, recurring: true)
            } else if draft.possibleDuplicateOfId == nil, let match = existing.first {
                existingMatchBanner(draft: draft, match: match)
            } else if let refund {
                Button(String.localizedStringWithFormat(L("memory_refund_proposal", "Rimborso di %@?"), refund.name)) {
                    refundDraft = draft
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.accent)
                .accessibilityIdentifier("memory_refund_proposal")
                Button(L("bank_notif_is_other", "È un altro")) {
                    Task { await vm.dismissExistingMatch(draft.id) }
                }
                .font(DS.Typo.caption)
            }
            if draft.possibleDuplicateOfId == nil, !ownTransfer, recurring == nil, refund == nil {
                let manualMatch = BankExistingTransactionMatcher.manualTransferMatch(
                    for: draft,
                    resolvedAccountId: association.accountId,
                    appCurrency: currencyCode,
                    in: recentTransactions,
                    accountRules: rules
                )
                if let manualMatch {
                    manualTransferMatchBanner(draft: draft, transfer: manualMatch)
                } else if existing.isEmpty,
                          let singleMatch = BankExistingTransactionMatcher.singleSideTransferMatch(
                              for: draft,
                              resolvedAccountId: association.accountId,
                              appCurrency: currencyCode,
                              in: recentTransactions,
                              splitIndex: splitIndex
                          ) {
                    singleSideTransferMatchBanner(draft: draft, match: singleMatch, resolvedAccount: account)
                } else if let hint = BankTransferPairing.singleDraftHint(
                    for: draft,
                    resolvedAccountId: association.accountId,
                    activeAccounts: accounts
                        .filter { !$0.isArchived && $0.accountType != .contanti }
                        .map { (id: $0.id, name: $0.name, isCreditCard: $0.accountType == .carta) },
                    learnedTransferPairs: vm.snapshot.memoryTransferPairs ?? []
                ) {
                    singleTransferHintBanner(draft: draft, hint: hint)
                }
            }

            if !ownTransfer {
                if association.state == .verified, let account {
                    Label(account.name, systemImage: "lock")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .accessibilityIdentifier("bank_draft_verified_summary")
                } else if association.state == .probable, let account {
                    if let question = association.inlineQuestion {
                        inlineCardQuestionBox(draft: draft, account: account, question: question)
                    } else {
                        probableAccountBadge(draft: draft, account: account, association: association)
                    }
                } else if association.state == .conflict {
                    warningPill(L("bank_accounts_conflict_hint", "Conflitto tra associazioni conto"))
                } else {
                    Text(L("bank_notif_select_account_hint", "Tocca Modifica per scegliere il conto."))
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                }
            }

            HStack(spacing: DS.Space.s) {
                if draft.possibleDuplicateOfId != nil {
                    Button(L("bank_notif_is_duplicate", "È lo stesso")) {
                        Task { await vm.dismissDraft(draft.id) }
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.fog, in: Capsule())

                    Button(L("bank_notif_is_separate", "Sono due spese")) {
                        Task { await vm.clearPossibleDuplicate(draft.id) }
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.onAccent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.accent, in: Capsule())
                } else {
                    if canQuickConfirm, let amt = draft.decimalAmount {
                        Button(L("bank_notif_confirm_cta", "Conferma")) {
                            Task {
                                _ = await BankDraftConfirmationService.confirmDraft(
                                    draft,
                                    name: draft.displayName,
                                    amount: amt,
                                    direction: draft.direction,
                                    categoryName: draftWithCurrentCategory(draft).suggestedCategory ?? "Altro",
                                    date: Date(timeIntervalSince1970: TimeInterval(draft.eventAtEpochSeconds)),
                                    account: account,
                                    requiresVerifiedAccount: association.state == .verified,
                                    rememberAccount: false,
                                    rememberMerchant: false,
                                    categories: categories,
                                    context: context
                                )
                            }
                        }
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(DS.accent, in: Capsule())
                        .buttonStyle(.plain)
                    }

                    Button(NSLocalizedString("Modifica", comment: "")) {
                        editingDraft = draft
                    }
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(DS.fog, in: Capsule())
                    .buttonStyle(.plain)

                    Button(L("bank_notif_dismiss_cta", "Scarta")) {
                        pendingDelete = .bankDraft(
                            merchant: draft.displayName,
                            amountText: draft.decimalAmount?.currencyFormatted
                        ) {
                            Task { await vm.dismissDraft(draft.id) }
                        }
                    }
                    .font(DS.Typo.caption.weight(.medium))
                    .foregroundStyle(DS.smoke)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(DS.Space.m)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DS.divider, lineWidth: 1))
    }

    /// §27.2.3 / A05 · Box ambra tratteggiato con domanda in linea «La carta ••2813 è di Conto Fineco?» (mockup 04).
    func inlineCardQuestionBox(
        draft: BankDraftItem,
        account: Account,
        question: BankInlineCardQuestion
    ) -> some View {
        let questionText: String = {
            if question.identifier.kind == .alias {
                return String.localizedStringWithFormat(
                    L("bank_notif_inline_alias_question", "La carta %@ è di %@?"),
                    question.identifier.suffix, account.name
                )
            }
            return String.localizedStringWithFormat(
                L("bank_notif_inline_card_question", "La carta ••%@ è di %@?"),
                question.identifier.suffix, account.name
            )
        }()
        return VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack {
                Label(account.name, systemImage: "lock.open")
                    .font(DS.Typo.secondary.weight(.semibold))
                    .foregroundStyle(DS.ink)
                Spacer()
                Text(L("bank_notif_probable_badge", "Probabile"))
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.plannedText)
            }
            Text(questionText)
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Space.s) {
                Button {
                    Task {
                        _ = await vm.verifyIdentifierLink(
                            sourceId: draft.sourceId,
                            kind: question.identifier.kind,
                            suffix: question.identifier.suffix,
                            accountId: question.accountId
                        )
                    }
                } label: {
                    Label(L("bank_notif_inline_yes_remember", "Sì, ricorda"), systemImage: "checkmark")
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.onAccent)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(DS.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_inline_question_yes")

                Button {
                    editingDraft = draft
                } label: {
                    Text(L("bank_notif_inline_change_account", "Cambia conto"))
                        .font(DS.Typo.caption.weight(.semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(DS.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(DS.divider, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_inline_question_change")
            }
        }
        .padding(DS.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(DS.planned, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
        .accessibilityIdentifier("bank_inline_question_box")
    }

    func probableAccountBadge(
        draft: BankDraftItem,
        account: Account,
        association: BankAccountAssociation
    ) -> some View {
        let badgeSuffix: String = {
            if association.reason == .uniqueAccountForSource && !association.consolidated {
                let shown = min(association.confirmationsCount, BankAccountAssociationResolver.consolidatedMinConfirmations)
                return String.localizedStringWithFormat(
                    L("bank_notif_probable_progress", "Probabile (%lld/3)"),
                    Int64(shown)
                )
            }
            return L("bank_notif_probable_badge", "Probabile")
        }()
        let reasonCaption: String? = {
            switch association.reason {
            case .uniqueAccountForSource:
                return String.localizedStringWithFormat(
                    L("bank_notif_probable_unique_source", "Unico conto collegato a %@"),
                    draft.sourceLabel
                )
            case .assumedWalletCard:
                return L("bank_notif_probable_wallet_assumed", "Carta Wallet presunta")
            case .observedIdentifier:
                return L("bank_notif_probable_observed", "Osservato in precedenza")
            default:
                return nil
            }
        }()
        return VStack(alignment: .leading, spacing: 4) {
            Label("\(account.name) · \(badgeSuffix)", systemImage: "lock.open")
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.plannedText)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(DS.plannedSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityIdentifier("bank_draft_probable_badge")
            if let reasonCaption {
                Text(reasonCaption)
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
        }
    }

    /// Badge «Forse l'hai già registrato» con le azioni «È questo» / «È un altro» (anti-doppioni S-83).
    func existingMatchBanner(draft: BankDraftItem, match: Transaction, recurring: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            warningPill(recurring
                ? String.localizedStringWithFormat(L("memory_recurring_proposal", "È la rata di %@?"), match.name)
                : L("bank_notif_maybe_registered", "Forse l'hai già registrato"))
            Text("\(match.name) · \(match.amount.currencyFormatted) · \(match.date.dayMonthFormatted)")
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .lineLimit(2)
            HStack(spacing: DS.Space.s) {
                Button(L("bank_notif_is_this", "È questo")) {
                    Task { await vm.linkToExistingTransaction(draftId: draft.id, transactionId: match.id.uuidString) }
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(DS.fog, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_btn_existing_is_this")

                Button(L("bank_notif_is_other", "È un altro")) {
                    Task { await vm.dismissExistingMatch(draft.id) }
                }
                .font(DS.Typo.caption.weight(.semibold))
                .foregroundStyle(DS.onAccent)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(DS.accent, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("bank_btn_existing_is_other")
            }
        }
    }

}
