import Foundation
import Testing
@testable import MoneyTracker

private nonisolated final class StubEntitlementsTransport: ServerEntitlementsTransport, @unchecked Sendable {
    var handler: (@Sendable (URLRequest) throws -> (Data, Int))?

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let handler else { throw URLError(.cannotConnectToHost) }
        let (data, status) = try handler(request)
        let http = HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
        return (data, http)
    }
}

@Suite("ServerEntitlements iOS Client↔Server (S-92i)")
struct ServerEntitlementsTests {
    @Test("reportTrialStart parses returned minimum timestamp")
    func reportTrialStartParsesISO() async {
        let transport = StubEntitlementsTransport()
        transport.handler = { req in
            #expect(req.url?.path.hasSuffix("/rest/v1/rpc/report_trial_start") == true)
            #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer jwt-1")
            return (Data("\"2026-12-01T10:00:00Z\"".utf8), 200)
        }
        let client = ServerEntitlementsClient(
            baseURL: URL(string: "https://example.supabase.co")!,
            anonKey: "anon",
            transport: transport
        )
        let res = await client.reportTrialStart(startedAtEpochSeconds: 1_796_200_000, jwt: "jwt-1")
        #expect(res == 1_796_119_200)
    }

    @Test("fetchServerEntitlement maps Google purchase to otherPlatform and revoked_at to revoked")
    func fetchServerEntitlementMapping() async {
        let transport = StubEntitlementsTransport()
        transport.handler = { _ in
            let body = """
            [{"user_id":"u1","trial_started_at":"2026-12-01T10:00:00Z","purchase_store":"google","revoked_at":null}]
            """
            return (Data(body.utf8), 200)
        }
        let client = ServerEntitlementsClient(
            baseURL: URL(string: "https://example.supabase.co")!,
            anonKey: "anon",
            transport: transport
        )
        let res = await client.fetchServerEntitlement(jwt: "jwt-1")
        #expect(res?.grantState == .otherPlatform)
        #expect(res?.trialStartedAtEpochSeconds == 1_796_119_200)

        transport.handler = { _ in
            let body = """
            [{"user_id":"u1","purchase_store":"google","revoked_at":"2026-12-02T00:00:00Z"}]
            """
            return (Data(body.utf8), 200)
        }
        let resRevoked = await client.fetchServerEntitlement(jwt: "jwt-1")
        #expect(resRevoked?.grantState == .revoked)
    }

    @Test("verifyApplePurchase queues on network/502 error, flushes on retry, clears on 409")
    func verifyPurchaseOfflineQueueAnd409() async {
        let transport = StubEntitlementsTransport()
        transport.handler = { _ in (Data("{\"error\":\"down\"}".utf8), 502) }
        let client = ServerEntitlementsClient(
            baseURL: URL(string: "https://example.supabase.co")!,
            anonKey: "anon",
            transport: transport
        )

        let r1 = await client.verifyApplePurchase(jws: "jws-token-1", jwt: "jwt-1")
        #expect(r1 == .retryableError)
        #expect(client.hasPendingVerification == true)

        transport.handler = { _ in (Data("{\"state\":\"full\"}".utf8), 200) }
        let r2 = await client.flushPendingVerificationIfNeeded(jwt: "jwt-1")
        #expect(r2 == .verified)
        #expect(client.hasPendingVerification == false)

        transport.handler = { _ in (Data("{\"error\":\"already_linked\"}".utf8), 409) }
        let r3 = await client.verifyApplePurchase(jws: "jws-token-2", jwt: "jwt-2")
        #expect(r3 == .alreadyLinked)
        #expect(client.hasPendingVerification == false)
    }
}
