import Foundation
import Testing
@testable import MoneyTracker

@Suite("Apple credential check: identity must belong to the current user (S-89)")
struct AppleIdentityOwnershipTests {
    @Test("Stale Apple user ID is ignored when the current user has no Apple identity")
    func staleIdentityIgnored() {
        #expect(AppleCredentialStatePolicy.shouldCheck(storedAppleUserID: "sub-1", currentUserHasAppleIdentity: false) == false)
        #expect(AppleCredentialStatePolicy.decide(
            storedAppleUserID: "sub-1", state: .revoked, currentUserHasAppleIdentity: false
        ) == .skipCheck)
    }

    @Test("Revoked credential still signs out when the identity belongs to the current user")
    func ownedIdentityRevoked() {
        #expect(AppleCredentialStatePolicy.decide(
            storedAppleUserID: "sub-1", state: .revoked, currentUserHasAppleIdentity: true
        ) == .signOut)
    }

    @Test("AppleNativeUserStore.clear removes the stored identifier")
    func storeClear() throws {
        let suite = "AppleIdentityOwnershipTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppleNativeUserStore(defaults: defaults)
        store.set("sub-1")
        store.clear()
        #expect(store.get() == nil)
    }
}
