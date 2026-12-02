import Foundation
import CryptoKit
import Security

// MARK: - NonceFactory & IdTokenNonceValidator (S-89a, §4.1, L10)
//
// Schema condiviso iOS + Android:
//   grezzo = base64url senza padding di 32 byte casuali (43 caratteri; mai loggato, mai salvato)
//   hash   = hex_minuscolo(SHA256(UTF-8(grezzo))) (64 caratteri)
// Al fornitore (Apple/Google) va `hashed`; a Supabase `signInWithIdToken` va `raw`.

nonisolated enum NonceError: Error, Equatable, Sendable {
    case emptyInput
    case randomGenerationFailed(OSStatus)
}

nonisolated struct NoncePair: Sendable, Equatable {
    let raw: String
    let hashed: String
}

nonisolated enum NonceFactory {
    static let byteLength = 32
    static let expectedRawLength = 43
    static let expectedHashLength = 64

    /// Genera una coppia (raw, hashed) crittograficamente sicura per un singolo tentativo di accesso.
    static func generate() throws -> NoncePair {
        var bytes = [UInt8](repeating: 0, count: byteLength)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw NonceError.randomGenerationFailed(status)
        }
        let raw = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let hashed = try hash(raw)
        return NoncePair(raw: raw, hashed: hashed)
    }

    /// Calcola `hex_minuscolo(SHA256(UTF-8(raw)))`. Rifiuta stringa vuota.
    static func hash(_ raw: String) throws -> String {
        guard !raw.isEmpty else { throw NonceError.emptyInput }
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// Controllo lato client della claim `nonce` nell'ID token prima di inviarlo a Supabase (§4.1).
/// Non verifica la firma crittografica (la verifica Supabase lato server).
/// Difende da token Google in cache generati con un nonce precedente.
nonisolated enum IdTokenNonceValidator {
    static func extractNonce(from idToken: String) -> String? {
        let parts = idToken.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        guard let payloadData = base64URLDecode(String(parts[1])) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] else {
            return nil
        }
        return json["nonce"] as? String
    }

    static func matches(idToken: String, expectedHashedNonce: String) -> Bool {
        guard !expectedHashedNonce.isEmpty else { return false }
        guard let actual = extractNonce(from: idToken) else { return false }
        return actual == expectedHashedNonce
    }

    private static func base64URLDecode(_ input: String) -> Data? {
        guard !input.isEmpty else { return nil }
        var base64 = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder == 1 { return nil }
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: base64)
    }
}
