package com.bucktrail.android.banknotif

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationManagerCompat
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.banknotif.engine.NotificationChannel
import com.bucktrail.android.banknotif.engine.NotificationEnvelope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

/**
 * Ascolta le notifiche SOLO delle app bancarie scelte dall'utente (§11.1, S-83f).
 * - Nessun `QUERY_ALL_PACKAGES`, nessun SMS, nessun foreground service.
 * - Se `sbn.packageName` non è nella whitelist, ritorna PRIMA di leggere `extras`.
 */
class BankNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val statusBar = sbn ?: return
        val pkg = statusBar.packageName ?: return
        if (pkg == packageName) return

        // Con notifiche generiche archiviate (S-93a), accetta SOLO il pacchetto ufficiale Google Wallet
        // senza leggere extras né annotare altre app.
        if (!BankFeatureFlags.genericNotificationsEnabled) {
            if (pkg !in BankFeatureFlags.androidWalletPackages) return
            val app = applicationContext as? BucktrailApplication ?: return
            val snap = app.bankInboxStore.state.value
            if (!snap.enabled) return
        } else {
            // Annota in memoria solo il packageName per la lista «app recenti» (senza leggere extras)
            BankListenerRuntime.recordObservedPackage(pkg)
            val app = applicationContext as? BucktrailApplication ?: return
            val snap = app.bankInboxStore.state.value
            if (!snap.enabled) return
            if (pkg !in snap.allowedPackages) return
        }

        val app = applicationContext as? BucktrailApplication ?: return

        val notif = statusBar.notification ?: return
        if ((notif.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
        if ((notif.flags and Notification.FLAG_ONGOING_EVENT) != 0) return

        val extras = notif.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val subtitle = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        val plainText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
        val body = bigText?.takeIf { it.isNotBlank() } ?: plainText
        if (title.isBlank() && body.isBlank()) return

        val label = KnownBankApps.labelForPackage(pkg)
        val envelope = NotificationEnvelope(
            channel = NotificationChannel.ANDROID_NOTIFICATION,
            sourceId = pkg,
            sourceLabel = label,
            title = title,
            subtitle = subtitle,
            body = body,
            postedAtEpochSeconds = statusBar.postTime / 1000L,
            deliveryIdentity = "${statusBar.key}|${statusBar.postTime}",
        )
        app.appScope.launch {
            app.bankInboxStore.ingest(envelope, appCurrency = app.prefs.state.first().currencyCode, fromListener = true)
        }
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        runCatching {
            requestRebind(ComponentName(this, BankNotificationListener::class.java))
        }
    }
}

object BankListenerRuntime {
    private val _observedPackages = MutableStateFlow<Set<String>>(emptySet())
    val observedPackages: StateFlow<Set<String>> = _observedPackages.asStateFlow()

    fun recordObservedPackage(pkg: String) {
        if (pkg.isBlank() || pkg in _observedPackages.value) return
        _observedPackages.value = (_observedPackages.value + pkg).take(50).toSet()
    }

    fun isNotificationAccessGranted(context: Context): Boolean =
        context.packageName in NotificationManagerCompat.getEnabledListenerPackages(context)

    fun openNotificationListenerSettings(context: Context) {
        runCatching {
            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }
}

/**
 * Elenco banche italiane/europee note (senza usare `QUERY_ALL_PACKAGES`, §11.1).
 * I nomi pacchetto diversi da `com.unicredit` (verificato in S-83b/q2) sono solo proposte
 * per il selettore locale; l'utente può sempre scegliere qualunque app osservata.
 */
object KnownBankApps {
    data class BankEntry(val packageName: String, val label: String, val duplicateWarning: Boolean = false)

    val entries: List<BankEntry> = listOf(
        BankEntry("com.unicredit", "UniCredit"),
        BankEntry("com.intesasanpaolo.mobile", "Intesa Sanpaolo"),
        BankEntry("com.isybank.app", "Isybank"),
        BankEntry("com.fineco.it", "Fineco"),
        BankEntry("com.revolut.revolut", "Revolut"),
        BankEntry("it.poste.postepay", "PostePay"),
        BankEntry("it.poste.bancoposta", "BancoPosta"),
        BankEntry("com.bbva.bbvacontigo", "BBVA"),
        BankEntry("de.number26.android", "N26"),
        BankEntry("it.hype.app", "Hype"),
        BankEntry("com.ing.mobile", "ING"),
        BankEntry("it.nexi.nexipay", "Nexi Pay", duplicateWarning = true),
        BankEntry("com.google.android.apps.walletnfcrel", "Google Wallet", duplicateWarning = true)
    )

    fun labelForPackage(pkg: String): String =
        entries.firstOrNull { it.packageName == pkg }?.label ?: pkg

    fun hasPotentialDuplicateSelection(packages: Set<String>): Boolean {
        val hasWalletOrNexi = packages.any { pkg -> entries.any { it.packageName == pkg && it.duplicateWarning } }
        val hasBank = packages.any { pkg -> entries.any { it.packageName == pkg && !it.duplicateWarning } }
        return hasWalletOrNexi && hasBank
    }
}
