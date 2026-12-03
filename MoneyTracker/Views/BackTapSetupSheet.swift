import SwiftUI

struct BackTapSetupGuide: View {
    @State private var showQuickAdd = false

    var body: some View {
        AutomationStep(1, "automation_back_import", image: "automation-movement") {
            AutomationLink("automation_add_in_shortcuts", url: AutomationLinks.movement)
                .accessibilityIdentifier("btn_backtapCreate")
        }
        AutomationStep(2, "automation_back_search", image: "automation-back-search")
        AutomationStep(3, "automation_back_gesture", image: "automation-back-gesture")
        AutomationStep(4, "automation_back_shortcuts", image: "automation-back-shortcuts")
        AutomationStep(5, "automation_back_assign", image: "automation-back-assign")
        AutomationStep(6, "automation_back_confirm", image: "automation-back-confirm")
        AutomationStep(7, "automation_back_try", image: "automation-back-run") {
            Button("siri_backtap_try") {
                FullAccessGate.run { showQuickAdd = true }
            }
            .font(DS.Typo.rowName.weight(.semibold))
            .tint(DS.accent)
            .frame(minHeight: 44)
            .accessibilityIdentifier("btn_backtapTry")
        }
        .sheet(isPresented: $showQuickAdd) { AddTransactionView() }
    }
}
