import Foundation
import AuthenticationServices

// MARK: - SocialAuthError & SocialAuthErrorMapper (S-89a, §11.1)

nonisolated enum SocialAuthError: Error, Equatable, Sendable {
    case cancelled
    case appleAccountMissing
    case notConfigured(LoginMethod)
    case nonceMismatch
    case missingIdentityToken
    case missingAuthorizationCode
    case offline
    case accountBanned
    case rateLimited
    case providerDisabled
    case invalidCredentials
    case generic(String)
}

nonisolated enum SocialAuthErrorMapper {
    /// Restituisce `nil` quando l'utente ha annullato volontariamente l'accesso (§11.1: nessun messaggio).
    nonisolated static func messageKey(for error: Error) -> String? {
        if let social = error as? SocialAuthError {
            return messageKey(forSocialError: social)
        }

        if let authError = error as? ASAuthorizationError {
            switch authError.code {
            case .canceled:
                return nil
            case .unknown, .notHandled:
                return "auth_error_apple_account_missing"
            default:
                return "auth_error_social_retry"
            }
        }

        let nsError = error as NSError
        // GoogleSignIn cancellation code (-5 in com.google.GIDSignIn)
        if nsError.domain == "com.google.GIDSignIn" && nsError.code == -5 {
            return nil
        }

        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet,
                 NSURLErrorNetworkConnectionLost,
                 NSURLErrorTimedOut,
                 NSURLErrorCannotFindHost,
                 NSURLErrorCannotConnectToHost,
                 NSURLErrorDataNotAllowed:
                return "auth_error_offline"
            default:
                break
            }
        }

        let raw = error.localizedDescription.lowercased()
        if raw.contains("canceled") || raw.contains("cancelled") || raw.contains("user cancel") {
            return nil
        }
        if raw.contains("user_banned") || raw.contains("user is banned") || raw.contains("banned") {
            return "auth_error_account_banned"
        }
        if raw.contains("over_request_rate_limit") || raw.contains("rate limit") || raw.contains("too many") || raw.contains("429") {
            return "auth_error_rate_limit"
        }
        if raw.contains("provider is not enabled") || raw.contains("unsupported provider") {
            return "auth_error_provider_disabled"
        }
        if raw.contains("nonce") || raw.contains("invalid id token") || raw.contains("id_token") || raw.contains("token is expired") {
            return "auth_error_social_retry"
        }
        if raw.contains("invalid login") || raw.contains("invalid credentials") || raw.contains("invalid email or password") {
            return "auth_error_invalid_credentials_with_social_hint"
        }
        if raw.contains("network") || raw.contains("connection") || raw.contains("offline") || raw.contains("internet") {
            return "auth_error_offline"
        }
        return "auth_error_social_retry"
    }

    nonisolated static func messageKey(forSocialError error: SocialAuthError) -> String? {
        switch error {
        case .cancelled:
            return nil
        case .appleAccountMissing:
            return "auth_error_apple_account_missing"
        case .notConfigured(.google):
            return "auth_error_google_not_configured"
        case .notConfigured(.apple):
            return "auth_error_apple_not_configured"
        case .notConfigured(.email):
            return "auth_error_provider_disabled"
        case .nonceMismatch, .missingIdentityToken, .missingAuthorizationCode:
            return "auth_error_social_retry"
        case .offline:
            return "auth_error_offline"
        case .accountBanned:
            return "auth_error_account_banned"
        case .rateLimited:
            return "auth_error_rate_limit"
        case .providerDisabled:
            return "auth_error_provider_disabled"
        case .invalidCredentials:
            return "auth_error_invalid_credentials_with_social_hint"
        case .generic:
            return "auth_error_social_retry"
        }
    }

    /// Risolve la chiave nel testo localizzato dell'app (fallback leggibile in italiano se chiave mancante).
    nonisolated static func localizedMessage(for error: Error, bundle: Bundle = .main) -> String? {
        guard let key = messageKey(for: error) else { return nil }
        return localizedString(forKey: key, bundle: bundle)
    }

    nonisolated static func localizedString(forKey key: String, bundle: Bundle = .main) -> String {
        let fallback = defaultItalianMessage(forKey: key)
        return bundle.localizedString(forKey: key, value: fallback, table: nil)
    }

    nonisolated static func defaultItalianMessage(forKey key: String) -> String {
        switch key {
        case "auth_error_apple_account_missing":
            return "Accedi al tuo Apple Account nelle Impostazioni del telefono e riprova."
        case "auth_error_google_not_configured":
            return "Accesso con Google non ancora configurato. Usa «Continua con email»."
        case "auth_error_apple_not_configured":
            return "Accesso con Apple non ancora configurato su questa build. Usa «Continua con email»."
        case "auth_error_offline":
            return "Serve una connessione a internet per accedere."
        case "auth_error_social_retry":
            return "Accesso non riuscito. Riprova."
        case "auth_error_account_banned":
            return "Questo account è disattivato. Scrivi a ciao@bucktrailapp.com."
        case "auth_error_rate_limit":
            return "Troppi tentativi. Aspetta qualche minuto e riprova."
        case "auth_error_provider_disabled":
            return "Questo metodo di accesso non è disponibile al momento."
        case "auth_error_invalid_credentials_with_social_hint":
            return "Email o password non corretti. Se ti sei registrato con Apple o Google usa quei pulsanti."
        default:
            return "Accesso non riuscito. Riprova."
        }
    }
}
