package com.bucktrail.android.auth

/**
 * Regole della password scelta dall'utente (cambio e reimpostazione).
 * Identiche a iPhone (`PasswordPolicy.swift`) e alla pagina web di reset (`SOCIAL/landing/auth.js`):
 * se ne cambi una, cambiala in tutti e tre i posti.
 */
object PasswordPolicy {
    const val MIN_LENGTH = 8

    /** Nomi delle stringhe, nell'ordine in cui compaiono sotto il campo (vedi `strings.xml`). */
    val criteriaKeys = listOf("pwd_crit_length", "pwd_crit_lower", "pwd_crit_upper", "pwd_crit_digit", "pwd_crit_special")

    private fun Char.isAsciiLetterOrDigit() = this in 'a'..'z' || this in 'A'..'Z' || this in '0'..'9'

    /** `true` per ogni regola rispettata, nell'ordine di [criteriaKeys]. */
    fun evaluate(password: String): List<Boolean> = listOf(
        password.length >= MIN_LENGTH,
        password.any { it in 'a'..'z' },
        password.any { it in 'A'..'Z' },
        password.any { it in '0'..'9' },
        password.any { !it.isAsciiLetterOrDigit() && !it.isWhitespace() },
    )

    fun isValid(password: String) = evaluate(password).all { it }
}

/** Perché un cambio password non è andato a buon fine. */
enum class PasswordChangeFailure { WrongCurrent, SameAsCurrent, Network, Generic }
