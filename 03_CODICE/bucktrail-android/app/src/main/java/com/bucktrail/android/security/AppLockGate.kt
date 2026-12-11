package com.bucktrail.android.security

import android.content.Context
import android.content.ContextWrapper
import android.os.Build
import androidx.biometric.BiometricPrompt

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.SecureFlagPolicy
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.DialogStatusBarEffect
import com.bucktrail.android.ui.components.BucktrailBrandMark
import com.bucktrail.android.ui.components.BucktrailOpeningOverlay
import com.bucktrail.android.ui.components.OpeningGate
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo

/**
 * Blocco app (§4.10): se attivo e il dispositivo ha uno sblocco locale, copre subito l'app
 * dal passaggio in pausa/Recents (con `FLAG_SECURE`), blocca in background e mantiene la
 * schermata Bucktrail al rientro finché l'utente non si autentica (biometria o codice).
 * Il velo usa anche una finestra dedicata, così copre i fogli e i dialoghi aperti.
 */
@Composable
fun AppLockGate(content: @Composable () -> Unit) {
    val context = LocalContext.current
    val app = context.applicationContext as BucktrailApplication
    val prefs by app.prefs.state.collectAsStateWithLifecycle(initialValue = null)
    val protectionActive = prefs?.appLockEnabled == true && Authenticator.isAvailable(context)
    val enabled by rememberUpdatedState(protectionActive)
    var locked by remember { mutableStateOf<Boolean?>(null) }
    var obscured by remember { mutableStateOf(false) }
    var request by remember { mutableIntStateOf(0) }
    var consumedRequest by remember { mutableIntStateOf(0) }
    var prompting by remember { mutableStateOf(false) }
    val owner = LocalLifecycleOwner.current
    var isForeground by remember { mutableStateOf(owner.lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) }
    var isResumed by remember { mutableStateOf(owner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    var backgroundGeneration by remember { mutableIntStateOf(0) }
    val activity = context.fragmentActivity()
    val appName = stringResource(R.string.app_name)
    val reason = stringResource(R.string.blocco_motivo)

    LaunchedEffect(prefs != null, protectionActive) {
        if (prefs == null) return@LaunchedEffect
        if (locked == null) {
            locked = protectionActive
            if (protectionActive) request++
        } else if (!protectionActive) {
            locked = false
            obscured = false
            consumedRequest = request
        }
    }
    DisposableEffect(activity, protectionActive) {
        val window = activity?.window
        if (window != null && protectionActive) SecureWindowProtection.acquire(window)
        onDispose { if (window != null && protectionActive) SecureWindowProtection.release(window) }
    }
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> isForeground = true
                Lifecycle.Event.ON_PAUSE -> {
                    isResumed = false
                    if (enabled) obscured = true
                }
                Lifecycle.Event.ON_STOP -> {
                    isForeground = false
                    backgroundGeneration++
                    if (enabled) {
                        obscured = true
                        locked = true
                        if (!prompting) request++
                    }
                }
                Lifecycle.Event.ON_RESUME -> {
                    isForeground = true
                    isResumed = true
                    if (locked == false) obscured = false
                }
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(activity, protectionActive) {
        if (activity == null || !protectionActive) return@LaunchedEffect
        // Consume one request without restarting the coroutine that owns the prompt.
        // All'avvio da app chiusa prima l'animazione di apertura, poi lo sblocco.
        snapshotFlow { request.takeIf { isForeground && locked == true && it != consumedRequest && OpeningGate.finished } }
            .collect { next ->
                if (next == null || next == consumedRequest) return@collect
                consumedRequest = next
                val generation = backgroundGeneration
                prompting = true
                try {
                    val method = Authenticator.authenticateMethod(activity, appName, reason)
                    if (enabled && acceptsAppUnlock(method, Build.VERSION.SDK_INT, generation, backgroundGeneration, isForeground)) {
                        locked = false
                        if (isResumed) obscured = false
                    }
                } finally {
                    prompting = false
                }
            }
    }

    val shieldVisible = locked != false || obscured
    val showUnlockButton = locked == true && !prompting && request == consumedRequest
    val retry: () -> Unit = {
        if (locked == true && !prompting && request == consumedRequest) request++
    }

    Box(Modifier.fillMaxSize().background(Bt.colors.paper)) {
        if (locked != null) content()
        AnimatedVisibility(shieldVisible, enter = EnterTransition.None, exit = fadeOut(tween(150))) {
            LockOverlay(showUnlockButton = showUnlockButton, onUnlock = retry)
        }
    }
    if (locked == true || obscured) Dialog(
        onDismissRequest = {},
        properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false, securePolicy = SecureFlagPolicy.SecureOn, usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        DialogStatusBarEffect()
        LockOverlay(showUnlockButton = showUnlockButton, onUnlock = retry)
    }
}

internal fun acceptsAppUnlock(
    method: Int?, sdk: Int, attemptGeneration: Int, backgroundGeneration: Int, isForeground: Boolean,
): Boolean {
    if (method == null) return false
    // Older Android launches a dedicated Activity for its system credential.
    // Its result can be delivered before ON_START; the cover itself stays until ON_RESUME.
    val returningFromCredential = sdk < Build.VERSION_CODES.R &&
        method == BiometricPrompt.AUTHENTICATION_RESULT_TYPE_DEVICE_CREDENTIAL &&
        backgroundGeneration == attemptGeneration + 1
    return returningFromCredential || (isForeground && backgroundGeneration == attemptGeneration)
}

private tailrec fun Context.fragmentActivity(): FragmentActivity? = when (this) {
    is FragmentActivity -> this
    is ContextWrapper -> baseContext.fragmentActivity()
    else -> null
}

@Composable
private fun LockOverlay(showUnlockButton: Boolean, onUnlock: () -> Unit) {
    val c = Bt.colors
    Box(Modifier.fillMaxSize().background(c.paper).testTag("app_lock_cover"), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            BucktrailBrandMark()
            if (showUnlockButton) {
                Box(
                    Modifier
                        .padding(top = 12.dp)
                        .widthIn(min = 160.dp)
                        .heightIn(min = 52.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(c.ink)
                        .clickable(role = Role.Button, onClick = onUnlock)
                        .padding(horizontal = 24.dp)
                        .testTag("btn_unlock"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(stringResource(R.string.blocco_sblocca), style = Typo.rowName.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = c.surface)
                }
            }
        }
        if (!OpeningGate.finished) BucktrailOpeningOverlay()
    }
}
