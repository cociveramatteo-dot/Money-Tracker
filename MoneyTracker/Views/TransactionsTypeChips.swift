import SwiftUI

struct TransactionsTypeChips: View {
    let typeChipHeight: CGFloat
    @Binding var selectedType: TxFilter
    /// Mostra il chip «Da rimborsare» (S-80 §6.2) solo se esiste almeno una spesa divisa o se è già attivo.
    var showsReimbursements = false

    private var filters: [TxFilter] {
        showsReimbursements || selectedType == .daRimborsare
            ? [.tutti, .fisse, .daRimborsare, .trasf, .uscite, .entrate, .ricorrenti]
            : [.tutti, .fisse, .trasf, .uscite, .entrate, .ricorrenti]
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(filters, id: \.self) { f in
                        Button {
                            // Senza animazione: la lista si ridisegna di colpo (animata, le righe si sovrapponevano).
                            selectedType = f
                        } label: {
                            HStack(spacing: 6) {
                                if f == .daRimborsare {
                                    Image(systemName: "person.2.fill")
                                        .scaledFont(size: 12, weight: .semibold)
                                        .accessibilityHidden(true)
                                }
                                Text(LocalizedStringKey(f.rawValue))
                            }
                            .font(DS.Typo.secondary.weight(selectedType == f ? .semibold : .medium))
                            .foregroundStyle(selectedType == f ? DS.surface : DS.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: typeChipHeight)
                            .background(selectedType == f ? DS.ink : DS.surface, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selectedType == f ? Color.clear : DS.fog))
                        }
                        .buttonStyle(.plain)
                        .animation(.easeInOut(duration: 0.15), value: selectedType)
                        .accessibilityAddTraits(selectedType == f ? [.isSelected] : [])
                        .accessibilityIdentifier("txFilterBlock_\(f.rawValue)")
                        .id(f)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, DS.Space.s)
            }
            .accessibilityIdentifier("tx_typeChips")
            // Aperto da Home («Vedi tutti»): il chip «Da rimborsare» attivo deve essere visibile.
            .onChange(of: selectedType, initial: true) { _, value in
                guard value == .daRimborsare else { return }
                proxy.scrollTo(value, anchor: .center)
            }
        }
    }
}
