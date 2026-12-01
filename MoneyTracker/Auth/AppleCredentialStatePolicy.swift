import Foundation
import AuthenticationServices

// MARK: - AppleCredentialStatePolicy (S-89a, §11.3)
//
// All'avvio e al ritorno in primo piano, SOLO se `auth.appleNativeUser` esiste,
// controlliamo lo stato della credenziale Apple.
// SOLO `.revoked` innesca il logout (`signOutAndClear`).
// `.notFound`, `.transferred`, `.authorized` ed errori di sistema non fanno nulla
// per evitare falsi allarmi (es. Apple Account cambiato sul telefono).

nonisolated enum AppleCredentialCheckState: Sendable, Equatable {
    case authorized
    case revoked
    case notFound
    case transferred
    case error

    init(asState: ASAuthorizationAppleIDProvider.CredentialState) {
        switch asState {
        case .authorized: self = .authorized
        case .revoked: self = .revoked
        case .notFound: self = .notFound
        case .transferred: self = .transferred
        @unknown default: self = .error
        }
    }
}

nonisolated enum AppleCredentialAction: Sendable, Equatable {
    case skipCheck
    case signOut
    case ignore
}

nonisolated enum AppleCredentialStatePolicy {
    static func shouldCheck(storedAppleUserID: String?) -> Bool {
        guard let id = storedAppleUserID else { return false }
        return !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func decide(
        storedAppleUserID: String?,
        state: AppleCredentialCheckState?
    ) -> AppleCredentialAction {
        guard shouldCheck(storedAppleUserID: storedAppleUserID) else {
            return .skipCheck
        }
        guard let state else { return .ignore }
        return state == .revoked ? .signOut : .ignore
    }
}
