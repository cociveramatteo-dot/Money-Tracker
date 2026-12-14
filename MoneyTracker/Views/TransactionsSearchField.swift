import SwiftUI

struct TransactionsSearchField: View {
    @Binding var text: String
    let identifier: String
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: DS.Space.s) {
            Image(systemName: "magnifyingglass")
                .scaledFont(size: 14)
                .foregroundStyle(focused ? DS.accent : DS.smoke)
            TextField("", text: $text, prompt: Text("Cerca per nome").foregroundStyle(DS.smoke))
                .accessibilityLabel(Text("Cerca per nome"))
                .font(DS.Typo.rowName)
                .foregroundStyle(DS.ink)
                .submitLabel(.done)
                .accessibilityIdentifier(identifier)
                .focused($focused)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(size: 14)
                        .foregroundStyle(DS.smoke)
                }
            }
        }
        .padding(.horizontal, DS.Layout.margin)
        .frame(minHeight: 46)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: DS.Layout.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: DS.Layout.cardRadius).strokeBorder(DS.fog))
        // Il contorno attivo si allarga dalla lente fino a tutto il campo.
        .overlay(alignment: .leading) {
            GeometryReader { geometry in
                RoundedRectangle(cornerRadius: DS.Layout.cardRadius)
                    .strokeBorder(DS.accent, lineWidth: 1.5)
                    .frame(width: focused ? geometry.size.width : 44)
                    .opacity(focused ? 1 : 0)
                    .animation(reduceMotion ? nil : Motion.move, value: focused)
            }
            .allowsHitTesting(false)
        }
    }
}
