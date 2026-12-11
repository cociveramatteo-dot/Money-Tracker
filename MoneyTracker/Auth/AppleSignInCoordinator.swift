import Foundation
import AuthenticationServices
import UIKit

// MARK: - AppleSignInCoordinator (S-89b, §4.2, §8.1, §11.3)
//
// Incapsula ASAuthorizationAppleIDProvider + ASAuthorizationController in async/await.
// Scope: solo `.email` al login (L2, D3), vuoto alla ri-autenticazione per revoca (§8.1).
// Mai loggare identityToken né authorizationCode (F7).

nonisolated struct AppleSignInResult: Sendable, Equatable {
    let idToken: String
    let authorizationCode: String?
    let userID: String
    let email: String?
}

@MainActor
protocol AppleSignInCoordinating: AnyObject {
    func signIn(hashedNonce: String, includeEmailScope: Bool) async throws -> AppleSignInResult
    func checkCredentialState(userID: String) async -> AppleCredentialCheckState
}

@MainActor
final class AppleSignInCoordinator: NSObject, AppleSignInCoordinating {
    static let shared = AppleSignInCoordinator()

    private var activeContinuation: CheckedContinuation<AppleSignInResult, Error>?
    private var activeController: ASAuthorizationController?

    func signIn(hashedNonce: String, includeEmailScope: Bool = true) async throws -> AppleSignInResult {
        if activeContinuation != nil {
            throw SocialAuthError.cancelled
        }

        return try await withCheckedThrowingContinuation { continuation in
            self.activeContinuation = continuation

            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            request.requestedScopes = includeEmailScope ? [.email] : []
            request.nonce = hashedNonce

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.activeController = controller
            controller.performRequests()
        }
    }

    func checkCredentialState(userID: String) async -> AppleCredentialCheckState {
        await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, error in
                if error != nil {
                    continuation.resume(returning: .error)
                } else {
                    continuation.resume(returning: AppleCredentialCheckState(asState: state))
                }
            }
        }
    }

    private func finish(with result: Result<AppleSignInResult, Error>) {
        guard let continuation = activeContinuation else { return }
        activeContinuation = nil
        activeController = nil
        continuation.resume(with: result)
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerDelegate {
    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        let outcome: Result<AppleSignInResult, Error>
        if let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
           let tokenData = credential.identityToken,
           let idToken = String(data: tokenData, encoding: .utf8),
           !idToken.isEmpty {
            let authCode = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            outcome = .success(AppleSignInResult(
                idToken: idToken,
                authorizationCode: authCode,
                userID: credential.user,
                email: credential.email
            ))
        } else {
            outcome = .failure(SocialAuthError.missingIdentityToken)
        }

        Task { @MainActor in
            self.finish(with: outcome)
        }
    }

    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        Task { @MainActor in
            self.finish(with: .failure(error))
        }
    }
}

extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
    @available(iOS, deprecated: 26.0, message: "ultima risorsa senza scena: UIWindow(frame:)")
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        if let keyWindow = activeScene?.windows.first(where: \.isKeyWindow) ?? activeScene?.windows.first {
            return keyWindow
        }
        if let activeScene { return UIWindow(windowScene: activeScene) }
        return UIWindow(frame: .zero)   // ultima risorsa, nessuna scena attiva
    }
}
