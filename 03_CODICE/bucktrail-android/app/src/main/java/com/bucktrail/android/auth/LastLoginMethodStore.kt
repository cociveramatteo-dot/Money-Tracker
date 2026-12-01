package com.bucktrail.android.auth

import android.content.Context
import android.content.SharedPreferences

enum class LoginMethod(val wire: String) {
    APPLE("apple"),
    GOOGLE("google"),
    EMAIL("email");

    companion object {
        fun fromWire(value: String?): LoginMethod? = entries.firstOrNull { it.wire == value }
    }
}

interface LastLoginMethodStorage {
    fun get(): LoginMethod?
    fun set(method: LoginMethod)
    fun clear()
}

/**
 * Memorizza solo sul dispositivo (`SharedPreferences` "auth", chiave `auth.lastMethod`)
 * l'ultimo metodo di accesso riuscito per il badge «Ultimo usato» (§5.2, L9).
 * Resta al logout; viene cancellato all'eliminazione account.
 */
class SharedPrefsLastLoginMethodStore(private val prefs: SharedPreferences) : LastLoginMethodStorage {
    constructor(context: Context) : this(context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE))

    override fun get(): LoginMethod? = LoginMethod.fromWire(prefs.getString(KEY_LAST_METHOD, null))

    override fun set(method: LoginMethod) {
        prefs.edit().putString(KEY_LAST_METHOD, method.wire).apply()
    }

    override fun clear() {
        prefs.edit().remove(KEY_LAST_METHOD).apply()
    }

    companion object {
        const val PREFS_NAME = "auth"
        const val KEY_LAST_METHOD = "auth.lastMethod"
    }
}

class MemoryLastLoginMethodStore(private var value: LoginMethod? = null) : LastLoginMethodStorage {
    override fun get(): LoginMethod? = value
    override fun set(method: LoginMethod) { value = method }
    override fun clear() { value = null }
}
