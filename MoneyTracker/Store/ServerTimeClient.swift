import Foundation

nonisolated protocol ServerTimeFetching: Sendable {
    func fetchServerEpochSeconds() async -> TimeInterval?
}

/// Legge l'intestazione `Date` da `GET {SUPABASE_URL}/auth/v1/health` (senza login, §10.2).
nonisolated final class SupabaseServerTimeClient: ServerTimeFetching, @unchecked Sendable {
    private let baseURL: URL
    private let anonKey: String
    private let session: URLSession

    init(
        baseURL: URL,
        anonKey: String,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        self.session = session
    }

    func fetchServerEpochSeconds() async -> TimeInterval? {
        let url = baseURL.appendingPathComponent("auth/v1/health")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6
        request.setValue(anonKey, forHTTPHeaderField: "apikey")

        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  let dateHeader = http.value(forHTTPHeaderField: "Date") else {
                return nil
            }
            return TrustedClock.parseHTTPDate(dateHeader)
        } catch {
            return nil
        }
    }
}
