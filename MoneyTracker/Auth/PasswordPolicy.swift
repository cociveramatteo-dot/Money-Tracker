import Foundation

/// Regole della password scelta dall'utente (cambio e reimpostazione).
/// Le stesse cinque regole valgono su iPhone, Android e sulla pagina web di reset (`SOCIAL/landing/auth.js`):
/// se ne cambi una, cambiale in tutti e tre i posti.
enum PasswordPolicy {
    static let minLength = 8

    /// Una chiave per ogni regola, nell'ordine in cui compaiono sotto il campo.
    static let criteriaKeys = ["pwd_crit_length", "pwd_crit_lower", "pwd_crit_upper", "pwd_crit_digit", "pwd_crit_special"]

    /// `true` per ogni regola rispettata, nello stesso ordine di `criteriaKeys`.
    static func evaluate(_ password: String) -> [Bool] {
        let chars = Array(password)
        return [
            chars.count >= minLength,
            chars.contains { $0.isASCII && $0.isLowercase },
            chars.contains { $0.isASCII && $0.isUppercase },
            chars.contains { $0.isASCII && $0.isNumber },
            chars.contains { !($0.isASCII && ($0.isLetter || $0.isNumber)) && !$0.isWhitespace },
        ]
    }

    static func isValid(_ password: String) -> Bool { evaluate(password).allSatisfy { $0 } }
}

/// Esito negativo del cambio password, già pronto per essere mostrato.
enum PasswordChangeError: Error, Equatable {
    case wrongCurrent, sameAsCurrent, network, generic
}

/// Verifica della password attuale + cambio. Separato da `SupabaseManager` per poterlo sostituire nei test.
protocol PasswordChanging {
    func change(email: String, current: String, new: String) async throws
}
