package com.bucktrail.android.banknotif

import com.bucktrail.android.banknotif.engine.BankFormatFeedback
import com.bucktrail.android.memory.BankLinkActivity
import com.bucktrail.android.memory.BankMemoryLearning
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import java.util.Locale

/** Codec JSON esplicito (niente reflection né plugin compiler, R8-safe). */
internal object BankInboxCodec {
    private val json = Json { ignoreUnknownKeys = true }

    private fun BankIdentifier.encode() = buildJsonObject {
        put("kind", kind.wire)
        put("suffix", suffix)
    }

    private fun BankAccountLink.encode() = buildJsonObject {
        put("id", id)
        put("sourceId", sourceId)
        put("kind", kind.wire)
        suffix?.let { put("suffix", it) }
        put("accountId", accountId)
        label?.let { put("label", it) }
        put("verified", verified)
        put("enabled", enabled)
        put("updatedAtEpochSeconds", updatedAtEpochSeconds)
        if (suspended) put("suspended", true)
        lastSeenAtEpochSeconds?.let { put("lastSeenAtEpochSeconds", it) }
    }

    private fun JsonObject.str(k: String): String? =
        this[k]?.jsonPrimitive?.content?.takeIf { it != "null" }

    private fun decodeLink(row: JsonObject): BankAccountLink? {
        val id = row.str("id")?.takeIf { it.isNotBlank() } ?: return null
        val kind = BankIdentifierKind.fromWire(row.str("kind")) ?: return null
        return BankAccountLink(
            id = id, sourceId = row.str("sourceId").orEmpty(), kind = kind,
            suffix = row.str("suffix"), accountId = row.str("accountId").orEmpty(),
            label = row.str("label"), verified = row["verified"]?.jsonPrimitive?.booleanOrNull == true,
            enabled = row["enabled"]?.jsonPrimitive?.booleanOrNull ?: true,
            updatedAtEpochSeconds = row["updatedAtEpochSeconds"]?.jsonPrimitive?.longOrNull ?: 0L,
            suspended = row["suspended"]?.jsonPrimitive?.booleanOrNull == true,
            lastSeenAtEpochSeconds = row["lastSeenAtEpochSeconds"]?.jsonPrimitive?.longOrNull,
        ).validated()
    }

    fun encode(s: BankInboxSnapshot): String = buildJsonObject {
        put("version", s.version)
        s.memoryLegacyScope?.let { put("memoryLegacyScope", it) }
        if (s.memoryResetScopes.isNotEmpty()) put("memoryResetScopes", buildJsonArray {
            s.memoryResetScopes.sorted().forEach { add(JsonPrimitive(it)) }
        })
        s.memoryActivityScope?.let { put("memoryActivityScope", it) }
        if (s.memoryLinkActivity.isNotEmpty()) put("memoryLinkActivity", buildJsonObject {
            s.memoryLinkActivity.forEach { (id, activity) -> put(id, buildJsonObject {
                activity.lastSeen?.let { put("lastSeen", it) }
                if (activity.suspended) put("suspended", true)
            }) }
        })
        put("enabled", s.enabled)
        put("disclosureAccepted", s.disclosureAccepted)
        if (s.walletMigrationVersion > 0) put("walletMigrationVersion", s.walletMigrationVersion)
        if (s.walletAccounts.isNotEmpty()) put("walletAccounts", buildJsonObject {
            s.walletAccounts.forEach { (id, cfg) ->
                put(id, buildJsonObject {
                    put("enabled", cfg.enabled)
                    put("digits", buildJsonArray { cfg.digits.forEach { add(JsonPrimitive(it)) } })
                })
            }
        })
        put("accountConnections", buildJsonObject {
            s.accountConnections.forEach { (id, connection) ->
                put(id, buildJsonObject {
                    put("enabled", connection.enabled)
                    put("source", connection.source)
                })
            }
        })
        put("automaticNotificationSources", buildJsonArray {
            s.automaticNotificationSources.forEach { add(JsonPrimitive(it)) }
        })
        put("allowedPackages", buildJsonArray { s.allowedPackages.forEach { add(JsonPrimitive(it)) } })
        put("drafts", buildJsonArray {
            s.drafts.forEach { d ->
                add(buildJsonObject {
                    put("id", d.id)
                    put("status", d.status.name)
                    put("channel", d.channel)
                    put("sourceId", d.sourceId)
                    put("sourceLabel", d.sourceLabel)
                    put("direction", d.direction)
                    put("kind", d.kind)
                    d.amountCents?.let { put("amountCents", it) }
                    put("currency", d.currency)
                    d.last4?.let { put("last4", it) }
                    d.rawMerchant?.let { put("rawMerchant", it) }
                    d.cleanedMerchant?.let { put("cleanedMerchant", it) }
                    d.merchantKey?.let { put("merchantKey", it) }
                    put("displayName", d.displayName)
                    d.suggestedCategory?.let { put("suggestedCategory", it) }
                    d.suggestedAccountId?.let { put("suggestedAccountId", it) }
                    put("eventAtEpochSeconds", d.eventAtEpochSeconds)
                    put("createdAtEpochSeconds", d.createdAtEpochSeconds)
                    d.resolvedAtEpochSeconds?.let { put("resolvedAtEpochSeconds", it) }
                    put("preauthSuspect", d.preauthSuspect)
                    put("isFromSms", d.isFromSms)
                    d.foreignCurrencyNotice?.let { put("foreignCurrencyNotice", it) }
                    d.fingerprint?.let { put("fingerprint", it) }
                    d.deliveryHash?.let { put("deliveryHash", it) }
                    d.operationHash?.let { put("operationHash", it) }
                    if (d.suggestsOwnTransfer) put("suggestsOwnTransfer", true)
                    d.transferReferenceHash?.let { put("transferReferenceHash", it) }
                    d.accountEvidence?.let { e -> put("accountEvidence", buildJsonObject {
                        e.local?.let { put("local", it.encode()) }
                        if (e.localExtra.isNotEmpty()) put("localExtra", buildJsonArray { e.localExtra.forEach { add(it.encode()) } })
                        e.debit?.let { put("debit", it.encode()) }
                        e.credit?.let { put("credit", it.encode()) }
                        if (e.counterparty.isNotEmpty()) put("counterparty", buildJsonArray { e.counterparty.forEach { add(it.encode()) } })
                        if (e.ambiguous) put("ambiguous", true)
                        if (e.cardPayment) put("cardPayment", true)
                        if (e.settlement) put("settlement", true)
                    }) }
                    if (d.awaitsSettlement) put("awaitsSettlement", true)
                    if (d.settledAuthorization) put("settledAuthorization", true)
                    put("duplicateCount", d.duplicateCount)
                    d.possibleDuplicateOfId?.let { put("possibleDuplicateOfId", it) }
                    d.duplicateOfId?.let { put("duplicateOfId", it) }
                    if (d.walletPairDismissed) put("walletPairDismissed", true)
                    if (d.merchantInheritedFromWallet) put("merchantInheritedFromWallet", true)
                    if (d.amountUpdated) put("amountUpdated", true)
                    d.maskedText?.let { put("maskedText", it) }
                    d.formatTitleKey?.let { put("formatTitleKey", it) }
                    d.ignoreSignature?.let { put("ignoreSignature", it) }
                    d.templateId?.let { put("templateId", it) }
                    if (d.templateProvisional) put("templateProvisional", true)
                    if (d.fieldOrigins.isNotEmpty()) put("fieldOrigins", buildJsonObject {
                        d.fieldOrigins.forEach { (field, origin) -> put(field, origin) }
                    })
                    d.counterpartyRole?.let { put("counterpartyRole", it) }
                    if (d.amountAmbiguous) put("amountAmbiguous", true)
                    d.pairId?.let { put("pairId", it) }
                    if (d.rejectedPairIds.isNotEmpty()) put("rejectedPairIds", buildJsonArray {
                        d.rejectedPairIds.forEach { add(JsonPrimitive(it)) }
                    })
                    if (d.isInstantTransfer) put("isInstantTransfer", true)
                    if (d.hasFeeOrFxMarker) put("hasFeeOrFxMarker", true)
                    d.declaredFeeCents?.let { put("declaredFeeCents", it) }
                    if (d.selfTransferPhrase) put("selfTransferPhrase", true)
                    d.formatFeedback?.let { put("formatFeedback", it.toJson()) }
                    d.linkedTransactionId?.let { put("linkedTransactionId", it) }
                    d.learnedAt?.let { put("learnedAt", it) }
                    d.memoryScope?.let { put("memoryScope", it) }
                    d.memoryTransactionId?.let { put("memoryTransactionId", it) }
                    d.memoryLearning?.let { learning -> put("memoryLearning", buildJsonObject {
                        put("scope", learning.scope)
                        learning.title?.let { put("title", it) }
                        learning.categoryId?.let { put("categoryId", it) }
                        put("direction", learning.direction)
                        put("rememberMerchant", learning.rememberMerchant)
                        put("links", buildJsonArray { learning.links.forEach { add(it.encode()) } })
                        learning.chosenAccountId?.let { put("chosenAccountId", it) }
                        learning.sourceId?.let { put("sourceId", it) }
                        if (learning.identifiers.isNotEmpty()) {
                            put("identifiers", buildJsonArray { learning.identifiers.forEach { add(it.encode()) } })
                        }
                        if (learning.rememberIdentifier) put("rememberIdentifier", true)
                        if (learning.linkAccountToSource) put("linkAccountToSource", true)
                        if (learning.contradictedVerifiedAccount) put("contradictedVerifiedAccount", true)
                        if (learning.reinforcedProbableAccount) put("reinforcedProbableAccount", true)
                        if (learning.contradictedProbableAccount) put("contradictedProbableAccount", true)
                        learning.expectedProbableAccountId?.let { put("expectedProbableAccountId", it) }
                    }) }
                    put("txMatchDismissed", d.txMatchDismissed)
                })
            }
        })
        put("teachItems", buildJsonArray {
            s.teachItems.forEach { t ->
                add(buildJsonObject {
                    put("id", t.id)
                    put("sourceId", t.sourceId)
                    put("sourceLabel", t.sourceLabel)
                    put("maskedText", t.maskedText)
                    t.ignoreSignature?.let { put("ignoreSignature", it) }
                    if (t.suggestsInternalTransfer) put("suggestsInternalTransfer", true)
                    put("createdAtEpochSeconds", t.createdAtEpochSeconds)
                })
            }
        })
        put("cardLinks", buildJsonArray {
            s.cardLinks.forEach { c ->
                add(buildJsonObject {
                    put("sourceId", c.sourceId)
                    c.last4?.let { put("last4", it) }
                    put("accountId", c.accountId)
                })
            }
        })
        put("accountLinks", buildJsonArray {
            s.accountLinks.forEach { add(it.encode()) }
        })
        put("userRules", buildJsonArray {
            s.userRules.forEach { r ->
                add(buildJsonObject {
                    put("id", r.id)
                    put("sourceId", r.sourceId)
                    put("containsKeyword", r.containsKeyword)
                    put("direction", r.direction)
                    put("kind", r.kind)
                    r.categoryName?.let { put("categoryName", it) }
                })
            }
        })
        put("merchantMemory", buildJsonArray {
            s.merchantMemory.forEach { m ->
                add(buildJsonObject {
                    put("merchantKey", m.merchantKey)
                    put("rawExample", m.rawExample)
                    put("customName", m.customName)
                    m.categoryName?.let { put("categoryName", it) }
                    put("updatedAtEpochSeconds", m.updatedAtEpochSeconds)
                })
            }
        })
        put("sourceHealth", buildJsonArray {
            s.sourceHealth.forEach { h ->
                add(buildJsonObject {
                    put("sourceId", h.sourceId)
                    put("sourceLabel", h.sourceLabel)
                    put("lastReceivedEpochSeconds", h.lastReceivedEpochSeconds)
                    put("errorCount", h.errorCount)
                    put("ignored", h.ignored)
                })
            }
        })
        if (s.pendingIgnoreHits.isNotEmpty()) put("pendingIgnoreHits", buildJsonArray {
            s.pendingIgnoreHits.forEach { hit ->
                add(buildJsonObject {
                    put("id", hit.id)
                    put("scope", hit.scope)
                    put("source", hit.source)
                    put("signature", hit.signature)
                    put("at", hit.at)
                })
            }
        })
        put("authorizationReleases", buildJsonObject {
            s.authorizationReleases.forEach { (hash, epoch) -> put(hash, epoch) }
        })
        if (s.transferPairs.isNotEmpty()) put("transferPairs", buildJsonArray {
            s.transferPairs.forEach { p ->
                add(buildJsonObject {
                    put("id", p.id)
                    put("debitDraftId", p.debitDraftId)
                    put("creditDraftId", p.creditDraftId)
                    put("tier", p.tier.wire)
                    put("reason", p.reason.wire)
                    put("state", p.state.wire)
                    put("createdAtEpochSeconds", p.createdAtEpochSeconds)
                    p.feeCents?.let { put("feeCents", it) }
                    p.reasonDetail?.let { put("reasonDetail", it) }
                    p.rejectedCounterpartyKey?.let { put("rejectedCounterpartyKey", it) }
                    p.rejectedAtEpochSeconds?.let { put("rejectedAtEpochSeconds", it) }
                })
            }
        })
        put("acceptedBySource", buildJsonObject {
            s.acceptedBySource.forEach { (sourceKey, timestamps) ->
                if (timestamps.isNotEmpty()) {
                    put(sourceKey, buildJsonArray {
                        timestamps.forEach { add(JsonPrimitive(it)) }
                    })
                }
            }
        })
    }.toString()

    fun decode(raw: String): BankInboxSnapshot {
        val o = json.parseToJsonElement(raw).jsonObject
        fun JsonObject.identifier(key: String): BankIdentifier? {
            val value = this[key] as? JsonObject ?: return null
            val kind = BankIdentifierKind.fromWire(value.str("kind")) ?: return null
            val suffix = kind.suffix(value.str("suffix")) ?: return null
            return BankIdentifier(kind, suffix)
        }
        val drafts = o["drafts"]?.jsonArray?.map { el ->
            val d = el.jsonObject
            BankDraftItem(
                id = d.str("id") ?: "",
                status = BankDraftStatus.valueOf(d.str("status") ?: "PENDING"),
                channel = d.str("channel") ?: "androidNotification",
                sourceId = d.str("sourceId") ?: "",
                sourceLabel = d.str("sourceLabel") ?: "",
                direction = d.str("direction") ?: "unknown",
                kind = d.str("kind") ?: "unknown",
                amountCents = d["amountCents"]?.jsonPrimitive?.longOrNull,
                currency = d.str("currency") ?: "EUR",
                last4 = d.str("last4"),
                rawMerchant = d.str("rawMerchant"),
                cleanedMerchant = d.str("cleanedMerchant"),
                merchantKey = d.str("merchantKey"),
                displayName = d.str("displayName") ?: "",
                suggestedCategory = d.str("suggestedCategory"),
                suggestedAccountId = d.str("suggestedAccountId"),
                eventAtEpochSeconds = d["eventAtEpochSeconds"]?.jsonPrimitive?.longOrNull ?: 0L,
                createdAtEpochSeconds = d["createdAtEpochSeconds"]?.jsonPrimitive?.longOrNull ?: 0L,
                resolvedAtEpochSeconds = d["resolvedAtEpochSeconds"]?.jsonPrimitive?.longOrNull,
                preauthSuspect = d["preauthSuspect"]?.jsonPrimitive?.booleanOrNull ?: false,
                isFromSms = d["isFromSms"]?.jsonPrimitive?.booleanOrNull ?: false,
                foreignCurrencyNotice = d.str("foreignCurrencyNotice"),
                fingerprint = d.str("fingerprint"),
                deliveryHash = d.str("deliveryHash"),
                operationHash = d.str("operationHash"),
                suggestsOwnTransfer = d["suggestsOwnTransfer"]?.jsonPrimitive?.booleanOrNull ?: false,
                transferReferenceHash = d.str("transferReferenceHash"),
                accountEvidence = (d["accountEvidence"] as? JsonObject)?.let { e ->
                    BankAccountEvidence(
                        local = e.identifier("local"),
                        debit = e.identifier("debit"),
                        credit = e.identifier("credit"),
                        ambiguous = e["ambiguous"]?.jsonPrimitive?.booleanOrNull == true,
                        cardPayment = e["cardPayment"]?.jsonPrimitive?.booleanOrNull == true,
                        settlement = e["settlement"]?.jsonPrimitive?.booleanOrNull == true,
                        localExtra = (e["localExtra"] as? JsonArray).orEmpty().mapNotNull { el2 ->
                            val obj = el2 as? JsonObject ?: return@mapNotNull null
                            val kind = BankIdentifierKind.fromWire(obj.str("kind")) ?: return@mapNotNull null
                            val suffix = kind.suffix(obj.str("suffix")) ?: return@mapNotNull null
                            BankIdentifier(kind, suffix)
                        },
                        counterparty = (e["counterparty"] as? JsonArray).orEmpty().mapNotNull { el2 ->
                            val obj = el2 as? JsonObject ?: return@mapNotNull null
                            val kind = BankIdentifierKind.fromWire(obj.str("kind")) ?: return@mapNotNull null
                            val suffix = kind.suffix(obj.str("suffix")) ?: return@mapNotNull null
                            BankIdentifier(kind, suffix)
                        },
                    )
                },
                awaitsSettlement = d["awaitsSettlement"]?.jsonPrimitive?.booleanOrNull ?: false,
                settledAuthorization = d["settledAuthorization"]?.jsonPrimitive?.booleanOrNull ?: false,
                duplicateCount = d["duplicateCount"]?.jsonPrimitive?.intOrNull ?: 0,
                possibleDuplicateOfId = d.str("possibleDuplicateOfId"),
                duplicateOfId = d.str("duplicateOfId"),
                walletPairDismissed = d["walletPairDismissed"]?.jsonPrimitive?.booleanOrNull ?: false,
                merchantInheritedFromWallet = d["merchantInheritedFromWallet"]?.jsonPrimitive?.booleanOrNull ?: false,
                amountUpdated = d["amountUpdated"]?.jsonPrimitive?.booleanOrNull ?: false,
                maskedText = d.str("maskedText"),
                formatTitleKey = d.str("formatTitleKey"),
                ignoreSignature = d.str("ignoreSignature"),
                templateId = d["templateId"]?.jsonPrimitive?.longOrNull,
                templateProvisional = d["templateProvisional"]?.jsonPrimitive?.booleanOrNull == true,
                fieldOrigins = (d["fieldOrigins"] as? JsonObject).orEmpty().mapNotNull { (key, value) ->
                    (value as? JsonPrimitive)?.takeIf { it.isString }?.content?.let { key to it }
                }.toMap(),
                counterpartyRole = d.str("counterpartyRole"),
                amountAmbiguous = d["amountAmbiguous"]?.jsonPrimitive?.booleanOrNull == true,
                pairId = d.str("pairId"),
                rejectedPairIds = (d["rejectedPairIds"] as? JsonArray).orEmpty().map { it.jsonPrimitive.content },
                isInstantTransfer = d["isInstantTransfer"]?.jsonPrimitive?.booleanOrNull == true,
                hasFeeOrFxMarker = d["hasFeeOrFxMarker"]?.jsonPrimitive?.booleanOrNull == true,
                declaredFeeCents = d["declaredFeeCents"]?.jsonPrimitive?.longOrNull,
                selfTransferPhrase = d["selfTransferPhrase"]?.jsonPrimitive?.booleanOrNull == true,
                formatFeedback = (d["formatFeedback"] as? JsonObject)?.let(BankFormatFeedback::fromJson),
                linkedTransactionId = d.str("linkedTransactionId"),
                learnedAt = d["learnedAt"]?.jsonPrimitive?.longOrNull,
                memoryScope = d.str("memoryScope"),
                memoryTransactionId = d.str("memoryTransactionId"),
                memoryLearning = (d["memoryLearning"] as? JsonObject)?.let { learning ->
                    val scope = learning.str("scope") ?: return@let null
                    BankMemoryLearning(
                        scope = scope,
                        links = (learning["links"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonObject)?.let(::decodeLink) },
                        title = learning.str("title"),
                        categoryId = learning.str("categoryId"),
                        direction = learning.str("direction") ?: d.str("direction") ?: "out",
                        rememberMerchant = learning["rememberMerchant"]?.jsonPrimitive?.booleanOrNull ?: true,
                        chosenAccountId = learning.str("chosenAccountId"),
                        sourceId = learning.str("sourceId"),
                        identifiers = (learning["identifiers"] as? JsonArray).orEmpty().mapNotNull { el2 ->
                            val obj = el2 as? JsonObject ?: return@mapNotNull null
                            val kind = BankIdentifierKind.fromWire(obj.str("kind")) ?: return@mapNotNull null
                            val suffix = kind.suffix(obj.str("suffix")) ?: return@mapNotNull null
                            BankIdentifier(kind, suffix)
                        },
                        rememberIdentifier = learning["rememberIdentifier"]?.jsonPrimitive?.booleanOrNull == true,
                        linkAccountToSource = learning["linkAccountToSource"]?.jsonPrimitive?.booleanOrNull == true,
                        contradictedVerifiedAccount = learning["contradictedVerifiedAccount"]?.jsonPrimitive?.booleanOrNull == true,
                        reinforcedProbableAccount = learning["reinforcedProbableAccount"]?.jsonPrimitive?.booleanOrNull == true,
                        contradictedProbableAccount = learning["contradictedProbableAccount"]?.jsonPrimitive?.booleanOrNull == true,
                        expectedProbableAccountId = learning.str("expectedProbableAccountId"),
                    )
                },
                txMatchDismissed = d["txMatchDismissed"]?.jsonPrimitive?.booleanOrNull ?: false
            )
        }.orEmpty()
        val teachItems = o["teachItems"]?.jsonArray?.map { el ->
            val t = el.jsonObject
            BankTeachItem(
                id = t.str("id") ?: "",
                sourceId = t.str("sourceId") ?: "",
                sourceLabel = t.str("sourceLabel") ?: "",
                maskedText = t.str("maskedText") ?: "",
                ignoreSignature = t.str("ignoreSignature"),
                suggestsInternalTransfer = t["suggestsInternalTransfer"]?.jsonPrimitive?.booleanOrNull == true,
                createdAtEpochSeconds = t["createdAtEpochSeconds"]?.jsonPrimitive?.longOrNull ?: 0L
            )
        }.orEmpty()
        // Migrazione tollerante (R-00b): se la chiave manca in un file precedente, ricostruisce i contatori
        // dagli istanti già salvati su drafts + teachItems (stessa semantica di iOS).
        val acceptedBySource: Map<String, List<Long>> = when (val rawAccepted = o["acceptedBySource"]) {
            is JsonObject -> rawAccepted.entries.mapNotNull { (k, v) ->
                val arr = (v as? JsonArray)?.mapNotNull { runCatching { it.jsonPrimitive.longOrNull }.getOrNull() }
                    ?: return@mapNotNull null
                if (arr.isEmpty()) null else k.lowercase(Locale.ROOT) to arr
            }.toMap()
            null -> {
                val seeded = LinkedHashMap<String, MutableList<Long>>()
                drafts.forEach { d ->
                    if (d.sourceId.isNotEmpty() && d.createdAtEpochSeconds > 0L) {
                        seeded.getOrPut(d.sourceId.lowercase(Locale.ROOT)) { mutableListOf() }.add(d.createdAtEpochSeconds)
                    }
                }
                teachItems.forEach { t ->
                    if (t.sourceId.isNotEmpty() && t.createdAtEpochSeconds > 0L) {
                        seeded.getOrPut(t.sourceId.lowercase(Locale.ROOT)) { mutableListOf() }.add(t.createdAtEpochSeconds)
                    }
                }
                seeded
            }
            else -> emptyMap()
        }
        return BankInboxSnapshot(
            version = o["version"]?.jsonPrimitive?.intOrNull ?: 1,
            enabled = o["enabled"]?.jsonPrimitive?.booleanOrNull ?: false,
            disclosureAccepted = o["disclosureAccepted"]?.jsonPrimitive?.booleanOrNull ?: false,
            allowedPackages = o["allowedPackages"]?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty(),
            drafts = drafts,
            teachItems = teachItems,
            cardLinks = o["cardLinks"]?.jsonArray?.map { el ->
                val c = el.jsonObject
                BankCardLink(c.str("sourceId") ?: "", c.str("last4"), c.str("accountId") ?: "")
            }.orEmpty(),
            accountLinks = o["accountLinks"]?.jsonArray?.mapNotNull { (it as? JsonObject)?.let(::decodeLink) }.orEmpty(),
            memoryLegacyScope = o.str("memoryLegacyScope"),
            memoryResetScopes = (o["memoryResetScopes"] as? JsonArray).orEmpty().map { it.jsonPrimitive.content }.toSet(),
            memoryActivityScope = o.str("memoryActivityScope"),
            memoryLinkActivity = (o["memoryLinkActivity"] as? JsonObject).orEmpty().mapNotNull { (id, item) ->
                val row = item as? JsonObject ?: return@mapNotNull null
                id to BankLinkActivity(row["lastSeen"]?.jsonPrimitive?.longOrNull,
                    row["suspended"]?.jsonPrimitive?.booleanOrNull == true)
            }.toMap(),
            userRules = o["userRules"]?.jsonArray?.map { el ->
                val r = el.jsonObject
                StoredUserRule(
                    id = r.str("id") ?: "",
                    sourceId = r.str("sourceId") ?: "",
                    containsKeyword = r.str("containsKeyword") ?: "",
                    direction = r.str("direction") ?: "out",
                    kind = r.str("kind") ?: "cardPayment",
                    categoryName = r.str("categoryName")
                )
            }.orEmpty(),
            merchantMemory = o["merchantMemory"]?.jsonArray?.map { el ->
                val m = el.jsonObject
                StoredMerchantMemory(
                    merchantKey = m.str("merchantKey") ?: "",
                    rawExample = m.str("rawExample") ?: "",
                    customName = m.str("customName") ?: "",
                    categoryName = m.str("categoryName"),
                    updatedAtEpochSeconds = m["updatedAtEpochSeconds"]?.jsonPrimitive?.longOrNull ?: 0L
                )
            }.orEmpty(),
            accountConnections = (o["accountConnections"] as? JsonObject).orEmpty().mapNotNull { (id, value) ->
                val row = value as? JsonObject ?: return@mapNotNull null
                val enabled = row["enabled"]?.jsonPrimitive?.booleanOrNull ?: return@mapNotNull null
                id to BankNotificationConnection(enabled, row.str("source").orEmpty())
            }.toMap(),
            automaticNotificationSources = o["automaticNotificationSources"]?.jsonArray
                ?.map { it.jsonPrimitive.content }?.toSet().orEmpty(),
            sourceHealth = o["sourceHealth"]?.jsonArray?.map { el ->
                val h = el.jsonObject
                SourceHealth(
                    sourceId = h.str("sourceId") ?: "",
                    sourceLabel = h.str("sourceLabel") ?: "",
                    lastReceivedEpochSeconds = h["lastReceivedEpochSeconds"]?.jsonPrimitive?.longOrNull ?: 0L,
                    errorCount = h["errorCount"]?.jsonPrimitive?.intOrNull ?: 0,
                    ignored = h["ignored"]?.jsonPrimitive?.intOrNull ?: 0
                )
            }.orEmpty(),
            acceptedBySource = acceptedBySource,
            pendingIgnoreHits = (o["pendingIgnoreHits"] as? JsonArray).orEmpty().mapNotNull { item ->
                val row = item as? JsonObject ?: return@mapNotNull null
                val id = row.str("id") ?: return@mapNotNull null
                val scope = row.str("scope") ?: return@mapNotNull null
                val source = row.str("source") ?: return@mapNotNull null
                val signature = row.str("signature") ?: return@mapNotNull null
                val at = (row["at"] as? JsonPrimitive)?.longOrNull ?: return@mapNotNull null
                BankIgnoreHit(id, scope, source, signature, at)
            },
            authorizationReleases = (o["authorizationReleases"] as? JsonObject).orEmpty().mapNotNull { (hash, value) ->
                value.jsonPrimitive.longOrNull?.let { hash to it }
            }.toMap(),
            transferPairs = (o["transferPairs"] as? JsonArray).orEmpty().mapNotNull { el ->
                val p = el as? JsonObject ?: return@mapNotNull null
                val id = p.str("id") ?: return@mapNotNull null
                val debitId = p.str("debitDraftId") ?: return@mapNotNull null
                val creditId = p.str("creditDraftId") ?: return@mapNotNull null
                BankTransferPair(
                    id = id,
                    debitDraftId = debitId,
                    creditDraftId = creditId,
                    tier = BankTransferPairTier.fromWire(p.str("tier")),
                    reason = BankTransferPairReason.fromWire(p.str("reason")),
                    state = BankTransferPairState.fromWire(p.str("state")),
                    createdAtEpochSeconds = p["createdAtEpochSeconds"]?.jsonPrimitive?.longOrNull ?: 0L,
                    feeCents = p["feeCents"]?.jsonPrimitive?.longOrNull,
                    reasonDetail = p.str("reasonDetail"),
                    rejectedCounterpartyKey = p.str("rejectedCounterpartyKey"),
                    rejectedAtEpochSeconds = p["rejectedAtEpochSeconds"]?.jsonPrimitive?.longOrNull,
                )
            },
            walletAccounts = (o["walletAccounts"] as? JsonObject).orEmpty().mapNotNull { (id, value) ->
                val row = value as? JsonObject ?: return@mapNotNull null
                val enabled = row["enabled"]?.jsonPrimitive?.booleanOrNull ?: false
                val digits = (row["digits"] as? JsonArray).orEmpty()
                    .mapNotNull { normalizeWalletLast4(it.jsonPrimitive.content) }
                    .distinct()
                    .sorted()
                id to WalletAccountConfig(enabled = enabled, digits = digits)
            }.toMap(),
            walletMigrationVersion = o["walletMigrationVersion"]?.jsonPrimitive?.intOrNull ?: 0,
        )
    }
}
