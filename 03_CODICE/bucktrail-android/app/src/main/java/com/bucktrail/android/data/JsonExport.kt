package com.bucktrail.android.data

import com.bucktrail.android.domain.Amounts
import com.bucktrail.android.domain.PrettyJson
import com.bucktrail.android.domain.PrettyJson.Num
import com.bucktrail.android.domain.SplitParticipantCodec
import java.math.BigDecimal
import java.time.Instant
import java.time.temporal.ChronoUnit

/**
 * Export completo del profilo (§5.6, GDPR art. 20): conti, movimenti, budget e obiettivi; non include regole né categorie.
 * S-80o: `splits` e `splitPayments` (stesso formato di iOS `SplitExport.swift`) solo se non vuoti → file identico per chi non li usa.
 */
object JsonExport {
    const val FILE_NAME = "i-miei-dati-moneytracker.json"

    private fun iso(millis: Long) = Instant.ofEpochMilli(millis).truncatedTo(ChronoUnit.SECONDS).toString()
    private fun money(cents: Long) = Num(Amounts.fromCents(cents).stripTrailingZeros().toPlainString())
    private fun id(raw: String) = raw.uppercase()

    fun build(
        accounts: List<AccountEntity>, transactions: List<TransactionEntity>, budgets: List<BudgetEntity>, goals: List<GoalEntity>,
        exportedAt: Instant, userEmail: String? = null,
        splits: List<SplitEntity> = emptyList(), splitPayments: List<SplitPaymentEntity> = emptyList(),
    ): String {
        val names = accounts.associate { it.id to it.name }
        fun Map<String, Any?>.dropNull() = filterValues { it != null }
        val root = mapOf(
            "exportedAt" to exportedAt.truncatedTo(ChronoUnit.SECONDS).toString(),
            "userEmail" to userEmail,
            "accounts" to accounts.map {
                mapOf("id" to id(it.id), "name" to it.name, "type" to it.type, "initialBalance" to money(it.initialBalanceCents),
                    "isArchived" to it.isArchived, "isExcludedFromTotal" to it.isExcludedFromTotal, "createdAt" to iso(it.createdAt))
            },
            "transactions" to transactions.map {
                mapOf("id" to id(it.id), "name" to it.name, "type" to it.type, "category" to it.category, "notes" to it.notes,
                    "amount" to money(it.amountCents), "date" to iso(it.date), "createdAt" to iso(it.createdAt), "isDone" to it.isDone,
                    "isFixed" to it.isFixed, "isTransfer" to it.isTransfer, "accountName" to it.accountId?.let { a -> names[a] }).dropNull()
            },
            "budgets" to budgets.map {
                mapOf("id" to id(it.id), "category" to it.category, "monthlyLimit" to money(it.monthlyLimitCents), "month" to Num("${it.month}"),
                    "year" to Num("${it.year}"), "accountName" to it.accountId?.let { a -> names[a] }).dropNull()
            },
            "goals" to goals.map {
                mapOf("id" to id(it.id), "name" to it.name, "targetAmount" to money(it.targetCents), "currentAmount" to money(it.currentCents),
                    "deadline" to it.deadline?.let(::iso), "isCompleted" to it.isCompleted).dropNull()
            },
            "splits" to splits.takeIf { it.isNotEmpty() }
                ?.sortedWith(compareBy<SplitEntity> { it.createdAt }.thenBy { id(it.id) })
                ?.map { split(it).dropNull() },
            "splitPayments" to splitPayments.takeIf { it.isNotEmpty() }
                ?.sortedWith(compareBy<SplitPaymentEntity> { it.date }.thenBy { it.createdAt }.thenBy { id(it.id) })
                ?.map {
                    mapOf("id" to id(it.id), "splitId" to id(it.splitId), "participantId" to it.participantId?.let(::id), "kind" to it.kind,
                        "amount" to decimal(it.amount), "transactionId" to it.transactionId?.let(::id), "date" to iso(it.date),
                        "createdAt" to iso(it.createdAt)).dropNull()
                },
        ).dropNull()
        return PrettyJson.write(root)
    }

    /** Importo decimale esatto come numero JSON (come `Decimal` su iOS); un valore illeggibile resta testo, senza perdita. */
    private fun decimal(raw: String): Any = raw.trim().toBigDecimalOrNull()?.let { Num(plain(it)) } ?: raw
    private fun plain(v: BigDecimal) = if (v.signum() == 0) "0" else v.stripTrailingZeros().toPlainString()

    /** Partecipanti leggibili ordinati per `(order, id)`; JSON rotto (split «Da sistemare») → copia esatta in `participantsJSON`. */
    private fun split(s: SplitEntity): Map<String, Any?> {
        val decoded = SplitParticipantCodec.decode(s.participantsJson)
        return mapOf(
            "id" to id(s.id), "expenseTransactionId" to id(s.expenseTransactionId), "direction" to s.direction,
            "schemaVersion" to Num("${s.schemaVersion}"), "mode" to s.mode, "includeMe" to s.includeMe,
            "participants" to decoded?.sortedWith(compareBy({ it.order }, { it.id.toString().uppercase() }))?.map { p ->
                mapOf("id" to p.id.toString().uppercase(), "name" to p.name, "order" to Num("${p.order}"),
                    "owed" to p.owed?.let { Num(plain(it)) }, "settledAt" to p.settledAt?.let { iso(it.toEpochMilli()) })
                    .filterValues { it != null }
            },
            "participantsJSON" to if (decoded == null) s.participantsJson else null,
            "archivedAt" to s.archivedAt?.let(::iso), "ruleId" to s.ruleId?.let(::id), "createdAt" to iso(s.createdAt),
        )
    }
}
