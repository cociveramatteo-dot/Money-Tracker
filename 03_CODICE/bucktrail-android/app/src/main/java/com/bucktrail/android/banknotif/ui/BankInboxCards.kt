package com.bucktrail.android.banknotif.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.bucktrail.android.data.TransactionEntity
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.BankAccountAssociation
import com.bucktrail.android.banknotif.BankAssociationState
import com.bucktrail.android.banknotif.BankDraftAccounts
import com.bucktrail.android.banknotif.BankIdentifierKind
import com.bucktrail.android.banknotif.BankInlineCardQuestion
import com.bucktrail.android.banknotif.BankProbableReason
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankWalletPairKind
import com.bucktrail.android.banknotif.BankWalletPairMatch
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import java.text.DateFormat
import java.util.Date

/** §27.2.3 / A05 · Box ambra tratteggiato con domanda in linea «La carta ••2813 è di Conto Fineco?» (mockup 04). */
@Composable
internal fun InlineCardQuestionBox(
    draft: BankDraftItem,
    account: AccountEntity,
    question: BankInlineCardQuestion,
    onAccept: () -> Unit,
    onChangeAccount: () -> Unit,
) {
    val c = Bt.colors
    val questionText = if (question.identifier.kind == BankIdentifierKind.ALIAS) {
        stringResource(R.string.bank_notif_inline_alias_question, question.identifier.suffix, account.name)
    } else {
        stringResource(R.string.bank_notif_inline_card_question, question.identifier.suffix, account.name)
    }
    val strokeColor = c.planned
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(c.plannedSoft)
            .drawBehind {
                val stroke = Stroke(
                    width = 1.2.dp.toPx(),
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f), 0f),
                )
                drawRoundRect(
                    color = strokeColor,
                    cornerRadius = CornerRadius(14.dp.toPx()),
                    style = stroke,
                )
            }
            .padding(12.dp)
            .testTag("bank_inline_card_question_${draft.id}"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(account.name, style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
            Text(stringResource(R.string.bank_notif_probable_badge), style = Typo.caption.copy(fontWeight = FontWeight.SemiBold), color = c.plannedText)
        }
        Text(questionText, style = Typo.secondary, color = c.ink)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SmallPill(stringResource(R.string.bank_notif_inline_yes_remember), primary = true, onClick = onAccept)
            SmallPill(stringResource(R.string.bank_notif_inline_change_account), primary = false, onClick = onChangeAccount)
        }
    }
}

/** §27.2 / A01, A02, W02 · Badge conto probabile con progresso e motivazione. */
@Composable
internal fun ProbableAccountSummary(
    draft: BankDraftItem,
    account: AccountEntity,
    association: BankAccountAssociation,
) {
    val c = Bt.colors
    val badgeLabel = if (association.reason == BankProbableReason.UNIQUE_ACCOUNT_FOR_SOURCE && !association.consolidated) {
        "${account.name} · " + stringResource(R.string.bank_notif_probable_progress, association.confirmationsCount)
    } else {
        "${account.name} · " + stringResource(R.string.bank_notif_probable_badge)
    }
    val subtitle = when (association.reason) {
        BankProbableReason.UNIQUE_ACCOUNT_FOR_SOURCE ->
            stringResource(R.string.bank_notif_probable_unique_source, draft.sourceLabel)
        BankProbableReason.ASSUMED_WALLET_CARD ->
            stringResource(R.string.bank_notif_probable_wallet_assumed)
        BankProbableReason.OBSERVED_IDENTIFIER ->
            stringResource(R.string.bank_notif_probable_observed)
        else -> null
    }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        WarningBadge(badgeLabel)
        if (subtitle != null) {
            Text(subtitle, style = Typo.caption, color = c.smoke)
        }
    }
}

/** §27.4 · Scheda unica «Stesso pagamento · Wallet e <banca>» (conforme al mockup 08-wallet-banca-tieni-uno). */
@Composable
internal fun WalletPairCard(
    pair: BankWalletPairMatch,
    wallet: BankDraftItem,
    bank: BankDraftItem,
    accounts: List<AccountEntity>,
    rules: BankDraftAccounts,
    currencyCode: String,
    onKeepOne: (Triple<String, String, String>?) -> Unit,
    onSeparate: () -> Unit,
    onEditBank: () -> Unit,
) {
    val c = Bt.colors
    val bankAccount = pair.bankAccountId?.let { id -> accounts.firstOrNull { it.id.equals(id, ignoreCase = true) } }
    val inheritedTitle = if (pair.inheritsMerchantFromWallet) wallet.displayName else bank.displayName
    val timeStr = remember(bank.eventAtEpochSeconds) {
        DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(bank.eventAtEpochSeconds * 1000L))
    }
    val walletVerified = rules.resolveAssociation(wallet).state == BankAssociationState.VERIFIED ||
        pair.autoVerifyWalletSuffix != null
    val titleBadge = if (pair.kind == BankWalletPairKind.EXACT) {
        stringResource(R.string.bank_wallet_pair_title, bank.sourceLabel)
    } else {
        stringResource(R.string.bank_wallet_pair_possible_title, bank.sourceLabel)
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(c.surface)
            .border(1.dp, c.divider, RoundedCornerShape(18.dp))
            .padding(14.dp)
            .testTag("bank_wallet_pair_card"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            WarningBadge(titleBadge)
            if (pair.deviceCardQuestion != null && bank.amountCents != null) {
                Text(Fmt.currency(Amounts.fromCents(bank.amountCents), currencyCode), style = Typo.rowAmount, color = c.ink)
            } else {
                Text(timeStr, style = Typo.caption, color = c.smoke)
            }
        }

        if (pair.conflictOnBoth) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(c.dangerSoft)
                    .padding(12.dp)
                    .testTag("bank_wallet_pair_conflict_banner"),
            ) {
                Text(stringResource(R.string.bank_wallet_pair_conflict), style = Typo.caption, color = c.danger)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SmallPill(stringResource(R.string.modifica), primary = false, onClick = onEditBank)
                SmallPill(stringResource(R.string.bank_wallet_pair_separate), primary = false, onClick = onSeparate)
            }
        } else if (pair.deviceCardQuestion != null) {
            val q = pair.deviceCardQuestion
            val accountName = bankAccount?.name ?: bank.sourceLabel
            Text(
                "$inheritedTitle · $timeStr · ${wallet.sourceLabel} ••${q.walletSuffix} + ${bank.sourceLabel} ••${q.bankSuffix}",
                style = Typo.caption,
                color = c.smoke,
            )
            val strokeColor = c.planned
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.plannedSoft)
                    .drawBehind {
                        drawRoundRect(
                            color = strokeColor,
                            cornerRadius = CornerRadius(14.dp.toPx()),
                            style = Stroke(1.2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f), 0f)),
                        )
                    }
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    stringResource(R.string.bank_wallet_device_question, q.walletSuffix, q.bankSuffix, accountName),
                    style = Typo.secondary,
                    color = c.ink,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SmallPill(stringResource(R.string.bank_wallet_device_yes_keep), primary = true) {
                        onKeepOne(Triple(q.walletSourceId, q.walletSuffix, q.bankAccountId))
                    }
                    SmallPill(stringResource(R.string.bank_wallet_device_no), primary = false, onClick = onSeparate)
                }
            }
        } else {
            // Scheda banca (resta questa · più dati)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.surface)
                    .border(1.2.dp, c.accent, RoundedCornerShape(14.dp))
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(inheritedTitle, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                        val sub = buildString {
                            append(bank.sourceLabel)
                            bank.last4?.let { append(" · ••$it") }
                            bankAccount?.let { append(" · ${it.name}") }
                        }
                        Text(sub, style = Typo.caption, color = c.smoke)
                    }
                    bank.amountCents?.let { cents ->
                        Text(Fmt.currency(Amounts.fromCents(cents), currencyCode), style = Typo.rowAmount, color = c.ink)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(c.accentSoft)
                            .padding(horizontal = 8.dp, vertical = 3.dp),
                    ) {
                        Text(
                            stringResource(R.string.bank_wallet_pair_keep_badge),
                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                        )
                    }
                    if (pair.inheritsMerchantFromWallet) {
                        Text(stringResource(R.string.bank_wallet_pair_merchant_inherited), style = Typo.caption, color = c.smoke)
                    }
                }
            }

            // Scheda Wallet (segnata come doppione)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(c.fog.copy(alpha = 0.55f))
                    .padding(12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        wallet.sourceLabel + (wallet.last4?.let { " · ••$it" }.orEmpty()),
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.ink,
                    )
                    Text(
                        stringResource(
                            if (walletVerified) R.string.bank_wallet_pair_dup_verified_subtitle
                            else R.string.bank_wallet_pair_dup_subtitle
                        ),
                        style = Typo.caption,
                        color = c.smoke,
                    )
                }
                wallet.amountCents?.let { cents ->
                    Text(Fmt.currency(Amounts.fromCents(cents), currencyCode), style = Typo.secondary, color = c.smoke)
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SmallPill(stringResource(R.string.bank_wallet_pair_keep_one), primary = true) { onKeepOne(null) }
                SmallPill(stringResource(R.string.bank_wallet_pair_separate), primary = false, onClick = onSeparate)
            }
        }
    }
}


@Composable
internal fun WarningBadge(text: String) {
    val c = Bt.colors
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(c.plannedSoft)
            .padding(horizontal = 10.dp, vertical = 5.dp)
    ) {
        Text(text, style = Typo.caption.copy(fontWeight = FontWeight.Medium), color = c.plannedText)
    }
}

@Composable
internal fun SmallPill(text: String, primary: Boolean, onClick: () -> Unit) {
    val c = Bt.colors
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(if (primary) c.accent else c.fog)
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 7.dp)
    ) {
        Text(
            text = text,
            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
            color = if (primary) c.onAccent else c.ink
        )
    }
}

/** Possibile doppione di una bozza con i movimenti già registrati (§8.3); `null` se nessuno combacia. */
internal fun findTransactionMatch(
    draft: BankDraftItem,
    transactions: List<com.bucktrail.android.data.TransactionEntity>
): com.bucktrail.android.data.TransactionEntity? {
    val cents = draft.amountCents ?: return null
    val dir = com.bucktrail.android.banknotif.engine.MovementDirection.entries
        .firstOrNull { it.wireName == draft.direction } ?: return null
    if (dir == com.bucktrail.android.banknotif.engine.MovementDirection.UNKNOWN) return null
    val byId = transactions.associateBy { it.id }
    val matches = com.bucktrail.android.banknotif.engine.BankNotificationEngine.findExistingTransactionMatches(
        direction = dir,
        amountCents = cents,
        eventAtEpochSeconds = draft.eventAtEpochSeconds,
        accountId = draft.suggestedAccountId,
        cleanedMerchant = draft.cleanedMerchant,
        transactions = transactions.map {
            com.bucktrail.android.banknotif.engine.ExistingTxForDedup(
                id = it.id,
                name = it.name,
                direction = if (it.type == com.bucktrail.android.domain.Amounts.TYPE_INCOME)
                    com.bucktrail.android.banknotif.engine.MovementDirection.IN
                else com.bucktrail.android.banknotif.engine.MovementDirection.OUT,
                amountCents = it.amountCents,
                accountId = it.accountId,
                dateEpochSeconds = it.date / 1000L,
                isDone = it.isDone,
                isTransfer = it.isTransfer
            )
        }
    )
    return matches.firstOrNull()?.let { byId[it.id] }
}

