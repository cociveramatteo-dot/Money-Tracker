package com.bucktrail.android.sync.e2e

import com.bucktrail.android.sync.ApiException
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.time.OffsetDateTime
import java.util.UUID

/** Superficie PostgREST delle tabelle E2E. I record del vault contengono solo id, utente, kind, key_id e involucro cifrato. */
interface VaultApi {
    suspend fun selectVault(kind: VaultKind, userId: String, token: String, columns: String = "*", keyId: String? = null): List<JsonObject>
    suspend fun selectObsoleteVaultKeys(kind: VaultKind, userId: String, token: String, liveKey: String): List<JsonObject> =
        selectVault(kind, userId, token, "id,key_id").filter { it.text("key_id") != liveKey }

    suspend fun upsertVault(rows: List<JsonObject>, token: String)
    suspend fun deleteVault(kind: VaultKind, ids: List<String>, userId: String, token: String, keyId: String)
    suspend fun activateE2e(row: JsonObject, generation: String, counts: Map<String, Int>, token: String)
    suspend fun rollbackActivation(row: JsonObject, token: String)
    suspend fun getE2e(userId: String, token: String): E2ERowLookup
    suspend fun insertE2e(row: JsonObject, token: String)
    suspend fun patchE2e(userId: String, changes: JsonObject, token: String)
    suspend fun deleteE2e(userId: String, token: String)

    suspend fun patchE2eIfCurrent(row: JsonObject, changes: JsonObject, token: String): Boolean {
        val owner = checkNotNull(row.text("user_id"))
        if (!(getE2e(owner, token) as? E2ERowLookup.Present)?.row.sameGeneration(row)) return false
        patchE2e(owner, changes, token)
        return true
    }

    suspend fun deleteE2eIfCurrent(row: JsonObject, token: String): Boolean {
        val owner = checkNotNull(row.text("user_id"))
        if (!(getE2e(owner, token) as? E2ERowLookup.Present)?.row.sameGeneration(row)) return false
        deleteE2e(owner, token)
        return true
    }
}

internal fun ApiException.e2eStateChanged(): Boolean = code == "P0001" && message in setOf(
    "bt_e2e_state_changed", "bt_e2e_counts", "bt_e2e_key_mismatch", "bt_e2e_vault_locked", "bt_e2e_use_activate",
    "bt_e2e_use_rollback",
    // S-80d Q7: un'app vecchia sta disattivando la protezione; si ricalcola la modalità, mai un passo distruttivo.
    "bt_e2e_split_pending",
)

internal fun JsonObject.generation(): String? = text("updated_at")?.let {
    OffsetDateTime.parse(it).toInstant().toString()
}

internal fun JsonObject?.sameGeneration(expected: JsonObject): Boolean = this != null &&
    text("user_id").equals(expected.text("user_id"), ignoreCase = true) &&
    text("key_id") == expected.text("key_id") && text("state") == expected.text("state") &&
    text("updated_at") == expected.text("updated_at")

enum class VaultKind(val table: String, val wire: String) {
    Account("mt_accounts", "account"),
    Transaction("mt_transactions", "transaction"),
    Budget("mt_budgets", "budget"),
    Goal("mt_goals", "goal"),
    Rule("mt_recurring_rules", "rule"),
    // S-80f: spese divise, sempre dopo i movimenti (stesso ordine di `SyncTable` iOS). Tabelle facoltative (A15).
    Split("mt_splits", "split"),
    SplitPayment("mt_split_payments", "split_payment");

    /** Tabelle delle spese divise: un server senza lo script S-80d le salta senza fermare la sync (A15). */
    val isSplit: Boolean get() = this == Split || this == SplitPayment

    /**
     * A15: tabella assente (PostgREST 404 `PGRST205`, Postgres `42P01`) o `kind` rifiutato dal check del vault
     * (`23514` solo sulle scritture nel vault: `VaultSupabaseApi` lo rinomina in [SPLIT_KIND_REJECTED]).
     * Un `23514` sulle tabelle in chiaro è una riga fuori limite: errore normale della sync (S-80f1).
     * Vale solo per le tabelle delle spese divise (come `SyncTable.isUnavailableSplitTable` iOS).
     */
    fun isUnavailable(error: Throwable): Boolean =
        isSplit && error is ApiException && (error.code in UNAVAILABLE_CODES || error.status == 404)

    companion object {
        /** Codice interno: il check `kind` del vault (`23514`) ha rifiutato un kind delle spese divise. */
        const val SPLIT_KIND_REJECTED = "bt_vault_split_kind"

        private val UNAVAILABLE_CODES = setOf("PGRST205", "42P01", SPLIT_KIND_REJECTED)

        private val byTable = entries.associateBy { it.table }

        fun forTable(table: String): VaultKind = requireNotNull(byTable[table]) { "Unsupported vault table" }
    }
}

sealed interface E2ERowLookup {
    data object Unavailable : E2ERowLookup
    data object Absent : E2ERowLookup
    data object Malformed : E2ERowLookup
    data class Present(val row: JsonObject) : E2ERowLookup
}

internal fun JsonObject.text(key: String): String? =
    (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content

internal fun canonicalUuid(value: String?): UUID? {
    if (value == null || value.length != 36) return null
    return runCatching { UUID.fromString(value) }.getOrNull()?.takeIf { it.toString().equals(value, ignoreCase = true) }
}


internal suspend fun VaultApi.clearDeadVaultKeys(
    userId: String,
    liveKey: String,
    request: suspend (suspend (String) -> Unit) -> Unit,
    requireCurrent: suspend (String) -> Unit,
    onDeferred: suspend () -> Unit,
) {
    for (kind in VaultKind.entries) {
        request(requireCurrent)
        try {
            request { token ->
                val rows = selectObsoleteVaultKeys(kind, userId, token, liveKey)
                for ((key, records) in rows.groupBy { it.text("key_id") }) {
                    if (key == null || key == liveKey) continue
                    val ids = records.mapNotNull { canonicalUuid(it.text("id"))?.toString() }.distinct()
                    for (batch in ids.sorted().chunked(100)) {
                        requireCurrent(token)
                        // A delayed DELETE cannot remove a row already rewritten under a new key.
                        deleteVault(kind, batch, userId, token, key)
                    }
                }
            }
        } catch (_: ApiException) {
            onDeferred()
        }
    }
}
