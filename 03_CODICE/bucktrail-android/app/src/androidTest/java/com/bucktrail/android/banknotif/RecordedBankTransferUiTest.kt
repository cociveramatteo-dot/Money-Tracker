package com.bucktrail.android.banknotif

import android.content.Context
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.R
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import com.bucktrail.android.banknotif.ui.BankInboxModal
import com.bucktrail.android.data.AccountEntity
import com.bucktrail.android.data.TransactionEntity
import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.ui.theme.BucktrailTheme
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID
import java.util.concurrent.atomic.AtomicLong

@RunWith(AndroidJUnit4::class)
class RecordedBankTransferUiTest {
    // Notifiche bancarie generiche archiviate per la 1.0 (S-93a): i test tornano attivi con il flag.
    @Before fun onlyWithGenericNotifications() = assumeTrue(BankFeatureFlags.genericNotificationsEnabled)

    @get:Rule val rule = createComposeRule()

    private val context = ApplicationProvider.getApplicationContext<Context>()
    private fun label(id: Int) = context.getString(id)

    private fun openRecordedTransfer(noticeAmount: String): AtomicLong {
        val store = BankInboxStore(File(context.cacheDir, "${UUID.randomUUID()}.json")) { emptyList() }
        val seconds = System.currentTimeMillis() / 1000
        val from = AccountEntity(id = "from", name = "Corrente")
        val to = AccountEntity(id = "to", name = "Risparmio")
        val debit = TransactionEntity(
            id = "debit", accountId = from.id, name = "Giroconto", amountCents = 2500L,
            type = Amounts.TYPE_EXPENSE, date = seconds * 1000, isTransfer = true, transferGroupId = "group",
        )
        val credit = debit.copy(id = "credit", accountId = to.id, type = Amounts.TYPE_INCOME)
        runBlocking {
            val outgoing = requireNotNull(store.ingest(notice("Bonifico inviato 25,00 EUR", seconds)))
            store.markConfirmed(outgoing.id, debit.id)
            requireNotNull(store.ingest(notice("Bonifico ricevuto $noticeAmount EUR", seconds + 10)))
        }
        val submittedAmount = AtomicLong(0)
        rule.setContent {
            BucktrailTheme {
                BankInboxModal(
                    store = store,
                    accounts = listOf(from, to),
                    categories = emptyList(),
                    currencyCode = "EUR",
                    isDemo = false,
                    transactions = listOf(debit, credit),
                    onConfirmDraft = { _, _, _, _, _, _, _, _, _, _ -> false },
                    onConfirmTransfer = { _, amount, _, _, _, _, _, _ ->
                        submittedAmount.set(amount)
                        true
                    },
                    onManageAssociation = {},
                    onOpenSetup = {},
                    onDismiss = {},
                )
            }
        }
        rule.onNodeWithText(label(R.string.modifica)).performClick()
        rule.onNodeWithText(label(R.string.bank_notif_transfer_recorded_amount)).assertExists()
        return submittedAmount
    }

    private fun notice(body: String, timestamp: Long) = NotificationEnvelope(
        channel = NotificationChannel.ANDROID_NOTIFICATION,
        sourceId = "com.banca.test",
        sourceLabel = "Banca Test",
        title = "",
        subtitle = "",
        body = "$body. Giroconto. TRN AB12345678977",
        postedAtEpochSeconds = timestamp,
    )

    @Test
    fun matchingAmountIsReadOnlyAndLinksWithoutReentry() {
        val submitted = openRecordedTransfer("25,00")
        rule.onNode(hasSetTextAction()).assertDoesNotExist()
        rule.onNodeWithText(label(R.string.bank_notif_transfer_link)).assertIsEnabled().performClick()
        rule.runOnIdle { assertEquals(2500L, submitted.get()) }
    }

    @Test
    fun differentNoticeAmountCanLinkOnlyAfterExplicitConfirmationOfRecordedAmount() {
        val submitted = openRecordedTransfer("26,00")
        val link = rule.onNodeWithText(label(R.string.bank_notif_transfer_link))
        link.assertIsNotEnabled()
        val field = rule.onNode(hasSetTextAction())
        field.performTextReplacement("26")
        link.assertIsNotEnabled()
        field.performTextReplacement("25")
        link.assertIsEnabled().performClick()
        rule.runOnIdle { assertEquals(2500L, submitted.get()) }
    }
}
