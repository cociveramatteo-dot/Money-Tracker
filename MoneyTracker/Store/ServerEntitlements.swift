import Foundation

nonisolated struct ServerEntitlementResponse: Equatable, Sendable {
    let grantState: ServerGrantState
    let trialStartedAtEpochSeconds: TimeInterval?
}

nonisolated enum VerifyPurchaseResult: Equatable, Sendable {
    case verified
    case alreadyLinked
    case accountMismatch
    case rejected(Int)
    case retryableError
}

nonisolated protocol ServerEntitlementsTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

nonisolated struct URLSessionEntitlementsTransport: ServerEntitlementsTransport {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }
}

/// Client ↔ server per `mt_entitlements`, `report_trial_start` e `verify-purchase` (S-92i, §9).
nonisolated final class ServerEntitlementsClient: @unchecked Sendable {
    private let baseURL: URL
    private let anonKey: String
    private let transport: ServerEntitlementsTransport
    private let lock = NSLock()
    private var pendingAppleJWS: String?

    init(
        baseURL: URL,
        anonKey: String,
        transport: ServerEntitlementsTransport = URLSessionEntitlementsTransport()
    ) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        self.transport = transport
    }

    func enqueueApplePurchase(jws: String) {
        lock.lock()
        pendingAppleJWS = jws
        lock.unlock()
    }

    func clearPendingQueue() {
        lock.lock()
        pendingAppleJWS = nil
        lock.unlock()
    }

    var hasPendingVerification: Bool {
        lock.lock()
        defer { lock.unlock() }
        return pendingAppleJWS != nil
    }

    func reportTrialStart(startedAtEpochSeconds: TimeInterval, jwt: String) async -> TimeInterval? {
        let url = baseURL.appendingPathComponent("rest/v1/rpc/report_trial_start")
        var req = makeRequest(url: url, method: "POST", jwt: jwt)
        let iso = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: startedAtEpochSeconds))
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["p_started": iso])

        do {
            let (data, http) = try await transport.send(req)
            guard (200..<300).contains(http.statusCode) else { return nil }
            if let str = try? JSONDecoder().decode(String.self, from: data) {
                return Self.parseISO8601(str)
            }
            return nil
        } catch {
            return nil
        }
    }

    func fetchServerEntitlement(jwt: String) async -> ServerEntitlementResponse? {
        guard var comps = URLComponents(url: baseURL.appendingPathComponent("rest/v1/mt_entitlements"), resolvingAgainstBaseURL: false) else {
            return nil
        }
        comps.queryItems = [URLQueryItem(name: "select", value: "*")]
        guard let url = comps.url else { return nil }
        let req = makeRequest(url: url, method: "GET", jwt: jwt)

        do {
            let (data, http) = try await transport.send(req)
            guard (200..<300).contains(http.statusCode) else { return nil }
            guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return nil
            }
            guard let row = rows.first else {
                return ServerEntitlementResponse(grantState: .none, trialStartedAtEpochSeconds: nil)
            }
            let trialStart = (row["trial_started_at"] as? String).flatMap(Self.parseISO8601)
            let store = row["purchase_store"] as? String
            let revoked = (row["revoked_at"] as? String)?.isEmpty == false

            let grant: ServerGrantState
            if revoked {
                grant = .revoked
            } else if store == "grant" {
                grant = .grant
            } else if store == "google" {
                grant = .otherPlatform
            } else {
                // Scelta voluta: `purchase_store == "apple"` (o ogni altro valore) -> `.none`. L'acquisto Apple
                // sblocca il dispositivo tramite StoreKit locale, non tramite il grant del server.
                grant = .none
            }
            return ServerEntitlementResponse(grantState: grant, trialStartedAtEpochSeconds: trialStart)
        } catch {
            return nil
        }
    }

    func verifyApplePurchase(jws: String, jwt: String) async -> VerifyPurchaseResult {
        let url = baseURL.appendingPathComponent("functions/v1/verify-purchase")
        var req = makeRequest(url: url, method: "POST", jwt: jwt)
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "platform": "apple",
            "jws": jws
        ])

        do {
            let (_, http) = try await transport.send(req)
            switch http.statusCode {
            case 200..<300:
                clearPendingQueue()
                return .verified
            case 409:
                clearPendingQueue()
                return .alreadyLinked
            case 403:
                clearPendingQueue()
                return .accountMismatch
            case 400..<500:
                clearPendingQueue()
                return .rejected(http.statusCode)
            default:
                enqueueApplePurchase(jws: jws)
                return .retryableError
            }
        } catch {
            enqueueApplePurchase(jws: jws)
            return .retryableError
        }
    }

    func flushPendingVerificationIfNeeded(jwt: String) async -> VerifyPurchaseResult? {
        let jws = lock.withLock { pendingAppleJWS }
        guard let jws else { return nil }
        return await verifyApplePurchase(jws: jws, jwt: jwt)
    }

    private func makeRequest(url: URL, method: String, jwt: String) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 8
        req.setValue(anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return req
    }

    private static func parseISO8601(_ str: String) -> TimeInterval? {
        let frac = ISO8601DateFormatter()
        frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = frac.date(from: str) { return d.timeIntervalSince1970 }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: str)?.timeIntervalSince1970
    }
}
