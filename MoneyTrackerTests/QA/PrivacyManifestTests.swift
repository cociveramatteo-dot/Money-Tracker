import Foundation
import Testing
@testable import MoneyTracker

/// QA-001 (2026-12-10): l'app non aveva `PrivacyInfo.xcprivacy`, obbligatorio per l'App Store
/// quando si usano API «a motivo richiesto». Questo test impedisce che sparisca o diventi incompleto.
@Suite("QA · manifest privacy")
struct PrivacyManifestTests {
    private func manifest() throws -> [String: Any] {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
                               "PrivacyInfo.xcprivacy assente dal bundle dell'app")
        let data = try Data(contentsOf: url)
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test("Nessun tracciamento dichiarato")
    func noTracking() throws {
        let plist = try manifest()
        #expect(plist["NSPrivacyTracking"] as? Bool == false)
        #expect((plist["NSPrivacyTrackingDomains"] as? [Any])?.isEmpty == true)
    }

    @Test("Le quattro categorie di API a motivo richiesto usate dall'app sono dichiarate")
    func requiredReasonAPIs() throws {
        let types = (try manifest()["NSPrivacyAccessedAPITypes"] as? [[String: Any]]) ?? []
        let declared = Set(types.compactMap { $0["NSPrivacyAccessedAPIType"] as? String })
        for category in ["UserDefaults", "FileTimestamp", "DiskSpace", "SystemBootTime"] {
            #expect(declared.contains("NSPrivacyAccessedAPICategory\(category)"), "manca \(category)")
        }
        for entry in types {
            #expect(((entry["NSPrivacyAccessedAPITypeReasons"] as? [String]) ?? []).isEmpty == false)
        }
    }
}
