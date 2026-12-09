package com.bucktrail.android.banknotif.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import com.bucktrail.android.data.SplitEntity
import com.bucktrail.android.data.SplitPaymentEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.memory.MemoryReuse
import com.bucktrail.android.ui.splits.AddSplitPaymentSheet
import com.bucktrail.android.ui.splits.BankSplitPayment
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.BuildConfig
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.activeAccountLinks
import com.bucktrail.android.banknotif.BankAccountIdentity
import com.bucktrail.android.banknotif.BankAssociationState
import com.bucktrail.android.banknotif.BankDraftAccounts
import com.bucktrail.android.banknotif.BankDraftItem
import com.bucktrail.android.banknotif.BankDraftStatus
import com.bucktrail.android.banknotif.BankSingleTransferHint
import com.bucktrail.android.banknotif.BankTransferConversionUndoToken
import com.bucktrail.android.banknotif.BankTransferDraft
import com.bucktrail.android.banknotif.BankTransferPair
import com.bucktrail.android.banknotif.BankTransferPairState
import com.bucktrail.android.banknotif.BankTransferPairing
import com.bucktrail.android.domain.SplitIndex
import com.bucktrail.android.banknotif.BankFeatureFlags
import com.bucktrail.android.banknotif.BankInboxStore
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.CategoryEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.Fmt
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch
import java.util.Date

private data class InboxMemoryProposal(
    val category: CategoryEntity?,
    val recurringTitle: String?,
    val personIds: Set<String>,
)

private data class RefundSelection(
    val draft: BankDraftItem,
    val credit: MemoryReuse.Credit,
    val accountId: String,
    val memoryScope: String,
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun BankInboxModal(
    store: BankInboxStore,
    accounts: List<AccountEntity>,
    categories: List<CategoryEntity>,
    currencyCode: String,
    isDemo: Boolean,
    transactions: List<com.bucktrail.android.data.TransactionEntity> = emptyList(),
    onConfirmDraft: suspend (
        draft: BankDraftItem,
        name: String,
        amountCents: Long,
        direction: String,
        categoryName: String,
        accountId: String?,
        enteredCurrency: String?,
        rememberAccount: Boolean,
        rememberMerchant: Boolean,
        wasLocked: Boolean,
    ) -> Boolean,
    onConfirmTransfer: suspend (BankDraftItem, Long, String, String, String, Boolean, Boolean, Boolean) -> Boolean,
    onManageAssociation: (String?) -> Unit,
    onOpenSetup: () -> Unit,
    onDismiss: () -> Unit,
    onConfirmDraftExtended: (suspend (
        draft: BankDraftItem,
        name: String,
        amountCents: Long,
        direction: String,
        categoryName: String,
        accountId: String?,
        enteredCurrency: String?,
        rememberAccount: Boolean,
        rememberMerchant: Boolean,
        wasLocked: Boolean,
        linkAccountToSource: Boolean,
        allowProbableQuickConfirm: Boolean,
    ) -> Boolean)? = null,
    splitIndex: SplitIndex = SplitIndex.EMPTY,
    onConfirmTransferPair: (suspend (
        pair: BankTransferPair,
        debitId: String,
        creditId: String,
        transferAmountCents: Long,
        dateMillis: Long,
        recordFeeAsExpense: Boolean,
    ) -> Boolean)? = null,
    onConvertSingleSideToTransfer: (suspend (
        draft: BankDraftItem,
        existing: com.bucktrail.android.data.TransactionEntity,
        debitId: String,
        creditId: String,
    ) -> BankTransferConversionUndoToken?)? = null,
    onUndoTransferConversion: (suspend (BankTransferConversionUndoToken) -> Boolean)? = null,
    onLinkNoticeToExistingTransfer: (suspend (
        draft: BankDraftItem,
        transfer: Pair<com.bucktrail.android.data.TransactionEntity, com.bucktrail.android.data.TransactionEntity>,
    ) -> Boolean)? = null,
    splits: List<SplitEntity> = emptyList(),
    onConfirmRefund: (suspend (BankDraftItem, String, MemoryReuse.Credit, TransactionEntity, SplitPaymentEntity) -> Boolean)? = null,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    val snap by store.state.collectAsStateWithLifecycle()
    val lastPairing by store.lastTransferPairing.collectAsStateWithLifecycle()
    val activeDrafts = remember(snap.drafts) { snap.visibleActiveDrafts }
    val activeById = remember(activeDrafts) { activeDrafts.associateBy { it.id } }
    val res = LocalContext.current.resources
    var pendingDelete by remember { mutableStateOf<com.bucktrail.android.ui.components.DeleteConfirmation?>(null) }
    val activeAccounts = remember(accounts) { accounts.filter { !it.isArchived } }
    val activeDigitalIds = remember(accounts) { BankAccountIdentity.eligible(accounts).filterNot { it.isArchived }.map { it.id }.toSet() }
    val rules = remember(accounts, snap) { BankDraftAccounts(accounts, snap) }
    val walletPairs = remember(rules) { if (BankFeatureFlags.genericNotificationsEnabled) rules.walletPairs() else emptyList() }
    val walletPairedIds = remember(walletPairs) { walletPairs.flatMap { listOf(it.walletDraftId, it.bankDraftId) }.toSet() }
    val activeTransferPairs = remember(snap.transferPairs, activeById) {
        if (BankFeatureFlags.genericNotificationsEnabled) {
            snap.activeTransferPairs.filter { it.debitDraftId in activeById && it.creditDraftId in activeById }
        } else emptyList()
    }
    val fusedTransferPairs = remember(activeTransferPairs) {
        activeTransferPairs.filter { it.state == BankTransferPairState.FUSED }
    }
    val suggestedTransferPairs = remember(activeTransferPairs) {
        activeTransferPairs.filter { it.state == BankTransferPairState.PROPOSED }
    }
    val ambiguousTransferChoices = remember(lastPairing, activeById) {
        if (BankFeatureFlags.genericNotificationsEnabled) {
            lastPairing?.ambiguousChoices.orEmpty().filter { choice ->
                choice.anchorDraftId in activeById && choice.candidateDraftIds.count { it in activeById } > 1
            }
        } else emptyList()
    }
    val hiddenFusedIds = remember(fusedTransferPairs) {
        fusedTransferPairs.flatMap { listOf(it.debitDraftId, it.creditDraftId) }.toSet()
    }
    val suggestedPairIds = remember(suggestedTransferPairs) {
        suggestedTransferPairs.flatMap { listOf(it.debitDraftId, it.creditDraftId) }.toSet()
    }
    val transferExcludedIds = remember(hiddenFusedIds, suggestedPairIds, ambiguousTransferChoices) {
        buildSet {
            addAll(hiddenFusedIds)
            addAll(suggestedPairIds)
            ambiguousTransferChoices.forEach {
                add(it.anchorDraftId)
                addAll(it.candidateDraftIds)
            }
        }
    }
    val standaloneDrafts = remember(activeDrafts, walletPairedIds, hiddenFusedIds, suggestedPairIds) {
        activeDrafts.filterNot { it.id in walletPairedIds || it.id in hiddenFusedIds || it.id in suggestedPairIds }
    }
    var editingDraft by remember { mutableStateOf<BankDraftItem?>(null) }
    var editingTransferPair by remember { mutableStateOf<BankTransferPair?>(null) }
    var pairFeeToggles by remember { mutableStateOf<Map<String, Boolean>>(emptyMap()) }
    var lastConversionUndo by remember { mutableStateOf<BankTransferConversionUndoToken?>(null) }
    var showConfirmAllAlert by remember { mutableStateOf(false) }
    val memoryIdentity = store.memoryIdentity()
    val memoryScope = memoryIdentity?.scope
    var refundSelection by remember(memoryIdentity) { mutableStateOf<RefundSelection?>(null) }
    var memoryProposals by remember(standaloneDrafts, categories, memoryIdentity, isDemo) {
        mutableStateOf<Map<String, InboxMemoryProposal>>(emptyMap())
    }
    LaunchedEffect(standaloneDrafts, categories, memoryIdentity, isDemo) {
        if (isDemo || memoryIdentity?.scope == null) return@LaunchedEffect
        val now = System.currentTimeMillis() / 1000
        memoryProposals = store.readReuse(memoryIdentity) { graph ->
            standaloneDrafts.mapNotNull { draft ->
                val party = draft.merchantKey ?: return@mapNotNull null
                if (draft.status != BankDraftStatus.PENDING) return@mapNotNull null
                val category = MemoryReuse.category(graph, party, draft.direction, categories, now)
                val title = if (draft.kind == "directDebit") graph.suggestTitle(party, now).firstOrNull()?.key else null
                val aliases = if (draft.kind == "transferIn") graph.personAliasTargets(party) else emptySet()
                draft.id to InboxMemoryProposal(category, title, aliases)
            }.toMap()
        }.orEmpty()
    }
    val activeIds = remember(activeAccounts) { activeAccounts.map { it.id }.toSet() }
    val recurringMatches = remember(standaloneDrafts, memoryProposals, rules, transactions, activeIds, currencyCode) {
        standaloneDrafts.mapNotNull { draft ->
            MemoryReuse.recurringTransaction(
                draft, memoryProposals[draft.id]?.recurringTitle, rules.resolveAssociation(draft).accountId,
                currencyCode, transactions, activeIds,
            )?.let { draft.id to it }
        }.toMap()
    }
    val refundMatches = remember(standaloneDrafts, memoryProposals, splitIndex, currencyCode, rules, onConfirmRefund) {
        if (onConfirmRefund == null) emptyMap() else standaloneDrafts.mapNotNull { draft ->
            val association = rules.resolveAssociation(draft)
            if (association.accountId == null || association.inlineQuestion != null || draft.transferReferenceHash != null)
                return@mapNotNull null
            MemoryReuse.refundCredit(draft, memoryProposals[draft.id]?.personIds.orEmpty(), splitIndex, currencyCode)
                ?.let { draft.id to it }
        }.toMap()
    }

    LaunchedEffect(activeDrafts.size, activeDigitalIds) {
        store.migrateWalletAssociationsIfNeeded(activeAccountIds = activeDigitalIds)
        if (BankFeatureFlags.genericNotificationsEnabled && activeDrafts.isNotEmpty()) {
            store.reconcileWalletPairs(activeDigitalIds)
            store.reconcileTransferPairs(accounts)
        }
    }

    val confirmDraftCall: suspend (
        BankDraftItem, String, Long, String, String, String?, String?, Boolean, Boolean, Boolean, Boolean, Boolean
    ) -> Boolean = { d, n, cents, dir, cat, accId, cur, remAcc, remMerch, locked, linkSrc, allowProb ->
        if (onConfirmDraftExtended != null) {
            onConfirmDraftExtended(d, n, cents, dir, cat, accId, cur, remAcc, remMerch, locked, linkSrc, allowProb)
        } else {
            onConfirmDraft(d, n, cents, dir, cat, accId, cur, remAcc, remMerch, locked)
        }
    }

    val readyForConfirmAll = remember(standaloneDrafts, rules, currencyCode, transactions, accounts, transferExcludedIds, recurringMatches, refundMatches) {
        standaloneDrafts.filter { d ->
            if (d.id in transferExcludedIds) return@filter false
            val assoc = rules.resolveAssociation(d)
            val ownTransfer = d.suggestsOwnTransfer ||
                BankTransferDraft.recordedTransfer(d, snap.drafts, transactions) != null ||
                BankAccountIdentity.reciprocal(d, snap, accounts) != null
            val txMatch = if (ownTransfer || d.txMatchDismissed || d.status != BankDraftStatus.PENDING ||
                d.foreignAmount(currencyCode) != null
            ) null else findTransactionMatch(d.copy(suggestedAccountId = assoc.accountId), transactions)
            d.status == BankDraftStatus.PENDING &&
                d.transferReferenceHash == null &&
                d.accountEvidence?.settlement != true &&
                !ownTransfer &&
                !d.preauthSuspect &&
                d.foreignAmount(currencyCode) == null &&
                d.direction != "unknown" &&
                (d.amountCents ?: 0L) > 0L &&
                d.possibleDuplicateOfId == null &&
                txMatch == null && d.id !in recurringMatches && d.id !in refundMatches &&
                !d.templateProvisional && assoc.eligibleForConfirmAll
        }
    }
    val excludedFromConfirmAllCount = remember(standaloneDrafts, readyForConfirmAll, rules, walletPairs, activeTransferPairs) {
        val readyIds = readyForConfirmAll.map { it.id }.toSet()
        standaloneDrafts.count { d ->
            d.status == BankDraftStatus.PENDING && d.id !in readyIds &&
                rules.resolveAssociation(d).state == BankAssociationState.PROBABLE
        } + walletPairs.size + activeTransferPairs.size
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = c.paper
    ) {
        LazyColumn(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(
                            if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_inbox_title
                            else R.string.wallet_inbox_title
                        ),
                        style = Typo.sectionTitle,
                        color = c.ink,
                    )
                    Text(
                        text = stringResource(R.string.bank_notif_guide_short),
                        style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                        color = c.accent,
                        modifier = Modifier.clickable(onClick = onOpenSetup)
                    )
                }
            }

            if (activeDrafts.isEmpty()) {
                item {
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(c.surface)
                            .padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(stringResource(R.string.bank_notif_empty_title), style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                        Text(
                            stringResource(
                                if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_empty_body
                                else R.string.wallet_empty_body_android
                            ),
                            style = Typo.secondary,
                            color = c.smoke,
                        )
                    }
                }
            } else {
                if (walletPairs.isNotEmpty()) {
                    item(key = "wallet_pairs_excluded_banner") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(c.surface)
                                .border(1.dp, c.divider, RoundedCornerShape(16.dp))
                                .padding(12.dp)
                                .testTag("bank_wallet_pairs_excluded_banner"),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.Top,
                        ) {
                            Text(
                                text = stringResource(R.string.bank_wallet_pair_excluded_banner),
                                style = Typo.caption,
                                color = c.ink,
                            )
                        }
                    }
                }

                if (readyForConfirmAll.size > 1 || (readyForConfirmAll.isNotEmpty() && excludedFromConfirmAllCount > 0)) {
                    item(key = "confirm_all_section") {
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(c.accent)
                                    .clickable { showConfirmAllAlert = true }
                                    .padding(vertical = 12.dp)
                                    .testTag("bank_confirm_all_btn"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = stringResource(R.string.bank_notif_confirm_all_btn, readyForConfirmAll.size),
                                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                                    color = c.onAccent,
                                )
                            }
                            if (excludedFromConfirmAllCount > 0) {
                                Text(
                                    text = stringResource(R.string.bank_notif_confirm_all_excluded, excludedFromConfirmAllCount),
                                    style = Typo.caption,
                                    color = c.smoke,
                                    modifier = Modifier.testTag("bank_confirm_all_excluded_note"),
                                )
                            }
                        }
                    }
                }

                lastConversionUndo?.let { undoToken ->
                    item(key = "transfer_conversion_undo") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(c.surface)
                                .border(1.2.dp, c.transfer, RoundedCornerShape(16.dp))
                                .padding(12.dp)
                                .testTag("bank_transfer_undo_banner"),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = stringResource(R.string.bank_notif_transfer_converted_toast),
                                style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                                color = c.ink,
                            )
                            Text(
                                text = stringResource(R.string.annulla),
                                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                color = c.transfer,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .border(1.dp, c.transfer, RoundedCornerShape(999.dp))
                                    .clickable {
                                        scope.launch {
                                            val ok = onUndoTransferConversion?.invoke(undoToken) == true
                                            if (ok) {
                                                lastConversionUndo = null
                                                store.reconcileTransferPairs(accounts)
                                            }
                                        }
                                    }
                                    .padding(horizontal = 12.dp, vertical = 6.dp)
                                    .testTag("bank_transfer_undo_conversion"),
                            )
                        }
                    }
                }

                items(fusedTransferPairs, key = { "tf_${it.id}" }) { pair ->
                    val debitDraft = activeById[pair.debitDraftId]
                    val creditDraft = activeById[pair.creditDraftId]
                    if (debitDraft != null && creditDraft != null) {
                        val recordFee = pairFeeToggles[pair.id] ?: true
                        FusedTransferPairCard(
                            pair = pair,
                            debitDraft = debitDraft,
                            creditDraft = creditDraft,
                            accounts = activeAccounts,
                            rules = rules,
                            currencyCode = currencyCode,
                            recordFeeAsExpense = recordFee,
                            onToggleRecordFee = { pairFeeToggles = pairFeeToggles + (pair.id to it) },
                            onConfirm = { debitId, creditId, amountCents ->
                                scope.launch {
                                    val ok = onConfirmTransferPair?.invoke(
                                        pair, debitId, creditId, amountCents,
                                        debitDraft.eventAtEpochSeconds * 1000L, recordFee,
                                    ) == true
                                    if (ok) store.reconcileTransferPairs(accounts)
                                }
                            },
                            onEdit = { editingTransferPair = pair },
                            onSeparate = {
                                scope.launch {
                                    store.rejectTransferPair(pair.id)
                                    store.reconcileTransferPairs(accounts)
                                }
                            },
                        )
                    }
                }

                items(suggestedTransferPairs, key = { "ts_${it.id}" }) { pair ->
                    val debitDraft = activeById[pair.debitDraftId]
                    val creditDraft = activeById[pair.creditDraftId]
                    if (debitDraft != null && creditDraft != null) {
                        SuggestedTransferPairCard(
                            pair = pair,
                            debitDraft = debitDraft,
                            creditDraft = creditDraft,
                            currencyCode = currencyCode,
                            onPromote = {
                                scope.launch {
                                    store.promoteTransferPair(pair.id)
                                    store.reconcileTransferPairs(accounts)
                                }
                            },
                            onReject = {
                                scope.launch {
                                    store.rejectTransferPair(pair.id)
                                    store.reconcileTransferPairs(accounts)
                                }
                            },
                        )
                    }
                }

                items(ambiguousTransferChoices, key = { "ta_${it.anchorDraftId}" }) { choice ->
                    val anchor = activeById[choice.anchorDraftId]
                    val candidates = choice.candidateDraftIds.mapNotNull { activeById[it] }
                    if (anchor != null && candidates.size > 1) {
                        AmbiguousTransferChoiceCard(
                            anchor = anchor,
                            candidates = candidates,
                            currencyCode = currencyCode,
                            onPickCandidate = { cand ->
                                val dId = if (anchor.direction == "out") anchor.id else cand.id
                                val cId = if (anchor.direction == "out") cand.id else anchor.id
                                scope.launch {
                                    store.promoteDraftsAsTransferPair(dId, cId)
                                    store.reconcileTransferPairs(accounts)
                                }
                            },
                        )
                    }
                }

                items(walletPairs, key = { "wp_${it.id}" }) { pair ->
                    val wallet = activeDrafts.firstOrNull { it.id == pair.walletDraftId }
                    val bank = activeDrafts.firstOrNull { it.id == pair.bankDraftId }
                    if (wallet != null && bank != null) {
                        WalletPairCard(
                            pair = pair,
                            wallet = wallet,
                            bank = bank,
                            accounts = accounts,
                            rules = rules,
                            currencyCode = currencyCode,
                            onKeepOne = { verifyDevice ->
                                scope.launch {
                                    store.keepOneWalletPair(wallet.id, bank.id, verifyDeviceCard = verifyDevice)
                                }
                            },
                            onSeparate = {
                                scope.launch { store.separateWalletPair(wallet.id, bank.id) }
                            },
                            onEditBank = { editingDraft = bank },
                        )
                    }
                }

                items(standaloneDrafts, key = { it.id }) { draft ->
                    val association = remember(draft, rules) { rules.resolveAssociation(draft) }
                    val ownTransfer = remember(draft, snap, transactions, accounts) {
                        draft.suggestsOwnTransfer ||
                            BankTransferDraft.recordedTransfer(draft, snap.drafts, transactions) != null ||
                            BankAccountIdentity.reciprocal(draft, snap, accounts) != null
                    }
                    val linkedAcc = activeAccounts.firstOrNull { it.id == association.accountId }
                    val recurring = recurringMatches[draft.id].takeUnless { ownTransfer }
                    val txMatch = recurring ?: if (ownTransfer || draft.txMatchDismissed || draft.status != BankDraftStatus.PENDING ||
                        draft.foreignAmount(currencyCode) != null) null
                        else remember(draft, linkedAcc?.id, transactions) {
                            findTransactionMatch(draft.copy(suggestedAccountId = linkedAcc?.id), transactions)
                        }
                    val refund = refundMatches[draft.id].takeIf { !ownTransfer && txMatch == null && linkedAcc != null }
                    val categoryProposal = memoryProposals[draft.id]?.category.takeUnless { ownTransfer }
                    val canQuickConfirm = draft.status == BankDraftStatus.PENDING &&
                        draft.transferReferenceHash == null &&
                        !ownTransfer &&
                        !draft.preauthSuspect &&
                        draft.foreignAmount(currencyCode) == null &&
                        draft.direction != "unknown" &&
                        (draft.amountCents ?: 0L) > 0L &&
                        linkedAcc != null &&
                        association.inlineQuestion == null &&
                        draft.accountEvidence?.settlement != true &&
                        draft.possibleDuplicateOfId == null &&
                        txMatch == null && refund == null

                    Column(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(18.dp))
                            .background(c.surface)
                            .border(1.dp, c.divider, RoundedCornerShape(18.dp))
                            .padding(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column(Modifier.weight(1f)) {
                                Text(if (ownTransfer) stringResource(R.string.trasferimento) else draft.displayName, style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold), color = c.ink)
                                val dirLabel = when (draft.direction) {
                                    "in" -> stringResource(R.string.entrata)
                                    "out" -> stringResource(R.string.uscita)
                                    else -> stringResource(R.string.bank_notif_direction_unknown)
                                }
                                Text(
                                    "$dirLabel · ${draft.sourceLabel}${draft.last4?.let { " ••$it" }.orEmpty()}",
                                    style = Typo.caption,
                                    color = c.smoke
                                )
                            }
                            Text(
                                text = draft.foreignAmount(currencyCode)
                                    ?: draft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) }
                                    ?: stringResource(R.string.bank_notif_amount_missing),
                                style = Typo.rowAmount,
                                color = if (draft.direction == "in") c.accent else c.ink
                            )
                        }

                        if (categoryProposal != null) {
                            Text(stringResource(R.string.memory_category_proposal, categoryProposal.name),
                                style = Typo.caption, color = c.smoke)
                        }
                        if (draft.accountEvidence?.settlement == true) {
                            WarningBadge(stringResource(R.string.bank_account_statement_review))
                        }
                        if (draft.awaitsSettlement) {
                            WarningBadge(stringResource(R.string.bank_notif_awaits_settlement))
                        } else if (draft.preauthSuspect) {
                            WarningBadge(stringResource(R.string.bank_notif_preauth_warning))
                        }
                        if (draft.amountUpdated) {
                            WarningBadge(stringResource(R.string.bank_notif_amount_updated))
                        }
                        draft.foreignAmount(currencyCode)?.let { fx ->
                            WarningBadge(stringResource(R.string.bank_notif_fx_notice, fx))
                        }
                        if (draft.possibleDuplicateOfId != null) {
                            WarningBadge(stringResource(R.string.bank_notif_possible_dup))
                        }
                        if (draft.possibleDuplicateOfId == null && !ownTransfer && recurring == null && refund == null) {
                            val manualMatch = remember(draft, association.accountId, transactions, accounts, snap, currencyCode) {
                                BankTransferPairing.manualTransferMatch(
                                    draft = draft,
                                    resolvedAccountId = association.accountId,
                                    appCurrency = currencyCode,
                                    transactions = transactions,
                                    accounts = accounts,
                                    snapshot = snap,
                                )
                            }
                            if (manualMatch != null) {
                                val fromName = accounts.firstOrNull { it.id == manualMatch.first.accountId }?.name ?: "—"
                                val toName = accounts.firstOrNull { it.id == manualMatch.second.accountId }?.name ?: "—"
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(c.transfer.copy(alpha = 0.08f))
                                        .padding(10.dp),
                                    verticalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    Text(
                                        text = stringResource(R.string.bank_notif_transfer_manual_match, fromName, toName),
                                        style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                        color = c.transfer,
                                    )
                                    Text(
                                        text = stringResource(R.string.bank_notif_transfer_link_notice_cta),
                                        style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                        color = c.onAccent,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(999.dp))
                                            .background(c.transfer)
                                            .clickable {
                                                scope.launch {
                                                    val ok = onLinkNoticeToExistingTransfer?.invoke(draft, manualMatch) == true
                                                    if (ok) store.reconcileTransferPairs(accounts)
                                                }
                                            }
                                            .padding(horizontal = 12.dp, vertical = 6.dp)
                                            .testTag("bank_transfer_link_manual_cta"),
                                    )
                                }
                            } else if (txMatch == null) {
                                val singleMatch = remember(draft, association.accountId, transactions, accounts, splitIndex, currencyCode) {
                                    BankTransferPairing.singleSideTransferMatch(
                                        draft = draft,
                                        resolvedAccountId = association.accountId,
                                        appCurrency = currencyCode,
                                        transactions = transactions,
                                        accounts = accounts,
                                        splitIndex = splitIndex,
                                    )
                                }
                                if (singleMatch != null) {
                                    val tx = singleMatch.transaction
                                    val dateStr = java.text.SimpleDateFormat("d/M", java.util.Locale.getDefault())
                                        .format(java.util.Date(tx.date))
                                    Column(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clip(RoundedCornerShape(12.dp))
                                            .background(c.transfer.copy(alpha = 0.08f))
                                            .padding(10.dp),
                                        verticalArrangement = Arrangement.spacedBy(6.dp),
                                    ) {
                                        Text(
                                            text = stringResource(R.string.bank_notif_transfer_maybe_of_existing, tx.name, dateStr),
                                            style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                            color = c.transfer,
                                        )
                                        if (singleMatch.canConvert && tx.accountId != null && linkedAcc != null && tx.accountId != linkedAcc.id) {
                                            val dId = if (draft.direction == "in") tx.accountId else linkedAcc.id
                                            val cId = if (draft.direction == "in") linkedAcc.id else tx.accountId
                                            Text(
                                                text = stringResource(R.string.bank_notif_transfer_convert_cta),
                                                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                                color = c.onAccent,
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(999.dp))
                                                    .background(c.transfer)
                                                    .clickable {
                                                        scope.launch {
                                                            val token = onConvertSingleSideToTransfer?.invoke(draft, tx, dId, cId)
                                                            if (token != null) {
                                                                lastConversionUndo = token
                                                                store.reconcileTransferPairs(accounts)
                                                            }
                                                        }
                                                    }
                                                    .padding(horizontal = 12.dp, vertical = 6.dp)
                                                    .testTag("bank_transfer_convert_cta"),
                                            )
                                        } else {
                                            Text(
                                                text = stringResource(R.string.bank_notif_transfer_link_existing_cta, tx.name),
                                                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                                color = c.ink,
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(999.dp))
                                                    .background(c.fog)
                                                    .clickable {
                                                        scope.launch { store.dismissDraft(draft.id) }
                                                    }
                                                    .padding(horizontal = 12.dp, vertical = 6.dp)
                                                    .testTag("bank_transfer_link_existing_cta"),
                                            )
                                        }
                                    }
                                } else {
                                    val hint = remember(draft, association.accountId, accounts, snap.memoryTransferPairs) {
                                        BankTransferPairing.singleDraftHint(
                                            draft = draft,
                                            resolvedAccountId = association.accountId,
                                            activeAccounts = accounts,
                                            learnedTransferPairs = snap.memoryTransferPairs,
                                        )
                                    }
                                    if (hint != null) {
                                        val hintMsg = when (hint) {
                                            is BankSingleTransferHint.LearnedPair -> {
                                                val targetName = accounts.firstOrNull { it.id == hint.creditAccountId }?.name ?: "—"
                                                stringResource(R.string.bank_notif_transfer_last_time_hint, targetName)
                                            }
                                            is BankSingleTransferHint.CardSettlement -> {
                                                val cardName = accounts.firstOrNull { it.id == hint.creditCardAccountId }?.name ?: "—"
                                                stringResource(R.string.bank_notif_transfer_card_settlement_hint, cardName)
                                            }
                                        }
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .clip(RoundedCornerShape(12.dp))
                                                .background(c.transfer.copy(alpha = 0.08f))
                                                .padding(10.dp),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Text(
                                                text = hintMsg,
                                                style = Typo.caption.copy(fontWeight = FontWeight.Medium),
                                                color = c.transfer,
                                                modifier = Modifier.weight(1f),
                                            )
                                            Text(
                                                text = stringResource(R.string.bank_notif_transfer_open_mode_cta),
                                                style = Typo.caption.copy(fontWeight = FontWeight.SemiBold),
                                                color = c.transfer,
                                                modifier = Modifier
                                                    .clip(RoundedCornerShape(999.dp))
                                                    .border(1.dp, c.transfer, RoundedCornerShape(999.dp))
                                                    .clickable { editingDraft = draft }
                                                    .padding(horizontal = 10.dp, vertical = 5.dp),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        if (txMatch != null) {
                            WarningBadge(if (recurring != null) stringResource(R.string.memory_recurring_proposal, txMatch.name)
                                else stringResource(R.string.bank_notif_dup_badge) + " · " + txMatch.name)
                        }

                        if (!ownTransfer) {
                            when {
                                association.state == BankAssociationState.VERIFIED && linkedAcc != null -> {
                                    Text(
                                        stringResource(R.string.bank_account_identified, linkedAcc.name),
                                        style = Typo.caption,
                                        color = c.smoke,
                                    )
                                }
                                association.state == BankAssociationState.PROBABLE && linkedAcc != null -> {
                                    val question = association.inlineQuestion
                                    if (question != null) {
                                        InlineCardQuestionBox(
                                            draft = draft,
                                            account = linkedAcc,
                                            question = question,
                                            onAccept = {
                                                scope.launch {
                                                    store.verifyIdentifierLink(
                                                        sourceId = draft.sourceId,
                                                        kind = question.identifier.kind,
                                                        suffix = question.identifier.suffix,
                                                        accountId = question.accountId,
                                                    )
                                                }
                                            },
                                            onChangeAccount = { editingDraft = draft },
                                        )
                                    } else {
                                        ProbableAccountSummary(draft = draft, account = linkedAcc, association = association)
                                    }
                                }
                                association.state == BankAssociationState.CONFLICT -> {
                                    WarningBadge(stringResource(R.string.bank_account_conflict_hint))
                                }
                            }
                        }

                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            if (txMatch != null) {
                                SmallPill(stringResource(R.string.bank_notif_dup_is_this), primary = false) {
                                    scope.launch {
                                        if (recurring == null) store.markConfirmed(draft.id, txMatch.id)
                                        else if (store.memoryIdentity() == memoryIdentity) {
                                            store.markConfirmed(draft.id, txMatch.id, expectedMemoryScope = memoryIdentity?.scope,
                                                reinforceMemory = false, rememberMerchantMemory = false)
                                        }
                                    }
                                }
                                SmallPill(stringResource(R.string.bank_notif_dup_is_other), primary = true) {
                                    scope.launch { store.dismissTransactionMatch(draft.id) }
                                }
                            } else if (refund != null && linkedAcc != null && memoryScope != null) {
                                SmallPill(stringResource(R.string.memory_refund_proposal, refund.name), primary = false) {
                                    refundSelection = RefundSelection(draft, refund, linkedAcc.id, memoryScope)
                                }
                                SmallPill(stringResource(R.string.bank_notif_dup_is_other), primary = false) {
                                    scope.launch { store.dismissTransactionMatch(draft.id) }
                                }
                            } else if (draft.possibleDuplicateOfId != null) {
                                SmallPill(stringResource(R.string.bank_notif_is_duplicate), primary = false) {
                                    scope.launch { store.dismissDraft(draft.id) }
                                }
                                SmallPill(stringResource(R.string.bank_notif_is_separate), primary = true) {
                                    scope.launch { store.clearPossibleDuplicateFlag(draft.id) }
                                }
                            } else {
                                if (canQuickConfirm && draft.amountCents != null) {
                                    SmallPill(stringResource(R.string.bank_notif_confirm_cta), primary = true) {
                                        scope.launch {
                                            confirmDraftCall(
                                                draft, draft.displayName, draft.amountCents, draft.direction,
                                                categoryProposal?.name ?: draft.suggestedCategory ?: "Altro", linkedAcc?.id, null,
                                                false, false,
                                                association.state == BankAssociationState.VERIFIED,
                                                false,
                                                association.state == BankAssociationState.PROBABLE,
                                            )
                                        }
                                    }
                                }
                                SmallPill(stringResource(R.string.modifica), primary = false) {
                                    editingDraft = draft
                                }
                                SmallPill(stringResource(R.string.bank_notif_dismiss_cta), primary = false) {
                                    val amtText = draft.amountCents?.let { Fmt.currency(Amounts.fromCents(it), currencyCode) }
                                    pendingDelete = com.bucktrail.android.ui.components.DeleteConfirmationBuilder.bankDraft(
                                        merchant = draft.displayName,
                                        amountText = amtText,
                                        res = res,
                                    ) { scope.launch { store.dismissDraft(draft.id) } }
                                }
                            }
                        }
                    }
                }
            }

            if (BuildConfig.DEBUG || isDemo) {
                item {
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(c.fog.copy(alpha = 0.5f))
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text(stringResource(R.string.bank_notif_sim_title), style = Typo.caption, color = c.smoke)
                        Text(
                            text = stringResource(
                                if (BankFeatureFlags.genericNotificationsEnabled) R.string.bank_notif_sim_btn
                                else R.string.wallet_sim_btn
                            ),
                            style = Typo.secondary.copy(fontWeight = FontWeight.SemiBold),
                            color = c.accent,
                            modifier = Modifier.clickable {
                                scope.launch {
                                    store.setEnabled(true)
                                    if (BankFeatureFlags.genericNotificationsEnabled) {
                                        store.ingest(
                                            NotificationEnvelope(
                                                channel = NotificationChannel.ANDROID_NOTIFICATION,
                                                sourceId = "com.unicredit",
                                                sourceLabel = "UniCredit",
                                                title = "Pagamento carta",
                                                subtitle = "",
                                                body = "Pagamento di 4,50 € carta ***2813 presso BAR NNAO MM",
                                                postedAtEpochSeconds = System.currentTimeMillis() / 1000L
                                            )
                                        )
                                    } else {
                                        store.ingest(
                                            NotificationEnvelope(
                                                channel = NotificationChannel.ANDROID_NOTIFICATION,
                                                sourceId = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
                                                sourceLabel = "Google Wallet",
                                                title = "Bar Mario",
                                                subtitle = "",
                                                body = "€4.50 at Bar Mario · Visa ••2813",
                                                postedAtEpochSeconds = System.currentTimeMillis() / 1000L
                                            )
                                        )
                                    }
                                }
                            }
                        )
                    }
                }
            }
            item { Spacer(Modifier.height(12.dp)) }
        }
    }

    com.bucktrail.android.ui.components.DeleteConfirmationDialog(pendingDelete) { pendingDelete = null }
    if (showConfirmAllAlert) {
        val totalCents = readyForConfirmAll.sumOf { it.amountCents ?: 0L }
        AlertDialog(
            onDismissRequest = { showConfirmAllAlert = false },
            containerColor = c.surface,
            title = { Text(stringResource(R.string.bank_notif_confirm_all_title), color = c.ink) },
            text = {
                Text(
                    stringResource(
                        R.string.bank_notif_confirm_all_message,
                        readyForConfirmAll.size,
                        Fmt.currency(Amounts.fromCents(totalCents), currencyCode),
                    ),
                    color = c.smoke,
                )
            },
            confirmButton = {
                Text(
                    text = stringResource(R.string.bank_notif_confirm_cta),
                    color = c.accent,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.clickable {
                        showConfirmAllAlert = false
                        val batch = readyForConfirmAll.toList()
                        scope.launch {
                            for (d in batch) {
                                val assoc = rules.resolveAssociation(d)
                                val cents = d.amountCents ?: continue
                                val accId = assoc.accountId ?: continue
                                confirmDraftCall(
                                    d, d.displayName, cents, d.direction,
                                    memoryProposals[d.id]?.category?.name ?: d.suggestedCategory ?: "Altro", accId, null,
                                    false, false,
                                    assoc.state == BankAssociationState.VERIFIED,
                                    false,
                                    assoc.state == BankAssociationState.PROBABLE && assoc.consolidated,
                                )
                            }
                        }
                    }.padding(8.dp)
                )
            },
            dismissButton = {
                Text(
                    text = stringResource(R.string.annulla),
                    color = c.smoke,
                    modifier = Modifier.clickable { showConfirmAllAlert = false }.padding(8.dp)
                )
            }
        )
    }
    editingTransferPair?.let { pair ->
        val debitDraft = activeById[pair.debitDraftId]
        val creditDraft = activeById[pair.creditDraftId]
        if (debitDraft != null && creditDraft != null) {
            TransferPairEditorDialog(
                pair = pair,
                debitDraft = debitDraft,
                creditDraft = creditDraft,
                accounts = activeAccounts,
                rules = rules,
                currencyCode = currencyCode,
                initialRecordFee = pairFeeToggles[pair.id] ?: true,
                onDismiss = { editingTransferPair = null },
                onConfirm = { debitId, creditId, amountCents, recordFee ->
                    scope.launch {
                        val ok = onConfirmTransferPair?.invoke(
                            pair, debitId, creditId, amountCents,
                            debitDraft.eventAtEpochSeconds * 1000L, recordFee,
                        ) == true
                        if (ok) {
                            editingTransferPair = null
                            store.reconcileTransferPairs(accounts)
                        }
                    }
                },
            )
        }
    }
    editingDraft?.let { draft ->
        val transferMatch = BankAccountIdentity.transfer(draft, snap, accounts)
        val association = rules.resolveAssociation(draft)
        val scopeIds = rules.scopeAccountIds(draft.sourceId)
        val recorded = BankTransferDraft.recordedTransfer(draft, snap.drafts, transactions)?.let { (debit, credit) ->
            val from = activeAccounts.firstOrNull { it.id == debit.accountId }
            val destination = activeAccounts.firstOrNull { it.id == credit.accountId }
            val route = if (from != null && destination != null) from to destination else null
            RecordedBankTransfer(
                route = route,
                amountCents = debit.amountCents,
                date = debit.date,
                amountCompatible = BankTransferDraft.hasCompatibleRecordedAmount(draft, debit.amountCents, currencyCode),
                accountsCompatible = route != null &&
                    transferMatch.permits(route.first.id, route.second.id, debitWasLocked = false, creditWasLocked = false) &&
                    BankAccountIdentity.agreesWithRoute(draft, snap, accounts, route.first.id, route.second.id, requiresVerifiedEvidence = false),
            )
        }
        var transferNeedsReview by remember(draft.id) { mutableStateOf(false) }
        BankDraftEditorDialog(
            draft = memoryProposals[draft.id]?.category?.let { draft.copy(suggestedCategory = it.name) } ?: draft,
            accounts = activeAccounts,
            categories = categories,
            currencyCode = currencyCode,
            matched = BankAccountIdentity.resolve(draft, snap.activeAccountLinks, accounts),
            association = association,
            scopeIds = scopeIds,
            transferMatch = transferMatch,
            hasCounterpart = BankAccountIdentity.reciprocal(draft, snap, accounts) != null,
            onManageAssociation = {
                editingDraft = null
                onManageAssociation(it)
            },
            recorded = recorded,
            transferNeedsReview = transferNeedsReview,
            onConfirmTransfer = { cents, debitId, creditId, debitLocked, creditLocked, rememberAccounts ->
                scope.launch {
                    if (onConfirmTransfer(draft, cents, debitId, creditId, currencyCode, debitLocked, creditLocked, rememberAccounts))
                        editingDraft = null
                    else transferNeedsReview = true
                }
            },
            onDismiss = { editingDraft = null },
            onConfirm = { name, cents, dir, cat, accId, remAcc, remMerch, wasLocked, linkToSource ->
                scope.launch {
                    val ok = confirmDraftCall(
                        draft, name, cents, dir, cat, accId, currencyCode, remAcc, remMerch, wasLocked, linkToSource, false,
                    )
                    if (ok) editingDraft = null
                    else transferNeedsReview = true
                }
            }
        )
    }

    refundSelection?.let { selection ->
        val split = splits.firstOrNull { it.id.equals(selection.credit.splitId, ignoreCase = true) }
        val expense = split?.let { item -> transactions.firstOrNull { it.id.equals(item.expenseTransactionId, ignoreCase = true) } }
        val result = splitIndex.resultsBySplitId[java.util.UUID.fromString(selection.credit.splitId)]
        val cents = selection.draft.amountCents
        if (split != null && expense != null && result != null && cents != null && onConfirmRefund != null) {
            val zone = java.time.ZoneId.systemDefault()
            AddSplitPaymentSheet(
                split = split, expense = expense, result = result, accounts = accounts,
                currencyCode = currencyCode, today = java.time.LocalDate.now(zone), zone = zone,
                initialParticipantId = java.util.UUID.fromString(selection.credit.participantId),
                bankPayment = BankSplitPayment(selection.draft.id, selection.accountId, cents, selection.draft.eventAtEpochSeconds * 1000),
                onCreateCashAccount = { null },
                onSave = { tx, payment ->
                    tx != null && onConfirmRefund(selection.draft, selection.memoryScope, selection.credit, tx, payment)
                },
                onClose = { refundSelection = null },
            )
        }
    }
}

