package com.bucktrail.android.security

import android.view.WindowManager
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
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.bucktrail.android.BucktrailApplication
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.DialogStatusBarEffect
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
    val enabled by rememberUpdatedState(prefs?.appLockEnabled == true)
    var locked by remember { mutableStateOf<Boolean?>(null) }
    var obscured by remember { mutableStateOf(false) }
    var needsAutoUnlock by remember { mutableStateOf(false) }
    var manualRequest by remember { mutableIntStateOf(0) }
    var prompting by remember { mutableStateOf(false) }
    val owner = LocalLifecycleOwner.current
    var isForeground by remember { mutableStateOf(owner.lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) }
    val activity = context as? FragmentActivity
    val appName = stringResource(R.string.app_name)
    val reason = stringResource(R.string.blocco_motivo)

    val protectionActive = prefs?.appLockEnabled == true && Authenticator.isAvailable(context)

    LaunchedEffect(prefs != null) {
        if (prefs != null && locked == null) {
            val initialLocked = enabled && Authenticator.isAvailable(context)
            locked = initialLocked
            needsAutoUnlock = initialLocked
        }
    }
    LaunchedEffect(protectionActive, activity) {
        val window = activity?.window ?: return@LaunchedEffect
        if (protectionActive) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            locked = false
            obscured = false
            needsAutoUnlock = false
        }
    }
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> isForeground = true
                Lifecycle.Event.ON_PAUSE -> {
                    if (enabled && !prompting && Authenticator.isAvailable(context)) {
                        obscured = true
                    }
                }
                Lifecycle.Event.ON_STOP -> {
                    isForeground = false
                    if (enabled && !prompting && Authenticator.isAvailable(context)) {
                        obscured = true
                        locked = true
                        needsAutoUnlock = true
                    }
                }
                Lifecycle.Event.ON_RESUME -> {
                    isForeground = true
                    if (locked == false) {
                        obscured = false
                    }
                }
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(isForeground, locked, needsAutoUnlock, manualRequest) {
        val shouldPrompt = isForeground && locked == true && (needsAutoUnlock || manualRequest > 0)
        if (shouldPrompt && activity != null && !prompting) {
            needsAutoUnlock = false
            manualRequest = 0
            prompting = true
            try {
                if (Authenticator.authenticate(activity, appName, reason)) {
                    locked = false
                    obscured = false
                }
            } finally {
                prompting = false
            }
        }
    }

    val shieldVisible = locked != false || obscured
    val showUnlockButton = locked == true && !prompting && !needsAutoUnlock

    Box(Modifier.fillMaxSize().background(Bt.colors.paper)) {
        if (locked != null) content()
        AnimatedVisibility(shieldVisible, enter = EnterTransition.None, exit = fadeOut(tween(150))) {
            LockOverlay(showUnlockButton = showUnlockButton) { manualRequest++ }
        }
    }
    if (locked == true || obscured) Dialog(
        onDismissRequest = {},
        properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false, usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        DialogStatusBarEffect()
        LockOverlay(showUnlockButton = showUnlockButton) { manualRequest++ }
    }
}

@Composable
private fun LockOverlay(showUnlockButton: Boolean, onUnlock: () -> Unit) {
    val c = Bt.colors
    Box(Modifier.fillMaxSize().background(c.paper).testTag("app_lock_cover"), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(SfIcons.forName("chart.pie.fill"), null, tint = c.ink, modifier = Modifier.size(52.dp))
            Text(stringResource(R.string.app_name), style = Typo.rowName.copy(fontSize = 22.sp, fontWeight = FontWeight.SemiBold), color = c.ink)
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
    }
}
