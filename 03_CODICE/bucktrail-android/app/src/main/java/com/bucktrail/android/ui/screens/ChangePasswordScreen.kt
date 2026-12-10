package com.bucktrail.android.ui.screens

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.bucktrail.android.R
import com.bucktrail.android.auth.PasswordChangeFailure
import com.bucktrail.android.auth.PasswordPolicy
import com.bucktrail.android.ui.components.BtAlert
import com.bucktrail.android.ui.components.DialogStatusBarEffect
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Fonts
import com.bucktrail.android.ui.theme.Typo
import kotlinx.coroutines.launch

private enum class PwdPhase { Form, Saving, Done }

/**
 * «Cambia password» in Impostazioni (come su iPhone): password attuale, due volte la nuova, regole in tempo reale,
 * «Conferma» grigio finché tutto è a posto (poi nero). Senza password Bucktrail (Apple/Google) → «Imposta una password» via email.
 */
@Composable
fun ChangePasswordDialog(
    email: String,
    hasPassword: Boolean,
    onChange: suspend (current: String, new: String) -> PasswordChangeFailure?,
    onSendReset: suspend (email: String) -> Unit,
    onClose: () -> Unit,
) {
    val c = Bt.colors
    val scope = rememberCoroutineScope()
    var current by rememberSaveable { mutableStateOf("") }
    var newPwd by rememberSaveable { mutableStateOf("") }
    var repeat by rememberSaveable { mutableStateOf("") }
    var phase by remember { mutableStateOf(PwdPhase.Form) }
    var failure by remember { mutableStateOf<PasswordChangeFailure?>(null) }
    var showReset by remember { mutableStateOf(false) }
    var resetEmail by remember { mutableStateOf(email) }
    var resetSent by remember { mutableStateOf(false) }
    var socialSent by remember { mutableStateOf(false) }

    val criteria = PasswordPolicy.evaluate(newPwd)
    val mismatch = repeat.isNotEmpty() && repeat != newPwd
    val canConfirm = current.isNotEmpty() && PasswordPolicy.isValid(newPwd) && newPwd == repeat && phase == PwdPhase.Form

    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        DialogStatusBarEffect()
        Column(Modifier.fillMaxSize().background(c.paper).systemBarsPadding().imePadding()) {
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(48.dp).clickable(role = Role.Button, onClick = onClose).testTag("btn_changePwdClose"), contentAlignment = Alignment.Center) {
                    Icon(SfIcons.forName("xmark"), stringResource(R.string.pwd_close), tint = c.ink, modifier = Modifier.size(22.dp))
                }
                Text(
                    stringResource(if (hasPassword) R.string.pwd_title else R.string.pwd_set_title),
                    style = Typo.rowName.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = c.ink,
                    textAlign = TextAlign.Center, modifier = Modifier.weight(1f).padding(end = 48.dp),
                )
            }
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 16.dp)) {
                when {
                    phase == PwdPhase.Done -> DonePanel(onClose)
                    !hasPassword -> SocialPanel(socialSent) { scope.launch { runCatching { onSendReset(email) }; socialSent = true } }
                    else -> Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            AuthField(stringResource(R.string.pwd_current), "••••••••", current, { current = it; failure = null }, KeyboardType.Password, secure = true, tag = "field_changePwdCurrent")
                            Box(
                                Modifier.heightIn(min = 40.dp).clickable(role = Role.Button) { resetEmail = email; resetSent = false; showReset = true }.testTag("btn_changePwdForgot"),
                                contentAlignment = Alignment.CenterStart,
                            ) {
                                Text(stringResource(R.string.pwd_forgot), style = Typo.formOption.copy(fontSize = 13.sp, fontStyle = FontStyle.Italic), color = c.smoke)
                            }
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            AuthField(stringResource(R.string.pwd_new), "••••••••", newPwd, { newPwd = it; failure = null }, KeyboardType.Password, secure = true, tag = "field_changePwdNew")
                            Column(Modifier.testTag("changePwd_criteria").padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                val labels = listOf(R.string.pwd_crit_length, R.string.pwd_crit_lower, R.string.pwd_crit_upper, R.string.pwd_crit_digit, R.string.pwd_crit_special)
                                labels.forEachIndexed { i, res -> CriterionRow(stringResource(res), criteria[i], i) }
                            }
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            AuthField(stringResource(R.string.pwd_repeat), "••••••••", repeat, { repeat = it; failure = null }, KeyboardType.Password, secure = true, tag = "field_changePwdRepeat")
                            if (mismatch) Text(stringResource(R.string.pwd_mismatch), style = Typo.formOption.copy(fontSize = 13.sp), color = c.danger, modifier = Modifier.testTag("changePwd_mismatch"))
                        }
                        failure?.let {
                            Text(
                                stringResource(when (it) {
                                    PasswordChangeFailure.WrongCurrent -> R.string.pwd_wrong_current
                                    PasswordChangeFailure.SameAsCurrent -> R.string.pwd_same_as_old
                                    PasswordChangeFailure.Network -> R.string.pwd_error_network
                                    PasswordChangeFailure.Generic -> R.string.pwd_error_generic
                                }),
                                style = Typo.formOption.copy(fontSize = 13.sp), color = c.danger, modifier = Modifier.testTag("changePwd_error"),
                            )
                        }
                        val bg by animateColorAsState(if (canConfirm || phase == PwdPhase.Saving) c.ink else c.fog, tween(200), label = "confirmBg")
                        Box(
                            Modifier.fillMaxWidth().height(50.dp).clip(RoundedCornerShape(12.dp)).background(bg)
                                .clickable(enabled = canConfirm, role = Role.Button) {
                                    scope.launch {
                                        phase = PwdPhase.Saving; failure = null
                                        failure = onChange(current, newPwd)
                                        phase = if (failure == null) PwdPhase.Done else PwdPhase.Form
                                    }
                                }.testTag("btn_changePwdConfirm"),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (phase == PwdPhase.Saving) CircularProgressIndicator(Modifier.size(20.dp), color = c.paper, strokeWidth = 2.dp)
                            else Text(stringResource(R.string.pwd_confirm), style = Typo.primaryButton.copy(fontSize = 16.sp), color = if (canConfirm) c.paper else c.smoke)
                        }
                    }
                }
            }
        }
    }

    if (showReset) {
        BtAlert(
            stringResource(R.string.pwd_forgot_title),
            stringResource(if (resetSent) R.string.pwd_forgot_sent else R.string.pwd_forgot_msg),
            confirm = stringResource(if (resetSent) R.string.pwd_close else R.string.pwd_forgot_send),
            onConfirm = {
                if (resetSent) showReset = false
                else if (resetEmail.isNotBlank()) scope.launch { runCatching { onSendReset(resetEmail.trim()) }; resetSent = true }
            },
            onDismiss = { showReset = false }, dismissLabel = if (resetSent) "" else stringResource(R.string.pwd_cancel), destructive = false,
            extra = if (resetSent) null else ({
                AuthField(stringResource(R.string.auth_email), stringResource(R.string.auth_email_segnaposto), resetEmail, { resetEmail = it }, KeyboardType.Email, tag = "field_resetEmail")
            }),
        )
    }
}

@Composable
internal fun CriterionRow(text: String, ok: Boolean, index: Int, tagPrefix: String = "changePwd_crit_") {
    val c = Bt.colors
    val color by animateColorAsState(if (ok) c.accent else c.danger, tween(200), label = "crit$index")
    Row(Modifier.testTag("$tagPrefix$index"), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(SfIcons.forName(if (ok) "checkmark.circle.fill" else "xmark.circle.fill"), null, tint = color, modifier = Modifier.size(16.dp))
        Text(text, style = Typo.formOption.copy(fontSize = 13.sp), color = color)
    }
}

@Composable
private fun SocialPanel(sent: Boolean, onSend: () -> Unit) {
    val c = Bt.colors
    Column(Modifier.fillMaxWidth().padding(top = 24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Icon(SfIcons.forName("key.fill"), null, tint = c.accent, modifier = Modifier.size(34.dp))
        Text(stringResource(R.string.pwd_social_info), style = Typo.formOption, color = c.smoke, textAlign = TextAlign.Center)
        if (sent) Text(stringResource(R.string.pwd_forgot_sent), style = Typo.formOption.copy(fontSize = 14.sp), color = c.accent, textAlign = TextAlign.Center)
        else Box(
            Modifier.fillMaxWidth().height(50.dp).clip(RoundedCornerShape(12.dp)).background(c.ink).clickable(role = Role.Button, onClick = onSend).testTag("btn_changePwdSocialSend"),
            contentAlignment = Alignment.Center,
        ) { Text(stringResource(R.string.pwd_social_send), style = Typo.primaryButton.copy(fontSize = 16.sp), color = c.paper) }
    }
}

@Composable
private fun DonePanel(onClose: () -> Unit) {
    val c = Bt.colors
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) { progress.animateTo(1f, tween(900, easing = FastOutSlowInEasing)) }
    Column(Modifier.fillMaxWidth().padding(top = 36.dp).testTag("changePwd_done"), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Canvas(Modifier.size(96.dp)) {
            val p = progress.value
            val stroke = 5.dp.toPx()
            drawCircle(c.accent.copy(alpha = 0.12f), radius = size.minDimension / 2 * (0.5f + 0.5f * p))
            drawArc(c.accent, -90f, 360f * p.coerceIn(0f, 1f), false, topLeft = Offset(stroke, stroke), size = Size(size.width - 2 * stroke, size.height - 2 * stroke), style = Stroke(stroke, cap = StrokeCap.Round))
            val t = ((p - 0.45f) / 0.55f).coerceIn(0f, 1f)
            if (t > 0f) {
                val w = size.width; val h = size.height
                val path = Path().apply {
                    moveTo(w * 0.29f, h * 0.53f); lineTo(w * 0.43f, h * 0.67f); lineTo(w * 0.72f, h * 0.35f)
                }
                val seg = Path()
                val pm = PathMeasure().also { it.setPath(path, false) }
                pm.getSegment(0f, pm.length * t, seg, true)
                drawPath(seg, c.accent, style = Stroke(6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
        }
        Text(stringResource(R.string.pwd_done_title), style = Typo.sheetTitle.copy(fontFamily = Fonts.formSemibold), color = c.ink)
        Text(stringResource(R.string.pwd_done_body), style = Typo.formOption, color = c.smoke, textAlign = TextAlign.Center)
        Box(
            Modifier.fillMaxWidth().padding(top = 12.dp).height(50.dp).clip(RoundedCornerShape(12.dp)).background(c.ink).clickable(role = Role.Button, onClick = onClose).testTag("btn_changePwdDone"),
            contentAlignment = Alignment.Center,
        ) { Text(stringResource(R.string.pwd_close), style = Typo.primaryButton.copy(fontSize = 16.sp), color = c.paper) }
    }
}
