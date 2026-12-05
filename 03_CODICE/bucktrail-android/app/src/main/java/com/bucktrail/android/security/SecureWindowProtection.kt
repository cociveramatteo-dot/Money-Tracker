package com.bucktrail.android.security

import android.view.Window
import android.view.WindowManager
import java.util.WeakHashMap

/** Shares FLAG_SECURE between the app lock and sensitive sheets on the main thread. */
internal object SecureWindowProtection {
    private data class Owners(val startedSecure: Boolean, var count: Int = 0)
    private val protected = WeakHashMap<Window, Owners>()

    fun acquire(window: Window) {
        val owners = protected.getOrPut(window) {
            Owners(window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0)
        }
        owners.count++
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    fun release(window: Window) {
        val owners = protected[window] ?: return
        if (--owners.count == 0) {
            protected.remove(window)
            if (!owners.startedSecure) window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
}
