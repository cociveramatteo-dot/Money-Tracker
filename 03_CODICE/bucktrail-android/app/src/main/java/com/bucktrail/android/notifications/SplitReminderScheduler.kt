package com.bucktrail.android.notifications

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.R
import com.bucktrail.android.data.LedgerState
import com.bucktrail.android.data.PrefsState
import com.bucktrail.android.domain.SplitReminderExpenseInfo
import com.bucktrail.android.domain.SplitReminderPlanner
import com.bucktrail.android.domain.SplitReminderRequest
import com.bucktrail.android.ui.Fmt
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

/**
 * Pianificazione dei promemoria crediti aperti (§6.7, parità con `SplitReminderScheduler.swift`).
 * Completamente additiva: non tocca `Notifications.kt` né le altre notifiche dell'app (budget, fisse, obiettivi, saldo, report).
 */
class SplitReminderScheduler(private val app: Context) {
    private val alarms get() = app.getSystemService(AlarmManager::class.java)
    private val prefs by lazy { app.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE) }

    @Volatile
    private var lastApplied: List<SplitReminderRequest>? = null

    /** Costruisce il piano a partire dallo stato reale (`null` in modalità demo: non tocca i promemoria reali). */
    fun buildPlan(
        ledger: LedgerState,
        prefsState: PrefsState,
        now: Instant = Instant.now(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): List<SplitReminderRequest>? {
        if (ledger.demo) return null
        if (!prefsState.notificationsEnabled || !SplitReminderPlanner.isValidReminderDays(prefsState.splitsReminderDays)) {
            return emptyList()
        }
        val index = ledger.splitIndex(prefsState.currencyCode)
        if (index.primarySplitIdByExpenseId.isEmpty()) return emptyList()

        val txById = ledger.transactions.mapNotNull { tx ->
            runCatching { UUID.fromString(tx.id) }.getOrNull()?.let { id ->
                id to SplitReminderExpenseInfo(id = id, name = tx.name, date = Instant.ofEpochMilli(tx.date))
            }
        }.toMap()
        val createdBySplitId = ledger.splits.mapNotNull { s ->
            runCatching { UUID.fromString(s.id) }.getOrNull()?.let { it to Instant.ofEpochMilli(s.createdAt) }
        }.toMap()

        return SplitReminderPlanner.plan(
            index = index,
            splitCreatedAt = createdBySplitId,
            expenses = txById,
            reminderDays = prefsState.splitsReminderDays,
            hideAmounts = prefsState.hideBalance,
            now = now,
            zone = zone,
            title = app.getString(R.string.split_reminder_title),
            bodyWithAmount = { name, amount -> app.getString(R.string.split_reminder_body, name, amount) },
            bodyHidden = { name -> app.getString(R.string.split_reminder_body_hidden, name) },
            money = { Fmt.currency(it, prefsState.currencyCode) },
        )
    }

    /** Idempotente: annulla i promemoria `split-*` precedenti e programma quelli del nuovo piano. */
    @Synchronized
    fun apply(plan: List<SplitReminderRequest>) {
        if (lastApplied == plan) return
        lastApplied = plan

        val previousIds = prefs.getStringSet(KEY_SCHEDULED_IDS, emptySet()).orEmpty()
        for (id in previousIds) {
            cancelAlarm(id)
        }

        val scheduledIds = HashSet<String>(plan.size)
        var failures = 0
        for (request in plan) {
            try {
                setAlarm(request)
                scheduledIds.add(request.identifier)
            } catch (e: Exception) {
                failures += 1
                Log.w(TAG, "split reminder scheduling failed for ${request.identifier}", e)
            }
        }
        prefs.edit().putStringSet(KEY_SCHEDULED_IDS, scheduledIds).apply()
        if (failures > 0) {
            lastApplied = null
        }
    }

    fun cancelAll() = apply(emptyList())

    private fun pendingIntent(request: SplitReminderRequest): PendingIntent =
        PendingIntent.getBroadcast(
            app,
            0,
            Intent(app, SplitReminderReceiver::class.java)
                .setData(Uri.parse("bucktrail://split-alarm/${request.identifier}"))
                .putExtra(SplitReminderReceiver.EXTRA_ID, request.identifier)
                .putExtra(SplitReminderReceiver.EXTRA_TITLE, request.title)
                .putExtra(SplitReminderReceiver.EXTRA_BODY, request.body),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    private fun cancelAlarm(id: String) {
        val pi = PendingIntent.getBroadcast(
            app,
            0,
            Intent(app, SplitReminderReceiver::class.java).setData(Uri.parse("bucktrail://split-alarm/$id")),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE,
        ) ?: return
        alarms.cancel(pi)
        pi.cancel()
    }

    private fun setAlarm(request: SplitReminderRequest) {
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, request.fireDate.toEpochMilli(), pendingIntent(request))
    }

    companion object {
        private const val TAG = "SplitReminderScheduler"
        private const val PREFS_NAME = "bucktrail_split_reminders"
        private const val KEY_SCHEDULED_IDS = "scheduled_ids"
    }
}

/** Ricevitore dedicato per i promemoria crediti aperti (`split-*`). */
class SplitReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        val title = intent.getStringExtra(EXTRA_TITLE).orEmpty()
        val body = intent.getStringExtra(EXTRA_BODY).orEmpty()
        if (title.isBlank() || body.isBlank()) return
        Notifier.post(context, id, NotificationTexts.Content(title, body))
    }

    companion object {
        const val EXTRA_ID = "id"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
    }
}

/** Dopo il riavvio del telefono riprogramma i promemoria crediti dai dati reali. */
class SplitReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Receiver esportato (necessario per BOOT_COMPLETED): ignora intent espliciti con altre azioni.
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val app = context.applicationContext as BucktrailApplication
        val result = goAsync()
        app.appScope.launch {
            try {
                val prefsState = app.prefs.state.first()
                val ledger = app.repository.snapshot()
                val plan = app.splitReminders.buildPlan(ledger, prefsState)
                if (plan != null) app.splitReminders.apply(plan)
            } finally {
                result.finish()
            }
        }
    }
}
