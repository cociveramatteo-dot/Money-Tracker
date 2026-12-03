package com.bucktrail.android.ui

import android.graphics.Bitmap
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File

internal fun captureStressScreen(area: String, step: String) {
    val instrumentation = InstrumentationRegistry.getInstrumentation()
    val mode = InstrumentationRegistry.getArguments().getString("stressMode") ?: return
    instrumentation.waitForIdleSync()
    val bitmap = checkNotNull(instrumentation.uiAutomation.takeScreenshot())
    try {
        val directory = File(instrumentation.targetContext.cacheDir, area).apply { mkdirs() }
        File(directory, "android-$mode-$step.png").outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
    } finally {
        bitmap.recycle()
    }
}
