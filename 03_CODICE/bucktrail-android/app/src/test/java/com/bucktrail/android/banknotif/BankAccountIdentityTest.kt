package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.AccountEntity
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.io.path.createTempDirectory

class BankAccountIdentityTest {
    private val source = "com.banca.prova"
    private val debit = AccountEntity(id = "a", name = "Corrente")
    private val credit = AccountEntity(id = "b", name = "Risparmio")
    private val cash = AccountEntity(id = "cash", name = "Contanti", type = "Contanti")
    private val accounts = listOf(debit, credit, cash)
    private val epoch = 1_798_000_000L

    private fun envelope(body: String, source: String = this.source, time: Long = epoch) =
        NotificationEnvelope(NotificationChannel.ANDROID_NOTIFICATION, source, "Banca prova", "", "", body, time)

    private fun draft(
        body: String, kind: String = "cardPayment", direction: String = "out", own: Boolean = false,
        source: String = this.source,
    ) = BankDraftItem(
        status = BankDraftStatus.PENDING, channel = "androidNotification", sourceId = source, sourceLabel = "Banca prova",
        direction = direction, kind = kind, displayName = "Prova", amountCents = 1_240,
        eventAtEpochSeconds = epoch, createdAtEpochSeconds = epoch, suggestsOwnTransfer = own,
        accountEvidence = BankAccountIdentity.capture(envelope(body, source), kind, direction, own),
    )

    private fun link(
        key: BankIdentifierKind, suffix: String?, account: AccountEntity = debit, verified: Boolean = true,
    ) = BankAccountLink(sourceId = source, kind = key, suffix = suffix, accountId = account.id, verified = verified)

    @Test
    fun onlyVerifiedTypedScopedUniqueLinksLock() {
        val notified = draft("Pagamento 12,40 EUR carta ***7554 presso CAFFE ROMA")
        assertEquals(BankIdentifier(BankIdentifierKind.CARD, "7554"), notified.accountEvidence?.local)
        val rule = link(BankIdentifierKind.CARD, "7554")
        assertEquals(debit.id, BankAccountIdentity.resolve(notified, listOf(rule), accounts).link?.accountId)
        for (invalid in listOf(rule.copy(verified = false), rule.copy(enabled = false), rule.copy(kind = BankIdentifierKind.ACCOUNT),
                rule.copy(accountId = cash.id), rule.copy(sourceId = "com.altro"))) {
            assertNull(BankAccountIdentity.resolve(notified, listOf(invalid), accounts).link)
        }
        assertEquals(BankAccountMatchState.CONFLICT,
            BankAccountIdentity.resolve(notified, listOf(rule, rule.copy(accountId = credit.id)), accounts).state)
        assertEquals(BankAccountMatchState.CONFLICT,
            BankAccountIdentity.resolve(notified, listOf(rule), listOf(debit.copy(isArchived = true))).state)
        assertNull(BankAccountIdentity.resolve(notified.copy(accountEvidence = null, suggestedAccountId = debit.id),
            listOf(rule), accounts).link)
    }

    @Test
    fun transferUsesOnlyItsOwnRolesAndCanResolveOneSide() {
        val accountRule = link(BankIdentifierKind.ACCOUNT, "6344")
        val thirdPartyRule = link(BankIdentifierKind.ACCOUNT, "9876", credit)
        val rules = listOf(accountRule, thirdPartyRule)
        val outgoing = draft("Bonifico inviato 20,00 EUR dal tuo conto ••••6344 verso IBAN ••••9876", "transferOut")
        assertEquals(debit.id, BankAccountIdentity.resolve(outgoing, rules, accounts).link?.accountId)
        val unknown = draft("Bonifico inviato 20,00 EUR verso IBAN ••••9876", "transferOut")
        assertNull(BankAccountIdentity.resolve(unknown, rules, accounts).link)
        val own = draft("Giroconto 25,00 EUR dal tuo conto ••••6344 al tuo conto ••••9876", "transferOut", own = true)
        val full = BankAccountIdentity.transfer(own, BankInboxSnapshot(accountLinks = rules), accounts)
        assertEquals(debit.id, full.debit.link?.accountId)
        assertEquals(credit.id, full.credit.link?.accountId)
        val partial = BankAccountIdentity.transfer(own, BankInboxSnapshot(accountLinks = listOf(accountRule)), accounts)
        assertEquals(debit.id, partial.debit.link?.accountId)
        assertNull(partial.credit.link)
    }

    @Test
    fun memoDoesNotProveOwnershipAndEachExplicitReciprocalEndpointMustAgree() {
        val memo = "Bonifico inviato 20,00 EUR. Causale: giroconto al conto ••••9876."
        assertFalse(BankTransferDraft.signals(memo).first)
        assertFalse(BankTransferDraft.signals("Bonifico inviato 20,00 EUR. Causale:\nGiroconto al conto ••••9876").first)
        assertTrue(BankTransferDraft.signals("Bonifico inviato 20,00 EUR. Giroconto. TRN: AB12345678977").first)

        val reference = BankTransferDraft.signals("TRN AB12345678977").second
        val out = draft("Giroconto 25,00 EUR dal tuo conto ••••6344", "transferOut", own = true)
            .copy(transferReferenceHash = reference)
        val incompatible = draft(
            "Giroconto 25,00 EUR dal tuo conto ••••1111 al tuo conto ••••9876",
            "transferIn", direction = "in", own = true,
        ).copy(transferReferenceHash = reference)
        val compatible = draft(
            "Giroconto 25,00 EUR dal tuo conto ••••6344 al tuo conto ••••9876",
            "transferIn", direction = "in", own = true,
        ).copy(transferReferenceHash = reference)
        val links = listOf(link(BankIdentifierKind.ACCOUNT, "6344"), link(BankIdentifierKind.ACCOUNT, "9876", credit))
        assertNull(BankAccountIdentity.reciprocal(out, BankInboxSnapshot(drafts = listOf(out, incompatible), accountLinks = links), accounts))
        assertEquals(compatible.id,
            BankAccountIdentity.reciprocal(out, BankInboxSnapshot(drafts = listOf(out, compatible), accountLinks = links), accounts)?.id)
    }

    @Test
    fun narrationDoesNotSupplyAccountIdentity() {
        val rule = link(BankIdentifierKind.ACCOUNT, "6344")
        for (separator in listOf(": ", " ", ":\n")) {
            val description = "Bonifico inviato 20,00 EUR. Causale${separator}dal tuo conto ••••6344"
            assertNull(BankAccountIdentity.resolve(draft(description, "transferOut"), listOf(rule), accounts).link)
            val operation = "${description}; dal tuo conto ••••6344"
            assertEquals(debit.id,
                BankAccountIdentity.resolve(draft(operation, "transferOut"), listOf(rule), accounts).link?.accountId)
        }
    }

    @Test
    fun verifiedConflictsBlockNewAndRecordedRoutesWhileUnknownIsManuallyResolvable() {
        val incoming = draft("Giroconto 25,00 EUR dal tuo conto ••••6344 al tuo conto ••••9876", "transferIn", "in", own = true)
        val rules = BankInboxSnapshot(accountLinks = listOf(link(BankIdentifierKind.ACCOUNT, "6344")))
        val partial = BankAccountIdentity.transfer(incoming, rules, accounts)
        assertTrue(partial.permits(debit.id, credit.id, debitWasLocked = true, creditWasLocked = false))
        assertTrue(BankAccountIdentity.agreesWithRoute(incoming, rules, accounts, debit.id, credit.id, requiresVerifiedEvidence = false))
        assertFalse(BankAccountIdentity.agreesWithRoute(incoming, rules, accounts, debit.id, credit.id))
        assertFalse(BankAccountIdentity.agreesWithRoute(incoming, rules, accounts, credit.id, debit.id, requiresVerifiedEvidence = false))

        val conflict = rules.copy(accountLinks = rules.accountLinks + link(BankIdentifierKind.ACCOUNT, "9876"))
        val matched = BankAccountIdentity.transfer(incoming, conflict, accounts)
        assertTrue(matched.hasConflict)
        assertFalse(matched.permits(debit.id, credit.id, debitWasLocked = false, creditWasLocked = false))
        assertFalse(BankAccountIdentity.agreesWithRoute(incoming, conflict, accounts, debit.id, credit.id, requiresVerifiedEvidence = false))
    }

    @Test
    fun sourceOnlyRequiresExplicitCardPaymentAndStopsAtConflictingEvidence() {
        val scoped = link(BankIdentifierKind.SOURCE_ONLY, null)
        val card = draft("Pagamento carta 12,40 EUR presso CAFFE ROMA")
        assertEquals(debit.id, BankAccountIdentity.resolve(card, listOf(scoped), accounts).link?.accountId)
        val ambiguousBodies = listOf(
            "Pagamento 12,40 EUR",
            "Pagamento carta ***2211 12,40 EUR",
            "Pagamento carta ***221 12,40 EUR",
            "Pagamento carta di credito **** 123 12,40 EUR",
            "Pagamento carta ***7554 o carta ***2211 12,40 EUR",
            "Pagamento carta ***7554 o carta ***221100 12,40 EUR",
            "Pagamento carta 12,40 EUR tramite PayPal",
            "Addebito mensile carta 150,00 EUR",
        )
        ambiguousBodies.forEach { text ->
            assertNull(text, BankAccountIdentity.resolve(draft(text), listOf(scoped), accounts).link)
        }
        assertTrue(draft(ambiguousBodies.last()).accountEvidence?.settlement == true)
        assertNull(BankAccountIdentity.resolve(card.copy(kind = "transferOut"), listOf(scoped), accounts).link)
        assertNull(BankAccountIdentity.resolve(card, listOf(scoped.copy(suspended = true)), accounts).link)
    }

    @Test
    fun observationRoundTripsAndNeedsVerificationAndContradictionSuspendsSourceRule() = runBlocking {
        val directory = createTempDirectory("bank-account-links").toFile()
        try {
            val file = File(directory, "inbox.json")
            val store = BankInboxStore(file) { emptyList() }
            val first = requireNotNull(store.ingest(envelope("Pagamento carta ***7554 12,40 EUR presso CAFFE ROMA"), nowEpochSeconds = epoch, allowGenericSources = true))
            val key = requireNotNull(first.accountEvidence?.local)
            assertTrue(store.state.value.accountLinks.isEmpty())
            store.markConfirmed(first.id, "tx", nowEpochSeconds = epoch, observedAccounts = listOf(key to debit.id))
            val observation = store.state.value.accountLinks.single()
            assertFalse(observation.verified)
            assertNull(BankAccountIdentity.resolve(first, listOf(observation), accounts).link)
            assertTrue(store.saveAccountLink(observation.copy(verified = true, label = "Carta di prova")))
            assertTrue(store.saveAccountLink(link(BankIdentifierKind.SOURCE_ONLY, null)))
            val second = requireNotNull(store.ingest(envelope("Pagamento carta ***9876 3,50 EUR presso ALTRO BAR", time = epoch + 10),
                nowEpochSeconds = epoch + 10, allowGenericSources = true))
            val restored = BankInboxStore(file) { emptyList() }.state.value
            assertEquals(second.accountEvidence, restored.activeDrafts.single().accountEvidence)
            assertTrue(restored.accountLinks.first { it.kind == BankIdentifierKind.SOURCE_ONLY }.suspended)
            assertEquals(debit.id, BankAccountIdentity.resolve(first, restored.accountLinks, accounts).link?.accountId)
        } finally {
            directory.deleteRecursively()
        }
        Unit
    }
}
