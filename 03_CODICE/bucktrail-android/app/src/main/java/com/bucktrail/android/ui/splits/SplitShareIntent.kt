package com.bucktrail.android.ui.splits

import android.content.Context
import android.content.Intent
import android.content.res.Resources
import com.bucktrail.android.R
import com.bucktrail.android.domain.SplitShareText

/** Condivisione testo promemoria (§6.7, §13: solo testo, niente link, id o dati di altri crediti). */
object SplitShareIntent {
    fun templates(res: Resources): SplitShareText.Templates = SplitShareText.Templates(
        singleReminder = { person, expense, shortDate, amount ->
            res.getString(R.string.split_share_single_reminder, person, expense, shortDate, amount)
        },
        multiLine = { expense, shortDate, amount ->
            res.getString(R.string.split_share_multi_line, expense, shortDate, amount)
        },
        multiReminder = { person, total, bullets ->
            res.getString(R.string.split_share_multi_reminder, person, total, bullets)
        },
    )

    fun shareText(context: Context, text: String) {
        if (text.isBlank()) return
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }
        val chooser = Intent.createChooser(send, context.getString(R.string.split_reminder))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { context.startActivity(chooser) }
    }
}
