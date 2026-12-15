package com.bucktrail.android

import android.os.Bundle
import androidx.fragment.app.FragmentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import java.io.IOException
import com.bucktrail.android.security.AppLockGate
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import com.bucktrail.android.ui.BucktrailApp
import com.bucktrail.android.ui.components.BucktrailOpeningOverlay
import com.bucktrail.android.ui.components.OpeningGate
import com.bucktrail.android.ui.theme.BucktrailTheme

class MainActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            BucktrailTheme {
                // Apertura: sopra a tutto, anche prima del blocco biometrico e del login; solo all'avvio da app chiusa.
                Box(Modifier.fillMaxSize()) {
                    AppLockGate { BucktrailApp() }
                    if (!OpeningGate.finished) BucktrailOpeningOverlay()
                }
            }
        }
        val app = application as BucktrailApplication
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                val syncStatus = app.syncService.status
                combine(app.repository.state, app.auth.session, syncStatus) { ledger, session, _ ->
                    ledger to com.bucktrail.android.memory.MemoryIdentity(session?.userId, ledger.demo)
                }.collect { (ledger, identity) ->
                    try {
                        app.bankInboxStore.refreshMemory(ledger, identity, app.canIndexBankMemory(identity))
                    } catch (_: IOException) {
                        // The inbox and memory can be retried on the next ledger emission.
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        completeAppleSignInIfNeeded(intent)
    }

    /** Ritorno da «Continua con Apple» (browser): scambia il refresh token con la sessione. */
    private fun completeAppleSignInIfNeeded(intent: android.content.Intent?) {
        val token = com.bucktrail.android.auth.SocialSignInCoordinator.refreshTokenFrom(intent?.dataString) ?: return
        val app = application as BucktrailApplication
        lifecycleScope.launch { app.socialAuth.completeApple(token) }
    }

    override fun onResume() {
        super.onResume()
        // Calendario delle aperture (scorciatoie di Statistiche).
        com.bucktrail.android.ui.shortcuts.AppOpenLog.record(this)
    }
}
