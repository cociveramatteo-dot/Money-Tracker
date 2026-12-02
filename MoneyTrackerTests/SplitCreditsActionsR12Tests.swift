import Testing
@testable import MoneyTracker

@MainActor
@Suite("Split Credits Filter Actions (R-12)")
struct SplitCreditsActionsR12Tests {
    @Test("Toggle Pianificato/Conferma consentito solo su spese non fisse")
    func canTogglePlannedRule() {
        #expect(SplitCreditsFilterView.canTogglePlanned(isFixed: false) == true)
        #expect(SplitCreditsFilterView.canTogglePlanned(isFixed: true) == false)
    }
}
