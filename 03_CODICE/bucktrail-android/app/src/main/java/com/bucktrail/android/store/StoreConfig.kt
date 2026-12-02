package com.bucktrail.android.store

import com.bucktrail.android.BuildConfig

/**
 * Punto unico di configurazione per prova e acquisto in-app Android (S-92).
 *
 * In debug `STORE_PAYWALL_ENABLED` è `true` (provabile con simulatore/FakeBillingGateway).
 * In release resta `false` finché Matteo non configura Play Console (S-92q2) e Supabase (S-92q4).
 */
object StoreConfig {
    const val FULL_PRODUCT_ID = "bucktrail.full"
    const val TRIAL_DURATION_SECONDS: Long = 7L * 24L * 60L * 60L
    const val HOME_BANNER_THRESHOLD_SECONDS: Long = 2L * 24L * 60L * 60L
    const val SERVER_CLOCK_REFRESH_INTERVAL_SECONDS: Long = 6L * 60L * 60L
    const val INITIAL_LOAD_TIMEOUT_MS: Long = 3_000L

    val playLicensePublicKey: String
        get() = BuildConfig.PLAY_LICENSE_PUBLIC_KEY

    val isPlayLicenseKeyConfigured: Boolean
        get() = playLicensePublicKey.isNotBlank() && !playLicensePublicKey.contains("[DA COMPLETARE]")

    val isPaywallEnabled: Boolean
        get() = BuildConfig.STORE_PAYWALL_ENABLED

    const val PRIVACY_URL_IT = "https://bucktrailapp.com/privacy.html"
    const val PRIVACY_URL_EN = "https://bucktrailapp.com/privacy-en.html"
    const val TERMS_URL_IT = "https://bucktrailapp.com/termini.html"
    const val TERMS_URL_EN = "https://bucktrailapp.com/terms-en.html"
    const val PLAY_SUBSCRIPTIONS_URL = "https://play.google.com/store/account/orderhistory"
}
