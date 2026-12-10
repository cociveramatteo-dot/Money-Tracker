import Foundation
import Supabase

/// Implementazione reale: verifica la password attuale con una chiamata «password grant» a parte
/// (la sessione dell'app non viene toccata) e poi aggiorna l'utente con la nuova.
struct LivePasswordChanger: PasswordChanging {
    let client: SupabaseClient

    func change(email: String, current: String, new: String) async throws {
        guard current != new else { throw PasswordChangeError.sameAsCurrent }
        try await verifyCurrent(email: email, password: current)
        do {
            try await client.auth.update(user: UserAttributes(password: new))
        } catch {
            throw Self.map(error)
        }
    }

    private func verifyCurrent(email: String, password: String) async throws {
        var comps = URLComponents(url: SupabaseConfig.url.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "grant_type", value: "password")]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200..<300: return
            case 400, 401: throw PasswordChangeError.wrongCurrent
            default: throw PasswordChangeError.generic
            }
        } catch let error as PasswordChangeError {
            throw error
        } catch {
            throw Self.map(error)
        }
    }

    static func map(_ error: Error) -> PasswordChangeError {
        if let e = error as? PasswordChangeError { return e }
        if (error as? URLError) != nil { return .network }
        let raw = error.localizedDescription.lowercased()
        if raw.contains("different from the old") || raw.contains("same_password") || raw.contains("same password") { return .sameAsCurrent }
        if raw.contains("network") || raw.contains("connection") || raw.contains("offline") { return .network }
        return .generic
    }
}
