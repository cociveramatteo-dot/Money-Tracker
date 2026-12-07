package com.bucktrail.android.banknotif

import java.util.Locale

data class BankNotificationConnection(val enabled: Boolean = false, val source: String = "") {
    val hasBank: Boolean get() = source.length <= 120 && PACKAGE_NAME.matches(source)

    private companion object {
        val PACKAGE_NAME = Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+")
    }
}

enum class BankConnectionStatus { OFF, WAITING, CONNECTED }

fun BankInboxSnapshot.connection(accountId: String, legacyEnabled: Boolean = false): BankNotificationConnection {
    accountConnections[accountId.lowercase(Locale.ROOT)]?.let { return it }
    val link = accountLinks.firstOrNull {
        it.accountId.equals(accountId, ignoreCase = true) && it.enabled && it.verified
    }
    return if (link == null) BankNotificationConnection(enabled = legacyEnabled)
    else BankNotificationConnection(enabled = true, source = link.sourceId)
}

fun BankInboxSnapshot.connectionStatus(connection: BankNotificationConnection): BankConnectionStatus = when {
    !enabled || !connection.enabled -> BankConnectionStatus.OFF
    connection.source in automaticNotificationSources -> BankConnectionStatus.CONNECTED
    else -> BankConnectionStatus.WAITING
}

val BankInboxSnapshot.activeAccountLinks: List<BankAccountLink>
    get() = accountLinks.filter { accountConnections[it.accountId.lowercase(Locale.ROOT)]?.enabled != false }

val BankInboxSnapshot.activeAssociationEdges: List<BankAssociationEdge>
    get() = associationEdges.filter { edge ->
        if (BankAccountIdentity.isWalletSource(edge.sourceId)) true
        else accountConnections[edge.accountId.lowercase(Locale.ROOT)]?.enabled != false
    }
