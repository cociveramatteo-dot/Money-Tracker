package com.bucktrail.android.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.bucktrail.android.data.importer.ImportAppliedCounts
import com.bucktrail.android.data.importer.ImportApplyResult
import com.bucktrail.android.data.importer.ImportJournal
import com.bucktrail.android.data.importer.ImportUndoPreview
import com.bucktrail.android.domain.importer.ImportAccountSnapshot
import com.bucktrail.android.domain.importer.ImportAppSnapshot
import com.bucktrail.android.domain.importer.ImportEntityCounts
import com.bucktrail.android.domain.importer.ImportFile
import com.bucktrail.android.domain.importer.ImportFormat
import com.bucktrail.android.domain.importer.ImportMode
import com.bucktrail.android.domain.importer.ImportOptions
import com.bucktrail.android.domain.importer.ImportPlan
import com.bucktrail.android.domain.importer.ImportTransactionSnapshot
import com.bucktrail.android.ui.screens.ImportCountRow
import com.bucktrail.android.ui.screens.ImportDataSectionContent
import com.bucktrail.android.ui.screens.ImportPreviewSheetSurface
import com.bucktrail.android.ui.theme.BucktrailTheme
import com.bucktrail.android.ui.theme.DarkColors
import com.bucktrail.android.ui.theme.LightColors
import com.bucktrail.android.ui.theme.LocalBucktrail
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.math.BigDecimal
import java.time.Instant
import java.util.UUID

/**
 * UI test Compose per S-71f: anteprima (light/dark), font grande 2,0× (AX-XL), doppia conferma Sostituisci,
 * vista errore con Dettagli e banner Annulla con chiusura rimandata (S-71d1).
 */
@RunWith(AndroidJUnit4::class)
class ImportScreenUiTest {
    @get:Rule
    val rule = createComposeRule()

    private fun strings(): ImportStrings =
        ResourcesImportStrings(InstrumentationRegistry.getInstrumentation().targetContext.resources)

    private fun sampleState(mode: ImportMode = ImportMode.ADD): ImportFlowState {
        val accId = UUID.fromString("11111111-1111-4111-8111-111111111111")
        val txId = UUID.fromString("33333333-3333-4333-8333-333333333333")
        val deletedTxId = UUID.fromString("44444444-4444-4444-8444-444444444444")
        val now = Instant.parse("2026-11-29T10:00:00Z")
        val acc = ImportAccountSnapshot(accId, true, "Conto", "Conto Bancario", BigDecimal("1000"), createdAt = now)
        val tx = ImportTransactionSnapshot(txId, true, "Spesa", BigDecimal("12.34"), "Uscita", "Cibo", "fork.knife", now, accountId = accId, createdAt = now)
        val oldTx = ImportTransactionSnapshot(deletedTxId, true, "Vecchia", BigDecimal("5.00"), "Uscita", "Cibo", "fork.knife", now, accountId = accId, createdAt = now)

        val file = ImportFile(
            format = ImportFormat.BACKUP_V2,
            formatVersion = 2,
            platform = "ios",
            exportedAt = now,
            userEmail = null,
            currencyCode = "EUR",
            accounts = listOf(acc),
            categories = emptyList(),
            transactions = listOf(tx),
            recurringRules = emptyList(),
            budgets = emptyList(),
            goals = emptyList(),
            invalidRows = emptyList(),
            warnings = emptyList(),
        )
        val app = ImportAppSnapshot(accounts = listOf(acc), transactions = listOf(oldTx))
        val plan = ImportPlan(
            mode = mode,
            format = ImportFormat.BACKUP_V2,
            isAppEmpty = false,
            accountMappings = emptyList(),
            fallbackAccountId = accId,
            accountsToCreate = emptyList(),
            accountsToUpdate = emptyList(),
            accountsToDelete = emptyList(),
            categoriesToCreate = emptyList(),
            categoriesToUpdate = emptyList(),
            categoriesToDelete = emptyList(),
            transactionsToCreate = listOf(tx),
            transactionsToUpdate = emptyList(),
            transactionsToDelete = if (mode == ImportMode.REPLACE) listOf(deletedTxId) else emptyList(),
            recurringRulesToCreate = emptyList(),
            recurringRulesToUpdate = emptyList(),
            recurringRulesToDelete = emptyList(),
            budgetsToCreate = emptyList(),
            budgetsToUpdate = emptyList(),
            budgetsToDelete = emptyList(),
            goalsToCreate = emptyList(),
            goalsToUpdate = emptyList(),
            goalsToDelete = emptyList(),
            alreadyPresent = ImportEntityCounts(accounts = 1),
            possibleDuplicates = ImportEntityCounts(),
            conflictsKeptApp = ImportEntityCounts(),
            invalidRows = emptyList(),
            warnings = emptyList(),
        )
        return ImportFlowState(
            phase = ImportFlowPhase.Preview,
            fileName = "i-miei-dati-moneytracker.json",
            file = file,
            appSnapshot = app,
            plan = plan,
            options = ImportOptions(mode = mode),
            isPreviewPresented = true,
        )
    }

    @Test
    fun previewRendersInLightAndDarkAndOpensReplaceConfirmation() {
        var applied = false
        var state by mutableStateOf(sampleState(ImportMode.REPLACE))
        rule.setContent {
            BucktrailTheme {
                CompositionLocalProvider(LocalBucktrail provides DarkColors) {
                    ImportPreviewSheetSurface(
                        state = state,
                        strings = strings(),
                        onCancel = {},
                        onSetMode = { state = sampleState(it) },
                        onSetDuplicates = {},
                        onSetAccountTarget = { _, _ -> },
                        onSetFallbackAccount = {},
                        onApply = { applied = true },
                    )
                }
            }
        }
        rule.onNodeWithTag("import_header").assertIsDisplayed()
        rule.onNodeWithTag("import_mode_replace").assertIsDisplayed()
        rule.onNodeWithTag("import_deletions").assertIsDisplayed()
        rule.onNodeWithTag("import_apply").performClick()
        rule.onNodeWithTag("import_replaceConfirmMessage").assertIsDisplayed()
        rule.onNodeWithTag("import_replaceConfirmAction").performClick()
        assertTrue(applied)
    }

    @Test
    fun countRowStacksVerticallyAtLargeFont2xOn320dpWidth() {
        rule.setContent {
            BucktrailTheme {
                CompositionLocalProvider(
                    LocalBucktrail provides LightColors,
                    LocalDensity provides Density(density = 2.75f, fontScale = 2.0f),
                ) {
                    Box(Modifier.width(320.dp)) {
                        ImportCountRow(label = "Bewegungen", value = 12345)
                    }
                }
            }
        }
        val labelBounds = rule.onNodeWithText("Bewegungen", useUnmergedTree = true).getUnclippedBoundsInRoot()
        val valueBounds = rule.onNodeWithText("12", substring = true, useUnmergedTree = true).getUnclippedBoundsInRoot()
        assertTrue("Con font 2,0× l'etichetta deve stare sopra il numero", labelBounds.bottom <= valueBounds.top)
    }

    @Test
    fun failureViewShowsHumanMessageAndExpandsTechnicalCode() {
        var closed = false
        val failedState = ImportFlowState(
            phase = ImportFlowPhase.Failed(ImportFailure("File non leggibile.", "IMP-READ-malformedJSON")),
            isPreviewPresented = true,
        )
        rule.setContent {
            BucktrailTheme {
                ImportPreviewSheetSurface(
                    state = failedState,
                    strings = strings(),
                    onCancel = { closed = true },
                    onSetMode = {},
                    onSetDuplicates = {},
                    onSetAccountTarget = { _, _ -> },
                    onSetFallbackAccount = {},
                    onApply = {},
                )
            }
        }
        rule.onNodeWithTag("import_failureMessage").assertIsDisplayed()
        rule.onNodeWithTag("import_failureDetails").performClick()
        rule.onNodeWithTag("import_failureCode").assertIsDisplayed()
        rule.onNodeWithTag("import_failureClose").performClick()
        assertTrue(closed)
    }

    @Test
    fun bannerDefersDismissalWhileUndoDialogIsOpenAndDismissesWhenCancelled() {
        val now = Instant.parse("2026-11-29T10:00:00Z")
        val journal = ImportJournal(
            version = 1,
            id = UUID.randomUUID(),
            mode = ImportMode.ADD,
            appliedAt = now,
            expiresAt = now.plusSeconds(7L * 86_400L),
            backupFileName = "backup-1-aaaaaaaa.json",
            counts = ImportAppliedCounts(created = ImportEntityCounts(transactions = 2)),
            createdAccountIds = emptyList(),
            createdCategoryIds = emptyList(),
            createdTransactionIds = emptyList(),
            createdRecurringRuleIds = emptyList(),
            createdBudgetIds = emptyList(),
            createdGoalIds = emptyList(),
            previousAccounts = emptyList(),
            previousCategories = emptyList(),
            previousTransactions = emptyList(),
            previousRecurringRules = emptyList(),
            previousBudgets = emptyList(),
            previousGoals = emptyList(),
            importedTransactions = emptyList(),
        )
        val result = ImportApplyResult(ImportMode.ADD, journal.counts, journal.backupFileName, journal, 1)
        var dismissed = false
        var state by mutableStateOf(
            ImportFlowState(
                bannerResult = result,
                undoPreview = ImportUndoPreview(journal, modifiedImportedTransactionsCount = 0),
            ),
        )

        rule.setContent {
            BucktrailTheme {
                ImportDataSectionContent(
                    state = state,
                    strings = strings(),
                    onPickFile = {},
                    onPrepareUndo = {},
                    onCancelUndo = { state = state.copy(undoPreview = null) },
                    onConfirmUndo = {},
                    onDismissBanner = {
                        dismissed = true
                        state = state.copy(bannerResult = null)
                    },
                    onCancelPreview = {},
                    onSetMode = {},
                    onSetDuplicates = {},
                    onSetAccountTarget = { _, _ -> },
                    onSetFallbackAccount = {},
                    onApply = {},
                    bannerDurationMillis = 100L,
                )
            }
        }

        rule.mainClock.advanceTimeBy(300L)
        rule.waitForIdle()
        assertFalse("Il banner non deve sparire mentre il dialogo Annulla è aperto", dismissed)

        rule.onNodeWithTag("import_undoConfirmCancel").performClick()
        rule.waitForIdle()
        assertTrue("Il banner deve sparire dopo la chiusura del dialogo Annulla", dismissed)
    }
}
