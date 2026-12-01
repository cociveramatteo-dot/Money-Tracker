import Foundation
import GoogleSignIn
import UIKit

// MARK: - GoogleSignInCoordinator (S-89b, §4.3, L3, L12)
//
// Usa GoogleSignIn-iOS 9.2.0 con supporto nonce personalizzato (`skip nonce check` SPENTO in Supabase).
// Nessun scope aggiuntivo oltre openid/email/profile.
// Dopo aver estratto il token, `GIDSignIn.sharedInstance.signOut()` chiude la sessione SDK:
// l'unica sessione attiva nell'app è quella Supabase (L12).

nonisolated struct GoogleSignInResult: Sendable, Equatable {
    let idToken: String
    let accessToken: String?
}

@MainActor
protocol GoogleSignInCoordinating: AnyObject {
    func signIn(hashedNonce: String) async throws -> GoogleSignInResult
    func clearSDKSession()
}

@MainActor
final class GoogleSignInCoordinator: GoogleSignInCoordinating {
    static let shared = GoogleSignInCoordinator()

    /// Gestisce il callback URL di ritorno dal foglio Google (`onOpenURL` in `MoneyTrackerApp`).
    @discardableResult
    static func handleOpenURL(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    func signIn(hashedNonce: String) async throws -> GoogleSignInResult {
        guard SocialLogin.isGoogleConfigured else {
            throw SocialAuthError.notConfigured(.google)
        }
        guard let presenter = Self.topViewController() else {
            throw SocialAuthError.generic("No presenting view controller")
        }

        // GIDServerClientID volutamente NON impostato (§4.3): `aud` deve essere il client iOS.
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: SocialLogin.googleClientID)
        defer { clearSDKSession() }

        let result: GoogleSignInResult = try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.signIn(
                withPresenting: presenter,
                hint: nil,
                additionalScopes: nil,
                nonce: hashedNonce
            ) { signInResult, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let signInResult,
                          let idToken = signInResult.user.idToken?.tokenString,
                          !idToken.isEmpty {
                    let accessToken = signInResult.user.accessToken.tokenString
                    continuation.resume(returning: GoogleSignInResult(
                        idToken: idToken,
                        accessToken: accessToken.isEmpty ? nil : accessToken
                    ))
                } else {
                    continuation.resume(throwing: SocialAuthError.missingIdentityToken)
                }
            }
        }

        return result
    }

    func clearSDKSession() {
        GIDSignIn.sharedInstance.signOut()
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let root = activeScene?.windows.first(where: \.isKeyWindow)?.rootViewController
            ?? activeScene?.windows.first?.rootViewController
        var current = root
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }
}
