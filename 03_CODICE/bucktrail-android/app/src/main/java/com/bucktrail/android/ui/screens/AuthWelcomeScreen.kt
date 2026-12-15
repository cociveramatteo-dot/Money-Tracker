package com.bucktrail.android.ui.screens

import android.app.Activity
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.bucktrail.android.R
import com.bucktrail.android.auth.LoginMethod
import com.bucktrail.android.sync.AuthMessage
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.BucktrailBrandMark
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Fonts
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch
import java.util.Locale

/**
 * Schermata di benvenuto per l'accesso su Android (S-89h, Variante C Adattiva Sentiero).
 * D1 b: due pulsanti a capsula (Google + Email), più il link «Ti sei registrato con Apple su iPhone?» (§6.6).
 */
@Composable
fun AuthWelcomeScreen(
    actions: AuthActions,
    onContinueWithEmail: () -> Unit,
) {
    val c = Bt.colors
    val dark = isSystemInDarkTheme()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var loadingMethod by remember { mutableStateOf<LoginMethod?>(null) }
    var error by remember { mutableStateOf<AuthMessage?>(null) }
    var showAppleHelp by remember { mutableStateOf(false) }
    val lastMethod = remember { actions.lastLoginMethod() }
    val isBusy = loadingMethod != null

    val googleBg = if (dark) Color(0xFF131314) else Color(0xFFFFFFFF)
    val googleFg = if (dark) Color(0xFFE3E3E3) else Color(0xFF1F1F1F)
    val googleBorder = if (dark) Color(0xFF8E918F) else Color(0xFF747775)
    val lastUsedText = stringResource(R.string.auth_last_used)

    fun findActivity(): Activity? {
        var cur = context
        while (cur is ContextWrapper) {
            if (cur is Activity) return cur
            cur = cur.baseContext
        }
        return null
    }

    fun openExternal(url: String) {
        runCatching {
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        }
    }

    val isItalian = Locale.getDefault().language.equals("it", ignoreCase = true)
    val privacyUrl = if (isItalian) "https://bucktrailapp.com/privacy" else "https://bucktrailapp.com/privacy-en"
    val termsUrl = if (isItalian) "https://bucktrailapp.com/termini" else "https://bucktrailapp.com/terms-en"

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        // Hero
        Column(
            modifier = Modifier.padding(top = 44.dp, bottom = 32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            BucktrailBrandMark()
            Text(
                text = stringResource(R.string.auth_welcome_subtitle),
                style = Typo.secondary,
                color = c.smoke,
                textAlign = TextAlign.Center,
            )
        }

        // Actions
        Column(
            modifier = Modifier.fillMaxWidth().padding(bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            // 0. Continua con Apple (in cima, come su iPhone)
            WelcomeCapsuleButton(
                title = stringResource(R.string.auth_continue_apple),
                lastUsedLabel = if (lastMethod == LoginMethod.APPLE) lastUsedText else null,
                loading = loadingMethod == LoginMethod.APPLE,
                enabled = !isBusy,
                background = if (dark) Color(0xFFFFFFFF) else Color(0xFF000000),
                foreground = if (dark) Color(0xFF000000) else Color(0xFFFFFFFF),
                border = if (dark) Color(0xFFFFFFFF) else Color(0xFF000000),
                tag = "btn_authApple",
                icon = {
                    Icon(
                        androidx.compose.ui.res.painterResource(R.drawable.ic_apple_logo),
                        contentDescription = null,
                        tint = if (dark) Color(0xFF000000) else Color(0xFFFFFFFF),
                        modifier = Modifier.size(18.dp),
                    )
                },
                onClick = {
                    error = null
                    error = actions.startAppleSignIn(findActivity())
                },
            )

            // 1. Continua con Google
            WelcomeCapsuleButton(
                title = stringResource(R.string.auth_continue_google),
                lastUsedLabel = if (lastMethod == LoginMethod.GOOGLE) lastUsedText else null,
                loading = loadingMethod == LoginMethod.GOOGLE,
                enabled = !isBusy,
                background = googleBg,
                foreground = googleFg,
                border = googleBorder,
                tag = "btn_authGoogle",
                icon = { GoogleGIcon(Modifier.size(18.dp)) },
                onClick = {
                    scope.launch {
                        error = null
                        loadingMethod = LoginMethod.GOOGLE
                        error = actions.signInWithGoogle(findActivity())
                        loadingMethod = null
                    }
                },
            )

            // 2. Continua con email
            WelcomeCapsuleButton(
                title = stringResource(R.string.auth_continue_email),
                lastUsedLabel = if (lastMethod == LoginMethod.EMAIL) lastUsedText else null,
                loading = false,
                enabled = !isBusy,
                background = c.surface,
                foreground = c.ink,
                border = c.fog,
                tag = "btn_authEmail",
                icon = {
                    Icon(
                        SfIcons.forName("envelope"),
                        contentDescription = null,
                        tint = c.ink,
                        modifier = Modifier.size(18.dp),
                    )
                },
                onClick = onContinueWithEmail,
            )

            // Error row
            error?.let { msg ->
                Text(
                    text = msg.text(),
                    style = Typo.secondary,
                    color = c.danger,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().padding(top = 4.dp).testTag("auth_welcome_error"),
                )
            }

            // §6.6: Link per utenti Apple su iPhone (D1 b)
            Box(
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .clickable(enabled = !isBusy, role = Role.Button) { showAppleHelp = true }
                    .padding(horizontal = 12.dp)
                    .testTag("btn_appleOnIphoneHelp"),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = stringResource(R.string.auth_apple_android_link),
                    style = Typo.secondary.copy(fontWeight = FontWeight.Medium),
                    color = c.accent,
                    textAlign = TextAlign.Center,
                )
            }

            Spacer(Modifier.height(4.dp))

            // Legal links
            Row(
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = stringResource(R.string.auth_legal_privacy),
                    style = Typo.caption.copy(textDecoration = TextDecoration.Underline),
                    color = c.smoke,
                    modifier = Modifier
                        .clickable(role = Role.Button) { openExternal(privacyUrl) }
                        .padding(vertical = 8.dp)
                        .testTag("link_privacy"),
                )
                Text("·", style = Typo.caption, color = c.smoke)
                Text(
                    text = stringResource(R.string.auth_legal_terms),
                    style = Typo.caption.copy(textDecoration = TextDecoration.Underline),
                    color = c.smoke,
                    modifier = Modifier
                        .clickable(role = Role.Button) { openExternal(termsUrl) }
                        .padding(vertical = 8.dp)
                        .testTag("link_terms"),
                )
            }
        }
    }

    if (showAppleHelp) {
        BtAlert(
            title = stringResource(R.string.auth_apple_android_title),
            message = stringResource(R.string.auth_apple_android_body),
            confirm = stringResource(R.string.auth_apple_android_ok),
            onConfirm = { showAppleHelp = false },
            onDismiss = { showAppleHelp = false },
            dismissLabel = stringResource(R.string.chiudi),
            destructive = false,
            modifier = Modifier.testTag("dialog_appleOnIphone"),
        )
    }
}

@Composable
private fun WelcomeCapsuleButton(
    title: String,
    lastUsedLabel: String?,
    loading: Boolean,
    enabled: Boolean,
    background: Color,
    foreground: Color,
    border: Color,
    tag: String,
    icon: @Composable () -> Unit,
    onClick: () -> Unit,
) {
    val c = Bt.colors
    val fullA11y = if (lastUsedLabel != null) "$title, $lastUsedLabel" else title

    Box(modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 52.dp)
                .alpha(if (!enabled && !loading) 0.5f else 1f)
                .clip(CircleShape)
                .background(background)
                .border(1.dp, border, CircleShape)
                .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
                .semantics(mergeDescendants = true) { contentDescription = fullA11y }
                .padding(horizontal = 18.dp, vertical = 12.dp)
                .testTag(tag),
            horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (loading) {
                CircularProgressIndicator(
                    modifier = Modifier.size(18.dp),
                    color = foreground,
                    strokeWidth = 2.dp,
                )
            } else {
                icon()
            }
            Text(
                text = title,
                style = Typo.rowName.copy(fontFamily = Fonts.formSemibold, fontSize = 15.sp),
                color = foreground,
                textAlign = TextAlign.Center,
            )
        }

        if (lastUsedLabel != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .offset(x = (-14).dp, y = (-10).dp)
                    .clip(CircleShape)
                    .background(c.accentSoft)
                    .border(1.dp, c.accent.copy(alpha = 0.6f), CircleShape)
                    .padding(horizontal = 9.dp, vertical = 2.dp)
                    .testTag("badge_lastUsed"),
            ) {
                Text(
                    text = lastUsedLabel,
                    style = Typo.caption.copy(fontWeight = FontWeight.SemiBold, fontSize = 11.sp),
                    color = c.accent,
                )
            }
        }
    }
}

/** Marchio ufficiale "G" Google a 4 colori (semplificato fedele ai 4 archi Google Branding). */
@Composable
private fun GoogleGIcon(modifier: Modifier = Modifier) {
    Canvas(modifier = modifier) {
        val strokeWidth = size.minDimension * 0.21f
        val inset = strokeWidth / 2f
        val arcSize = Size(size.width - strokeWidth, size.height - strokeWidth)
        val topLeft = Offset(inset, inset)
        val stroke = Stroke(width = strokeWidth, cap = StrokeCap.Butt)

        drawArc(Color(0xFFEA4335), startAngle = 215f, sweepAngle = 100f, useCenter = false, topLeft = topLeft, size = arcSize, style = stroke)
        drawArc(Color(0xFFFBBC05), startAngle = 135f, sweepAngle = 80f, useCenter = false, topLeft = topLeft, size = arcSize, style = stroke)
        drawArc(Color(0xFF34A853), startAngle = 35f, sweepAngle = 100f, useCenter = false, topLeft = topLeft, size = arcSize, style = stroke)
        drawArc(Color(0xFF4285F4), startAngle = -15f, sweepAngle = 55f, useCenter = false, topLeft = topLeft, size = arcSize, style = stroke)
        drawLine(
            color = Color(0xFF4285F4),
            start = Offset(size.width * 0.50f, size.height * 0.50f),
            end = Offset(size.width - inset * 0.3f, size.height * 0.50f),
            strokeWidth = strokeWidth,
        )
    }
}
