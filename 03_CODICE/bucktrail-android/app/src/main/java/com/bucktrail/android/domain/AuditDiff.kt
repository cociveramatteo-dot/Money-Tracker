package com.bucktrail.android.domain

/**
 * Cronologia modifiche (§4.11 + R-06): confronta due istantanee e produce gli eventi
 * `created`/`updated`/`deleted` per movimenti, conti, budget e obiettivi,
 * conservando in `diffDetailed` lo snapshot precedente per il ripristino sicuro.
 */
object AuditDiff {
    data class Item(
        val type: String,
        val id: String,
        val summary: String,
        val fingerprint: Any,
        val restoreJson: String? = null,
    )
    data class Event(val type: String, val action: String, val summary: String)
    data class DetailedEvent(
        val type: String,
        val action: String,
        val summary: String,
        val restoreJson: String? = null,
    )

    const val TRANSACTION = "Transaction"
    const val ACCOUNT = "Account"
    const val BUDGET = "Budget"
    const val GOAL = "Goal"
    const val DELETED_SUMMARY = "—"

    fun diff(old: Collection<Item>, new: Collection<Item>): List<Event> {
        val before = old.associateBy { it.type to it.id }
        val after = new.associateBy { it.type to it.id }
        val events = ArrayList<Event>()
        for ((key, item) in after) {
            val prev = before[key]
            if (prev == null) events += Event(item.type, "created", item.summary)
            else if (prev.fingerprint != item.fingerprint) events += Event(item.type, "updated", item.summary)
        }
        for ((key, item) in before) if (key !in after) events += Event(item.type, "deleted", DELETED_SUMMARY)
        return events
    }

    fun diffDetailed(old: Collection<Item>, new: Collection<Item>): List<DetailedEvent> {
        val before = old.associateBy { it.type to it.id }
        val after = new.associateBy { it.type to it.id }
        val events = ArrayList<DetailedEvent>()
        for ((key, item) in after) {
            val prev = before[key]
            if (prev == null) events += DetailedEvent(item.type, "created", item.summary, restoreJson = null)
            else if (prev.fingerprint != item.fingerprint) events += DetailedEvent(item.type, "updated", item.summary, restoreJson = prev.restoreJson)
        }
        for ((key, item) in before) if (key !in after) events += DetailedEvent(item.type, "deleted", item.summary, restoreJson = item.restoreJson)
        return events
    }
}
