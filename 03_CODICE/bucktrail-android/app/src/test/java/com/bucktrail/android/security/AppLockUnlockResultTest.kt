package com.bucktrail.android.security

import androidx.biometric.BiometricPrompt.AUTHENTICATION_RESULT_TYPE_BIOMETRIC
import androidx.biometric.BiometricPrompt.AUTHENTICATION_RESULT_TYPE_DEVICE_CREDENTIAL
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppLockUnlockResultTest {
    @Test
    fun onlyAResultForTheCurrentCycleReleasesTheLock() {
        assertTrue(acceptsAppUnlock(AUTHENTICATION_RESULT_TYPE_BIOMETRIC, 36, 4, 4, true))
        assertFalse(acceptsAppUnlock(AUTHENTICATION_RESULT_TYPE_BIOMETRIC, 36, 4, 4, false))
        assertFalse(acceptsAppUnlock(AUTHENTICATION_RESULT_TYPE_BIOMETRIC, 36, 4, 5, true))
        assertFalse(acceptsAppUnlock(null, 36, 4, 4, true))
    }

    @Test
    fun legacySystemPinCanReturnBeforeStartForOneCredentialTransition() {
        assertTrue(acceptsAppUnlock(AUTHENTICATION_RESULT_TYPE_DEVICE_CREDENTIAL, 29, 4, 5, false))
        assertFalse(acceptsAppUnlock(AUTHENTICATION_RESULT_TYPE_DEVICE_CREDENTIAL, 29, 4, 6, true))
        assertFalse(acceptsAppUnlock(AUTHENTICATION_RESULT_TYPE_BIOMETRIC, 29, 4, 5, true))
        assertFalse(acceptsAppUnlock(AUTHENTICATION_RESULT_TYPE_DEVICE_CREDENTIAL, 30, 4, 5, true))
    }
}
