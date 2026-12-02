package com.bucktrail.android.store

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

enum class PaywallContext {
    ONBOARDING,
    WRITE_ATTEMPT,
    EXPIRED,
    SETTINGS_UPGRADE
}

/**
 * Punto unico di blocco in sola lettura su Android (§7, S-92g).
 * Usato sia dai punti Compose (`guardWrite`) sia come seconda cintura in `AppViewModel`.
 */
class FullAccessGate(private val repository: EntitlementRepository) {
    private val _presentedPaywall = MutableStateFlow<PaywallContext?>(null)
    val presentedPaywall: StateFlow<PaywallContext?> = _presentedPaywall.asStateFlow()

    val canWrite: Boolean
        get() = repository.canWrite

    fun openPaywall(context: PaywallContext) {
        _presentedPaywall.value = context
    }

    fun dismissPaywall() {
        _presentedPaywall.value = null
    }

    inline fun guardWrite(
        context: PaywallContext = PaywallContext.WRITE_ATTEMPT,
        onAllowed: () -> Unit
    ): Boolean {
        if (canWrite) {
            onAllowed()
            return true
        }
        openPaywall(context)
        return false
    }

    fun allowWriteOrPrompt(context: PaywallContext = PaywallContext.WRITE_ATTEMPT): Boolean {
        if (canWrite) return true
        openPaywall(context)
        return false
    }
}
