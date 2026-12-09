package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.domain.AccountType
import com.bucktrail.android.memory.BankMemoryAdapter
import com.bucktrail.android.memory.MemoryIdentity
import com.bucktrail.android.memory.MemoryService
import com.bucktrail.android.memory.MemorySqliteTestDatabase
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.util.UUID

/**
 * S-93a: Verifica flag archiviazione generico, regole Wallet 4 cifre (a-d), duplicati,
 * migrazione dati esistenti ed estensioni memoria manuale su Android.
 */
class WalletOnlyModeAndMemoryTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private fun makeStore(): Pair<BankInboxStore, MemoryService> {
        val dir = tmp.newFolder("s93a-${UUID.randomUUID()}")
        val identity = MemoryIdentity(userId = null, demo = false)
        val memService = MemoryService(MemorySqliteTestDatabase(dir))
        val adapter = BankMemoryAdapter(memService, identity = { identity })
        val store = BankInboxStore(
            file = File(dir, "bank-inbox-v1.json"),
            memory = adapter,
            profilesProvider = { emptyList() },
        )
        return store to memService
    }

    private fun account(id: String, name: String, archived: Boolean = false) = AccountEntity(
        id = id,
        name = name,
        type = AccountType.Card.raw,
        initialBalanceCents = 0L,
        isArchived = archived,
    )

    private fun walletEnvelope(last4: String, merchant: String = "Bar Mario", amount: String = "€4.50", at: Long = 1_765_000_000L) =
        NotificationEnvelope(
            channel = NotificationChannel.ANDROID_NOTIFICATION,
            sourceId = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
            sourceLabel = "Google Wallet",
            title = merchant,
            subtitle = "",
            body = "$amount at $merchant · Visa ••$last4",
            postedAtEpochSeconds = at,
        )

    @Test
    fun featureFlagBlocksGenericNotificationsWhileWalletWorksIndependently() = runBlocking {
        assertFalse("genericNotificationsEnabled must be false for 1.0 launch", BankFeatureFlags.genericNotificationsEnabled)
        assertFalse("memoryPanelEnabled must be false for 1.0 launch", BankFeatureFlags.memoryPanelEnabled)

        val (store, _) = makeStore()
        store.setEnabled(true)

        val generic = NotificationEnvelope(
            channel = NotificationChannel.ANDROID_NOTIFICATION,
            sourceId = "com.unicredit",
            sourceLabel = "UniCredit",
            title = "Pagamento carta",
            subtitle = "",
            body = "Pagamento di 12,50 EUR carta ***2813 presso ESSELUNGA",
            postedAtEpochSeconds = 1_765_000_000L,
        )
        assertNull("Generic bank notification must be blocked by default", store.ingest(generic, fromListener = true))
        assertNull("Generic bank notification must be blocked even without fromListener", store.ingest(generic))

        val walletDraft = store.ingest(walletEnvelope("2813"), fromListener = true)
        assertNotNull("Google Wallet notification must be ingested independently of generic", walletDraft)
        assertEquals("2813", walletDraft!!.last4)
        assertEquals(450L, walletDraft.amountCents)
        assertEquals(1, store.state.value.visibleActiveDrafts.size)
    }

    @Test
    fun walletRulesABCDAndEditDeleteValidation() = runBlocking {
        val (store, _) = makeStore()
        store.setEnabled(true)
        val accA = account(UUID.randomUUID().toString(), "Carta Principale")
        val accB = account(UUID.randomUUID().toString(), "Carta Secondaria")
        val activeIds = setOf(accA.id, accB.id)

        // Validazione: solo esattamente 4 cifre numeriche ASCII
        assertEquals(WalletDigitMutationResult.InvalidDigits, store.addWalletDigits("123", accA.id, activeIds))
        assertEquals(WalletDigitMutationResult.InvalidDigits, store.addWalletDigits("12345", accA.id, activeIds))
        assertEquals(WalletDigitMutationResult.InvalidDigits, store.addWalletDigits("12ab", accA.id, activeIds))
        assertEquals(WalletDigitMutationResult.InvalidDigits, store.addWalletDigits("١٢٣٤", accA.id, activeIds))

        // Regola (a): aggiungere 4 cifre accende Wallet sul conto e fa riconoscere le notifiche
        assertEquals(WalletDigitMutationResult.Saved, store.addWalletDigits("2813", accA.id, activeIds))
        assertTrue(store.state.value.isWalletEnabled(accA.id))
        assertEquals(listOf("2813"), store.state.value.walletActiveDigits(accA.id))

        val d1 = requireNotNull(store.ingest(walletEnvelope("2813", at = 1_765_000_100L), fromListener = true))
        val assoc1 = BankDraftAccounts(listOf(accA, accB), store.state.value).resolveAssociation(d1)
        assertEquals(BankAssociationState.VERIFIED, assoc1.state)
        assertEquals(accA.id, assoc1.accountId)

        // Duplicato stesso conto
        assertEquals(WalletDigitMutationResult.DuplicateInSameAccount, store.addWalletDigits("2813", accA.id, activeIds))

        // Duplicato altro conto: bloccato finché non si sceglie moveFromConflict = true
        assertEquals(WalletDigitMutationResult.ConflictWithAccount(accA.id), store.addWalletDigits("2813", accB.id, activeIds))
        assertEquals(WalletDigitMutationResult.Saved, store.addWalletDigits("2813", accB.id, activeIds, moveFromConflict = true))
        assertEquals(emptyList<String>(), store.state.value.walletActiveDigits(accA.id))
        assertEquals(listOf("2813"), store.state.value.walletActiveDigits(accB.id))

        // Modifica e rimozione cifre
        assertEquals(WalletDigitMutationResult.Saved, store.editWalletDigits("2813", "4455", accB.id, activeIds))
        assertEquals(listOf("4455"), store.state.value.walletActiveDigits(accB.id))
        assertEquals(WalletDigitMutationResult.Saved, store.addWalletDigits("6677", accB.id, activeIds))
        assertEquals(listOf("4455", "6677"), store.state.value.walletActiveDigits(accB.id))
        assertTrue(store.removeWalletDigits("4455", accB.id))
        assertEquals(listOf("6677"), store.state.value.walletActiveDigits(accB.id))

        // Regola (c): spegnere Wallet -> notifiche con quelle cifre NON vengono più assegnate al conto
        assertTrue(store.setWalletAccountEnabled(accB.id, false))
        assertFalse(store.state.value.isWalletEnabled(accB.id))
        assertEquals(emptyList<String>(), store.state.value.walletActiveDigits(accB.id))
        val dOff = requireNotNull(store.ingest(walletEnvelope("6677", at = 1_765_000_200L), fromListener = true))
        val assocOff = BankDraftAccounts(listOf(accA, accB), store.state.value).resolveAssociation(dOff)
        assertEquals(BankAssociationState.CHOOSE, assocOff.state)
        assertNull(assocOff.accountId)

        // Regola (d): riaccendere Wallet -> tutte le 4 cifre registrate si azzerano (si riparte da zero)
        assertTrue(store.setWalletAccountEnabled(accB.id, true))
        assertTrue(store.state.value.isWalletEnabled(accB.id))
        assertEquals(emptyList<String>(), store.state.value.walletActiveDigits(accB.id))
        val dReOn = requireNotNull(store.ingest(walletEnvelope("6677", at = 1_765_000_300L), fromListener = true))
        val assocReOn = BankDraftAccounts(listOf(accA, accB), store.state.value).resolveAssociation(dReOn)
        assertEquals(BankAssociationState.CHOOSE, assocReOn.state)
        assertNull(assocReOn.accountId)
    }

    @Test
    fun walletRuleBAssociatingUnknownDraftTurnsAccountOnAndSavesDigits() = runBlocking {
        val (store, _) = makeStore()
        store.setEnabled(true)
        val acc = account(UUID.randomUUID().toString(), "Carta Wallet")
        assertFalse(store.state.value.isWalletEnabled(acc.id))

        // Arriva notifica Wallet con carta sconosciuta 9876
        val draft = requireNotNull(store.ingest(walletEnvelope("9876", at = 1_765_001_000L), fromListener = true))
        val before = BankDraftAccounts(listOf(acc), store.state.value).resolveAssociation(draft)
        assertEquals(BankAssociationState.CHOOSE, before.state)
        assertNull(before.accountId)

        // L'utente la conferma associandola al conto con rememberIdentifier = true -> regola (b)
        store.markConfirmed(
            draftId = draft.id,
            linkedTransactionId = UUID.randomUUID().toString(),
            accountId = acc.id,
            rememberIdentifier = true,
            nowEpochSeconds = 1_765_001_050L,
        )

        assertTrue(store.state.value.isWalletEnabled(acc.id))
        assertEquals(listOf("9876"), store.state.value.walletActiveDigits(acc.id))

        // La prossima notifica Wallet con 9876 viene riconosciuta automaticamente
        val nextDraft = requireNotNull(store.ingest(walletEnvelope("9876", merchant = "Bar Due", at = 1_765_002_000L), fromListener = true))
        val after = BankDraftAccounts(listOf(acc), store.state.value).resolveAssociation(nextDraft)
        assertEquals(BankAssociationState.VERIFIED, after.state)
        assertEquals(acc.id, after.accountId)
    }

    @Test
    fun migrationKeepsExisting4DigitLinksAndSafelyIgnoresBankProfiles() = runBlocking {
        val dir = tmp.newFolder("s93a-mig-${UUID.randomUUID()}")
        val acc1 = account(UUID.randomUUID().toString(), "Fineco")
        val acc2 = account(UUID.randomUUID().toString(), "UniCredit")
        val archived = account(UUID.randomUUID().toString(), "Vecchio Conto", archived = true)
        val file = File(dir, "bank-inbox-v1.json")

        // Dati legacy realistici pre-S-93a: link 4 cifre (card + walletCard), alias, sourceOnly, profili banca, conto archiviato
        val legacySnap = BankInboxSnapshot(
            enabled = true,
            accountConnections = mapOf(
                acc1.id to BankNotificationConnection(enabled = true, source = "com.fineco.it"),
                acc2.id to BankNotificationConnection(enabled = true, source = "com.unicredit"),
            ),
            accountLinks = listOf(
                BankAccountLink(sourceId = "com.fineco.it", kind = BankIdentifierKind.CARD, suffix = "2813", accountId = acc1.id, verified = true, enabled = true, updatedAtEpochSeconds = 100L),
                BankAccountLink(sourceId = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID, kind = BankIdentifierKind.WALLET_CARD, suffix = "7711", accountId = acc1.id, verified = true, enabled = true, updatedAtEpochSeconds = 200L),
                BankAccountLink(sourceId = "com.unicredit", kind = BankIdentifierKind.SOURCE_ONLY, suffix = null, accountId = acc2.id, verified = true, enabled = true, updatedAtEpochSeconds = 300L),
                BankAccountLink(sourceId = BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID, kind = BankIdentifierKind.ALIAS, suffix = "VISA GOLD", accountId = acc2.id, verified = true, enabled = true, updatedAtEpochSeconds = 300L),
                BankAccountLink(sourceId = "com.unicredit", kind = BankIdentifierKind.ACCOUNT, suffix = "AB12", accountId = acc2.id, verified = true, enabled = true, updatedAtEpochSeconds = 300L),
                BankAccountLink(sourceId = "com.unicredit", kind = BankIdentifierKind.CARD, suffix = "9999", accountId = archived.id, verified = true, enabled = true, updatedAtEpochSeconds = 300L),
            ),
            cardLinks = listOf(
                BankCardLink(sourceId = "com.unicredit", last4 = "5544", accountId = acc2.id),
            ),
        )
        file.writeText(BankInboxCodec.encode(legacySnap), Charsets.UTF_8)

        val identity = MemoryIdentity(userId = null, demo = false)
        val memService = MemoryService(MemorySqliteTestDatabase(dir))
        val adapter = BankMemoryAdapter(memService, identity = { identity })
        val store = BankInboxStore(file = file, memory = adapter, profilesProvider = { emptyList() })

        val activeIds = setOf(acc1.id, acc2.id)
        // Prima migrazione: deve migrare 2813 + 7711 su acc1, 5544 su acc2, ignorare sourceOnly/alias/AB12/archived
        val didMigrate = store.migrateWalletAssociationsIfNeeded(activeAccountIds = activeIds)
        assertTrue(didMigrate)
        assertEquals(1, store.state.value.walletMigrationVersion)
        assertTrue(store.state.value.isWalletEnabled(acc1.id))
        assertEquals(listOf("2813", "7711"), store.state.value.walletActiveDigits(acc1.id))
        assertTrue(store.state.value.isWalletEnabled(acc2.id))
        assertEquals(listOf("5544"), store.state.value.walletActiveDigits(acc2.id))
        assertFalse(store.state.value.isWalletEnabled(archived.id))

        // Idempotenza: seconda chiamata non sovrascrive le modifiche dell'utente
        assertFalse(store.migrateWalletAssociationsIfNeeded(activeAccountIds = activeIds))
    }

    @Test
    fun manualMovementMemorySuggestsAccountAndRecurringAmountImmediately() = runBlocking {
        val (store, _) = makeStore()
        val accA = UUID.randomUUID().toString()
        val accB = UUID.randomUUID().toString()
        val catId = UUID.randomUUID().toString()
        val activeIds = setOf(accA, accB)

        // Prima registrazione manuale: conto suggerito subito, ma importo ricorrente richiede >= 2 occorrenze
        store.recordManualMovement(
            name = "Spotify",
            direction = "out",
            categoryId = catId,
            accountId = accB,
            amountCents = 1099L,
            atEpochSeconds = 1_765_000_000L,
        )
        assertEquals(accB, store.suggestedAccount("Spotify", "out", activeIds))
        assertNull("Recurring amount should require at least 2 occurrences", store.suggestedRecurringAmountCents("Spotify", "out"))

        // Seconda registrazione manuale con stesso importo: ora anche l'importo ricorrente viene suggerito
        store.recordManualMovement(
            name = "Spotify",
            direction = "out",
            categoryId = catId,
            accountId = accB,
            amountCents = 1099L,
            atEpochSeconds = 1_765_100_000L,
        )
        assertEquals(1099L, store.suggestedRecurringAmountCents("Spotify", "out"))
        // Se il conto accB viene archiviato (non in activeIds), non viene più proposto
        assertNull(store.suggestedAccount("Spotify", "out", setOf(accA)))
    }
}
