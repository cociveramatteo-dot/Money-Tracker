package com.bucktrail.android.banknotif

/**
 * Feature flags for bank/Wallet notifications (S-93a, 2026-12-09).
 * Same flag names on iOS and Android.
 */
object BankFeatureFlags {
    /**
     * Generic bank/SMS/Nexi notifications, bank profiles, bank account catalog, and fused bank transfers.
     * Archived (`false`) for 1.0 launch; only Wallet + last 4 digits remain active.
     */
    const val genericNotificationsEnabled: Boolean = false

    /**
     * «Cosa ha imparato Bucktrail» user-facing panel in Settings → Automations.
     * Hidden (`false`) for 1.0 launch; internal memory continues running.
     */
    const val memoryPanelEnabled: Boolean = false

    /** Official Google Wallet package(s) accepted when generic notifications are archived. */
    val androidWalletPackages: Set<String> = setOf(
        BankAccountIdentity.GOOGLE_WALLET_SOURCE_ID,
    )
}
