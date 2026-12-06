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
import com.bucktrail.android.ui.BucktrailApp
import com.bucktrail.android.ui.theme.BucktrailTheme

class MainActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { BucktrailTheme { AppLockGate { BucktrailApp() } } }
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
}
