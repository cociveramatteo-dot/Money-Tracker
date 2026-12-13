package com.bucktrail.android.ui.guide

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.ui.components.SfIcons
import com.bucktrail.android.ui.theme.Bt

/** Pulsante «?» contestuale (S-91s): apre la Mappa numerata della schermata, come quello di Impostazioni. */
@Composable
fun GuideHelpButton(map: GuideMapId, tag: String, modifier: Modifier = Modifier) {
    val controller = LocalGuideController.current ?: return
    val host = LocalGuideHost.current
    Box(
        modifier = modifier
            .size(48.dp)
            .clickable(role = Role.Button) { controller.openMap(map, sheetPresented = host == map.host) }
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            SfIcons.forName("questionmark.circle"),
            contentDescription = stringResource(R.string.guide_help_a11y),
            tint = Bt.colors.smoke,
            modifier = Modifier.size(22.dp),
        )
    }
}
