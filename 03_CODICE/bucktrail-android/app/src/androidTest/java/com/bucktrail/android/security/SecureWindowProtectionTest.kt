package com.bucktrail.android.security

import android.app.Dialog
import android.view.Window
import android.view.WindowManager
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.bucktrail.android.MainActivity
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SecureWindowProtectionTest {
    @Test
    fun keepsProtectionUntilBothOwnersReleaseAndPreservesAnExistingFlag() {
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                val window = requireNotNull(Dialog(activity).window)
                SecureWindowProtection.acquire(window)
                SecureWindowProtection.acquire(window)
                SecureWindowProtection.release(window)
                assertTrue(window.isSecure)
                SecureWindowProtection.release(window)
                assertFalse(window.isSecure)

                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                SecureWindowProtection.acquire(window)
                SecureWindowProtection.release(window)
                assertTrue(window.isSecure)
            }
        }
    }

    private val Window.isSecure: Boolean
        get() = attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0
}
