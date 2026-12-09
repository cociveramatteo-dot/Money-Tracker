package com.bucktrail.android.ui.guide

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.bucktrail.android.ui.theme.Bt
import com.bucktrail.android.ui.theme.Typo

/**
 * Stato vuoto educativo Sentiero (S-91a, tavole `Vuoti1.png` e `Vuoti2.png`, parità iOS `GuideEmptyStateView`).
 * Titolo in Space Grotesk, testo breve centrato, 1 o 2 pulsanti adattivi ≥ 48 dp, FlowRow per fontScale fino a 2.0.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun GuideEmptyStateView(
    title: String,
    bodyText: String,
    primaryTitle: String,
    onPrimaryClick: () -> Unit,
    modifier: Modifier = Modifier,
    secondaryTitle: String? = null,
    onSecondaryClick: (() -> Unit)? = null,
    primaryTag: String = "guide_empty_primary",
    secondaryTag: String = "guide_empty_secondary",
) {
    val c = Bt.colors
    val haptic = LocalHapticFeedback.current
    val btnShape = RoundedCornerShape(14.dp)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            text = title,
            style = Typo.sectionTitle,
            color = c.ink,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(6.dp))
        Text(
            text = bodyText,
            style = Typo.secondary,
            color = c.smoke,
            textAlign = TextAlign.Center,
            modifier = Modifier.widthIn(max = 300.dp),
        )
        Spacer(Modifier.height(16.dp))
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .clip(btnShape)
                    .background(c.ink)
                    .clickable(role = Role.Button) {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onPrimaryClick()
                    }
                    .padding(horizontal = 20.dp, vertical = 12.dp)
                    .testTag(primaryTag),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = primaryTitle,
                    style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                    color = c.paper,
                    textAlign = TextAlign.Center,
                )
            }
            if (secondaryTitle != null && onSecondaryClick != null) {
                Box(
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .clip(btnShape)
                        .background(c.surface)
                        .border(1.dp, c.fog, btnShape)
                        .clickable(role = Role.Button) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onSecondaryClick()
                        }
                        .padding(horizontal = 18.dp, vertical = 12.dp)
                        .testTag(secondaryTag),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = secondaryTitle,
                        style = Typo.rowName.copy(fontWeight = FontWeight.SemiBold),
                        color = c.ink,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}
