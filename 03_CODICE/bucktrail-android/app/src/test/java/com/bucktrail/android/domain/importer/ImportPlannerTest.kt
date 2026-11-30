package com.bucktrail.android.domain.importer

import com.bucktrail.android.data.importer.ImportReader
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.math.BigDecimal
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID

/**
 * Stessi casi di `ImportPlannerTests` e `ImportColloadoRegressionTests` iOS (S-71b, S-71b1) sulle fixture condivise.
 * Gli id deterministici attesi sono quelli prodotti da iOS sugli stessi file (test incrociato §11.1).
 */
class ImportPlannerTest {
    private val utc = ZoneOffset.UTC

    private fun read(name: String): ImportFile {
        val bytes = requireNotNull(javaClass.getResourceAsStream("/import/$name")) { "fixture mancante: $name" }.use { it.readBytes() }
        return ImportReader.read(bytes, utc)
    }

    private fun plan(file: ImportFile, app: ImportAppSnapshot = ImportAppSnapshot(), options: ImportOptions = ImportOptions()) =
        ImportPlanner.plan(file, app, options, utc)

    private fun uuid(s: String): UUID = requireNotNull(parseUuidOrNull(s))
    private fun iso(s: String): Instant = Instant.parse(s)
    private fun dec(s: String) = BigDecimal(s)

    @Test fun emptyAppImportsEverythingAndReimportingIsIdempotent() {
        val file = read("backup-v2-demo-roundtrip.json")
        val emptyApp = ImportAppSnapshot(userEmail = "matteo@example.test", currencyCode = "EUR")
        val plan1 = plan(file, emptyApp, ImportOptions(mode = ImportMode.ADD))
        assertTrue(plan1.isAppEmpty)
        assertEquals(2, plan1.accountsToCreate.size)
        assertEquals(4, plan1.categoriesToCreate.size)
        assertEquals(4, plan1.transactionsToCreate.size)
        assertEquals(1, plan1.recurringRulesToCreate.size)
        assertEquals(1, plan1.budgetsToCreate.size)
        assertEquals(1, plan1.goalsToCreate.size)
        assertTrue(plan1.warnings.isEmpty())

        // Applico in memoria e reimporto lo stesso backup (casi 2 e 3, I3)
        val afterFirst = ImportPlanner.applying(plan1, emptyApp)
        val plan2 = plan(file, afterFirst, ImportOptions(mode = ImportMode.ADD))
        assertFalse(plan2.isAppEmpty)
        assertFalse(plan2.hasAnyChanges)
        assertEquals(0, plan2.totalToCreate)
        assertEquals(0, plan2.totalToUpdate)
        assertEquals(0, plan2.totalToDelete)
        assertEquals(2, plan2.alreadyPresent.accounts)
        assertEquals(4, plan2.alreadyPresent.transactions)
        assertEquals(1, plan2.alreadyPresent.recurringRules)
        assertEquals(1, plan2.alreadyPresent.budgets)
        assertEquals(1, plan2.alreadyPresent.goals)
    }

    @Test fun rejectsReplaceModeForCsv() {
        val file = read("csv-it.csv")
        try {
            plan(file, options = ImportOptions(mode = ImportMode.REPLACE))
            fail("atteso ReplaceNotSupportedForCsv")
        } catch (e: ImportPlanError) {
            assertEquals(ImportPlanError.ReplaceNotSupportedForCsv, e)
        }
    }

    @Test fun handlesConflictsContentDuplicatesArchivedAccountAndWarnings() {
        val file = read("backup-v2-conflicts-and-duplicates.json")
        val accId = uuid("A6000000-0000-4000-8000-000000000001")
        val app = ImportAppSnapshot(
            accounts = listOf(
                // Conto archiviato con lo stesso id del file (caso 16)
                ImportAccountSnapshot(
                    id = accId, name = "Conto Principale", type = "Conto Bancario", initialBalance = dec("1000"),
                    colorHex = "1F7A4D", isArchived = true, createdAt = iso("2026-01-01T00:00:00Z"),
                ),
            ),
            transactions = listOf(
                // Stesso id del file, importo diverso (conflitto I5)
                ImportTransactionSnapshot(
                    id = uuid("D6000000-0000-4000-8000-000000000001"), name = "Affitto", amount = dec("800"), type = "Uscita",
                    category = "Casa", categoryIcon = "house.fill", date = iso("2026-11-01T10:00:00Z"), isDone = true,
                    isFixed = true, notes = "Nell'app", accountId = accId, createdAt = iso("2026-01-01T00:00:00Z"),
                ),
                // Id diverso, stesso giorno/tipo/importo/nome normalizzato/conto (doppione I4)
                ImportTransactionSnapshot(
                    id = uuid("D6000000-0000-4000-8000-000000000002"), name = "Caffe al bar", amount = dec("2.5"), type = "Uscita",
                    category = "Cibo", categoryIcon = "fork.knife", date = iso("2026-11-15T08:10:00Z"), isDone = true,
                    accountId = accId, createdAt = iso("2026-11-15T08:10:00Z"),
                ),
            ),
            budgets = listOf(
                // Id diverso, stessa categoria + mese + anno + conto (caso 31)
                ImportBudgetSnapshot(
                    id = uuid("B6000000-0000-4000-8000-000000000001"), category = "Cibo", categoryIcon = "fork.knife",
                    monthlyLimit = dec("300"), month = 11, year = 2026, accountId = accId, accountName = "Conto Principale",
                    createdAt = iso("2026-11-01T00:00:00Z"),
                ),
            ),
            userEmail = "mio@example.test",
            currencyCode = "EUR",
        )

        val defaultPlan = plan(file, app)
        assertTrue(ImportWarning.DifferentAccount("altro@example.test", "mio@example.test") in defaultPlan.warnings)
        assertTrue(ImportWarning.DifferentCurrency("USD", "EUR") in defaultPlan.warnings)
        assertTrue(defaultPlan.accountsToUpdate.isEmpty()) // il conto archiviato resta archiviato (caso 16)
        assertEquals(1, defaultPlan.conflictsKeptApp.accounts)
        assertEquals(1, defaultPlan.conflictsKeptApp.transactions)
        assertEquals(1, defaultPlan.possibleDuplicates.transactions)
        assertEquals(1, defaultPlan.possibleDuplicates.budgets)
        assertEquals(listOf("Libro Swift"), defaultPlan.transactionsToCreate.map { it.name })
        assertTrue(defaultPlan.budgetsToCreate.isEmpty())

        val overridePlan = plan(
            file, app,
            ImportOptions(mode = ImportMode.ADD, conflictResolution = ImportConflictResolution.USE_FILE, importPossibleDuplicates = true),
        )
        assertEquals(1, overridePlan.accountsToUpdate.size)
        assertFalse(overridePlan.accountsToUpdate[0].isArchived)
        assertEquals(1, overridePlan.transactionsToUpdate.size)
        assertEquals(0, overridePlan.transactionsToUpdate[0].amount.compareTo(dec("850")))
        assertEquals(2, overridePlan.transactionsToCreate.size) // doppione + nuovo
        assertEquals(1, overridePlan.budgetsToCreate.size)
        assertEquals(0, overridePlan.possibleDuplicates.total)
    }

    @Test fun replaceModeAlignsByIdPreservesDefaultCategoriesAndSupportsUndoInvariant() {
        val originalFile = read("backup-v2-demo-roundtrip.json")
        val emptyApp = ImportAppSnapshot(userEmail = "matteo@example.test", currencyCode = "EUR")
        val originalApp = ImportPlanner.applying(plan(originalFile, emptyApp), emptyApp)

        val smallerFile = read("backup-v2-recurring-with-occurrences.json")
        val replacePlan = plan(smallerFile, originalApp, ImportOptions(mode = ImportMode.REPLACE))
        assertEquals(2, replacePlan.accountsToDelete.size)
        assertEquals(1, replacePlan.accountsToCreate.size)
        // «Sport» eliminata; le predefinite (Cibo, Casa, Giroconto) mai (§5.5)
        assertEquals(listOf(uuid("C1000000-0000-4000-8000-000000000004")), replacePlan.categoriesToDelete)
        assertEquals(4, replacePlan.transactionsToDelete.size)
        assertEquals(2, replacePlan.transactionsToCreate.size)
        assertEquals(1, replacePlan.recurringRulesToDelete.size)
        assertEquals(1, replacePlan.recurringRulesToCreate.size)
        assertEquals(1, replacePlan.budgetsToDelete.size)
        assertEquals(1, replacePlan.goalsToDelete.size)

        // Sostituisci, poi Annulla simulato (I8: reimport del backup originale in Sostituisci)
        val replacedApp = ImportPlanner.applying(replacePlan, originalApp)
        val restoredApp = ImportPlanner.applying(plan(originalFile, replacedApp, ImportOptions(mode = ImportMode.REPLACE)), replacedApp)
        assertEquals(originalApp.accounts.map { it.id }.toSet(), restoredApp.accounts.map { it.id }.toSet())
        assertEquals(originalApp.transactions.map { it.id }.toSet(), restoredApp.transactions.map { it.id }.toSet())
        assertEquals(originalApp.recurringRules.map { it.id }.toSet(), restoredApp.recurringRules.map { it.id }.toSet())
        assertEquals(originalApp.budgets.map { it.id }.toSet(), restoredApp.budgets.map { it.id }.toSet())
        assertEquals(originalApp.goals.map { it.id }.toSet(), restoredApp.goals.map { it.id }.toSet())
        for (acc in originalApp.accounts) {
            assertEquals(0, balance(acc.id, originalApp).compareTo(balance(acc.id, restoredApp)))
        }
    }

    @Test fun skipsExistingRecurringRuleAndItsOccurrencesInAddMode() {
        val file = read("backup-v2-recurring-with-occurrences.json")
        val app = ImportAppSnapshot(accounts = listOf(file.accounts[0]), recurringRules = listOf(file.recurringRules[0]))
        val p = plan(file, app, ImportOptions(mode = ImportMode.ADD))
        assertTrue(p.recurringRulesToCreate.isEmpty())
        assertEquals(1, p.alreadyPresent.recurringRules)
        assertTrue(p.transactionsToCreate.isEmpty())
        assertEquals(2, p.alreadyPresent.transactions)
    }

    @Test fun recomposesV1TransfersAndDowngradesOrphanLegs() {
        val p = plan(read("legacy-v1-transfers-recompose.json"), options = ImportOptions(mode = ImportMode.ADD))
        val byId = p.transactionsToCreate.associateBy { it.id.uuidString }
        val leg1 = byId.getValue("21000000-0000-4000-8000-000000000001")
        val leg2 = byId.getValue("21000000-0000-4000-8000-000000000002")
        assertTrue(leg1.isTransfer && leg2.isTransfer)
        // Stesso gruppo calcolato da iOS sugli stessi id
        assertEquals("74C7B389-E5B2-5B3F-B73E-DB5BD8C8DFC6", leg1.transferGroupId)
        assertEquals(leg1.transferGroupId, leg2.transferGroupId)

        val slow1 = byId.getValue("21000000-0000-4000-8000-000000000003")
        val slow2 = byId.getValue("21000000-0000-4000-8000-000000000004")
        val orphan = byId.getValue("21000000-0000-4000-8000-000000000005")
        assertFalse(slow1.isTransfer || slow2.isTransfer || orphan.isTransfer)
        assertTrue(ImportWarning.OrphanTransferLeg(slow1.id, "Trasf lento") in p.warnings)
        assertTrue(ImportWarning.OrphanTransferLeg(slow2.id, "Trasf lento") in p.warnings)
        assertTrue(ImportWarning.OrphanTransferLeg(orphan.id, "Gamba sola") in p.warnings)
    }

    @Test fun downgradesV2OrphanTransferLegWithWarning() {
        val p = plan(read("backup-v2-orphan-transfer.json"), options = ImportOptions(mode = ImportMode.ADD))
        assertEquals(1, p.transactionsToCreate.size)
        val tx = p.transactionsToCreate[0]
        assertFalse(tx.isTransfer)
        assertEquals("", tx.transferGroupId)
        assertTrue(ImportWarning.OrphanTransferLeg(tx.id, "Giroconto orfano") in p.warnings)
    }

    @Test fun handlesAmbiguousV1AccountsNullAccountAndSyntheticFallbackAccount() {
        val p = plan(read("legacy-v1-ambiguous-accounts-and-null.json"), options = ImportOptions(mode = ImportMode.ADD))
        assertTrue(ImportWarning.AmbiguousAccountName("Carta") in p.warnings)
        val firstCarta = uuid("12000000-0000-4000-8000-000000000001")
        val byName = p.transactionsToCreate.associateBy { it.name }
        assertEquals(firstCarta, byName["Ambiguo"]?.accountId) // caso 14
        assertEquals(firstCarta, byName["Senza conto"]?.accountId) // caso 15

        // App e file senza conti: si crea il conto «Importato» (§5.1), con lo stesso id di iOS
        val json = """
            {"exportedAt": "2026-11-29T10:00:00Z", "accounts": [], "transactions": [{
              "id": "22000000-0000-4000-8000-000000000099", "name": "Contanti sparsi", "amount": 12, "type": "Uscita",
              "category": "Cibo", "date": "2026-11-20T10:00:00Z", "isDone": true, "accountName": null
            }]}
        """.trimIndent()
        val fallbackPlan = plan(ImportReader.read(json.toByteArray(), utc))
        assertEquals(1, fallbackPlan.accountsToCreate.size)
        assertEquals("Importato", fallbackPlan.accountsToCreate[0].name)
        assertEquals("3F03784E-8E4D-536E-B8EB-FDA20797B577", fallbackPlan.accountsToCreate[0].id.uuidString)
        assertEquals(fallbackPlan.accountsToCreate[0].id, fallbackPlan.transactionsToCreate[0].accountId)
    }

    @Test fun honorsPreviewAccountMappingOverrides() {
        val file = read("csv-it.csv")
        val existingAccId = uuid("99000000-0000-4000-8000-000000000001")
        val app = ImportAppSnapshot(
            accounts = listOf(
                ImportAccountSnapshot(
                    id = existingAccId, name = "Banca Mia", type = "Conto Bancario",
                    initialBalance = dec("500"), createdAt = iso("2026-01-01T00:00:00Z"),
                ),
            ),
        )
        val csvMain = file.accounts.first { it.name == "Conto Principale" }
        val p = plan(
            file, app,
            ImportOptions(mode = ImportMode.ADD, accountMappingOverrides = mapOf(csvMain.id to ImportAccountMappingTarget.Existing(existingAccId))),
        )
        assertEquals(listOf("Contanti"), p.accountsToCreate.map { it.name })
        assertEquals(existingAccId, p.transactionsToCreate.first { it.name == "=Bonus, trimestrale" }.accountId)
    }

    @Test fun createNewOverrideGivesFreshIdWhenAccountAlreadyExists() {
        val file = read("backup-v2-conflicts-and-duplicates.json")
        val fileAcc = file.accounts[0]
        val app = ImportAppSnapshot(accounts = listOf(fileAcc))
        val p = plan(file, app, ImportOptions(accountMappingOverrides = mapOf(fileAcc.id to ImportAccountMappingTarget.CreateNew)))
        val created = p.accountsToCreate.single()
        assertEquals(ImportDeterministicUuid.make("import-new-account", fileAcc.id.uuidString), created.id)
        assertTrue(p.accountMappings.single().createsNewAccount)
    }

    @Test fun csvDuplicateDetectionMatchesExistingAppTransactionsByContent() {
        val file = read("csv-en.csv")
        val accId = uuid("88000000-0000-4000-8000-000000000001")
        val app = ImportAppSnapshot(
            accounts = listOf(
                ImportAccountSnapshot(
                    id = accId, name = "Main Account", type = "Conto Bancario",
                    initialBalance = dec("1000"), createdAt = iso("2026-01-01T00:00:00Z"),
                ),
            ),
            transactions = listOf(
                ImportTransactionSnapshot(
                    id = uuid("88000000-0000-4000-8000-000000000010"), name = "groceries", amount = dec("54.3"),
                    type = "Uscita", category = "Cibo", date = iso("2026-11-28T15:00:00Z"), accountId = accId,
                    createdAt = iso("2026-11-28T15:00:00Z"),
                ),
            ),
        )
        // 54.3 nell'app contro 54.30 nel file: stesso importo (confronto senza scala, come Decimal iOS)
        val p = plan(file, app, ImportOptions(mode = ImportMode.ADD))
        assertEquals(1, p.possibleDuplicates.transactions)
        assertEquals(listOf("Salary"), p.transactionsToCreate.map { it.name })
    }

    @Test fun everyFixturePlansWithoutCrashAndReimportIsIdempotent() {
        val names = listOf(
            "backup-v2-android-dropnull-rule.json", "backup-v2-conflicts-and-duplicates.json", "backup-v2-demo-roundtrip.json",
            "backup-v2-duplicate-ids-in-file.json", "backup-v2-full.json", "backup-v2-future-features.json",
            "backup-v2-invalid-rows.json", "backup-v2-orphan-transfer.json", "backup-v2-precision-amounts.json",
            "backup-v2-recurring-with-occurrences.json", "legacy-v1-ambiguous-accounts-and-null.json", "legacy-v1-android.json",
            "legacy-v1-ios.json", "legacy-v1-transfers-recompose.json", "csv-de.csv", "csv-en.csv", "csv-es.csv",
            "csv-excel-semicolon-comma.csv", "csv-fr.csv", "csv-it.csv", "csv-ja.csv", "csv-zh-Hans.csv",
        )
        for (name in names) {
            val file = read(name)
            val empty = ImportAppSnapshot()
            val first = plan(file, empty)
            assertTrue(name, first.isAppEmpty)
            assertEquals(name, file.invalidRows, first.invalidRows)
            val second = plan(file, ImportPlanner.applying(first, empty))
            assertEquals(name, 0, second.totalToCreate)
            assertEquals(name, 0, second.totalToUpdate)
            assertEquals(name, 0, second.totalToDelete)
        }
    }

    // Regressioni del collaudo S-71b1

    private fun v1(name: String = "Importato") = ImportReader.read(
        """{"formatVersion":1,"exportedAt":"2026-01-01T00:00:00Z","transactions":[{"id":"D6000000-0000-4000-8000-000000000001","name":"$name","amount":1,"type":"Uscita","date":"2026-01-01T00:00:00Z"}]}""".toByteArray(),
        utc,
    )

    @Test fun duplicateAppTransactionIdsDoNotCrashPlanning() {
        val file = v1()
        val tx = file.transactions.first()
        val p = plan(file, ImportAppSnapshot(transactions = listOf(tx, tx)), ImportOptions(mode = ImportMode.ADD))
        assertEquals(1, p.alreadyPresent.transactions + p.conflictsKeptApp.transactions)
    }

    @Test fun replaceV1RetainsExistingTransferGroupId() {
        val file = v1()
        val imported = file.transactions.first()
        val existing = ImportTransactionSnapshot(
            id = imported.id, name = "Nome locale", amount = imported.amount, type = imported.type, category = imported.category,
            date = imported.date, isTransfer = true, transferGroupId = "E6000000-0000-4000-8000-000000000001",
            createdAt = imported.createdAt,
        )
        val p = plan(file, ImportAppSnapshot(transactions = listOf(existing)), ImportOptions(mode = ImportMode.REPLACE))
        assertNotNull(p.transactionsToUpdate.firstOrNull())
        assertEquals(existing.transferGroupId, p.transactionsToUpdate.first().transferGroupId)
    }

    private fun balance(accountId: UUID, app: ImportAppSnapshot): BigDecimal {
        val initial = app.accounts.firstOrNull { it.id == accountId }?.initialBalance ?: BigDecimal.ZERO
        return app.transactions.filter { it.accountId == accountId && it.isDone }
            .fold(initial) { acc, tx -> if (tx.type == "Entrata") acc + tx.amount else acc - tx.amount }
    }
}
