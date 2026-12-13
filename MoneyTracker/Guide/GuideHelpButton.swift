import SwiftUI

/// Pulsante «?» contestuale (S-91s): apre la Mappa numerata della schermata, stesso stile di quello in Impostazioni.
/// Va messo solo dove la barra superiore ha spazio (vedi `.cantiere/tmp/s91s-aiuto.md`).
struct GuideHelpButton: View {
    let map: GuideMapID
    let identifier: String

    var body: some View {
        Button {
            haptic(.soft)
            GuideStore.shared.openMap(map, sheetPresented: map.host == .addTransactionSheet)
        } label: {
            Image(systemName: "questionmark.circle")
                .scaledFont(size: 16, weight: .medium)
                .foregroundStyle(DS.smoke)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(GuideL10n.string("guide_help_a11y", fallback: "Aiuto: come si usa questa schermata"))
        .accessibilityIdentifier(identifier)
    }
}
