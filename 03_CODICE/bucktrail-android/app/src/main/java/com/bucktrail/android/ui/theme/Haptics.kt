package com.bucktrail.android.ui.theme

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType

/** Interruttore «Vibrazioni»: acceso finché non lo spegni. Lettura sincrona, serve a ogni tocco. */
object Haptics {
    private const val FILE = "haptics"
    private var cached by mutableStateOf<Boolean?>(null)

    fun isEnabled(context: Context): Boolean =
        cached ?: context.getSharedPreferences(FILE, Context.MODE_PRIVATE).getBoolean("enabled", true).also { cached = it }

    fun setEnabled(context: Context, value: Boolean) {
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().putBoolean("enabled", value).apply()
        cached = value
    }

    /** Tutte le vibrazioni dell'app passano da qui. */
    class Gated(private val context: Context, private val system: HapticFeedback) : HapticFeedback {
        override fun performHapticFeedback(hapticFeedbackType: HapticFeedbackType) {
            if (isEnabled(context)) system.performHapticFeedback(hapticFeedbackType)
        }
    }
}
