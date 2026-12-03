package com.bucktrail.android.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.bucktrail.android.R
import com.bucktrail.android.domain.SortSpec
import com.bucktrail.android.ui.theme.Bt

/** R-08: menu compatto di ordinamento (stile SecondaryChip mesi) con voce attiva e freccia su/giù. */
@Composable
fun <K> SortMenuChip(
    spec: SortSpec<K>,
    options: List<K>,
    labelFor: @Composable (K) -> String,
    defaultAscFor: (K) -> Boolean,
    onChange: (SortSpec<K>) -> Unit,
    tag: String = "btn_sortMenu",
    iconOnly: Boolean = false,
) {
    val c = Bt.colors
    var expanded by remember { mutableStateOf(false) }
    val activeLabel = labelFor(spec.key)
    val dirDesc = stringResource(if (spec.ascending) R.string.ordine_crescente else R.string.ordine_decrescente)
    val sortWord = stringResource(R.string.ordina)
    val arrow = if (spec.ascending) Icons.Rounded.ArrowUpward else Icons.Rounded.ArrowDownward

    Box {
        if (iconOnly) {
            PlainIconButton("arrow.up.arrow.down", "$sortWord: $activeLabel, $dirDesc", { expanded = true }, Modifier.testTag(tag))
        } else {
            SecondaryChip(
                label = activeLabel,
                onClick = { expanded = true },
                modifier = Modifier
                    .testTag(tag)
                    .semantics { contentDescription = "$sortWord: $activeLabel, $dirDesc" },
                active = !spec.isDefault,
                trailing = arrow,
            )
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            options.forEach { opt ->
                val optLabel = labelFor(opt)
                val isCurrent = opt == spec.key
                DropdownMenuItem(
                    text = {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Text(optLabel, color = if (isCurrent) c.accent else c.ink)
                        }
                    },
                    trailingIcon = if (isCurrent) ({
                        Icon(arrow, contentDescription = dirDesc, tint = c.accent, modifier = Modifier.size(16.dp))
                    }) else null,
                    onClick = {
                        onChange(spec.select(opt, defaultAscFor(opt)))
                        expanded = false
                    },
                )
            }
        }
    }
}
