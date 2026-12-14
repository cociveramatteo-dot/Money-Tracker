import SwiftData
import SwiftUI

/// Pannello nero (come la card del Sentiero) che si apre sopra la barra tenendo premuta un'icona.
struct TabShortcutPanel: View {
    let tab: Int
    let title: LocalizedStringKey
    let onSelect: (TabShortcut) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(DS.Typo.sectionTitle).foregroundStyle(DS.heroText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: DS.Space.s)
                Button {
                    haptic(.soft)
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DS.heroSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Chiudi"))
                .accessibilityIdentifier("shortcutPanel_close")
            }
            .padding(.leading, 18)
            .padding(.trailing, 4)
            .padding(.top, 4)

            if tab == 2 {
                AppOpenCalendarView()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            } else {
                TabShortcutList(tab: tab, onSelect: onSelect)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 8)
            }
        }
        .background(DS.hero, in: RoundedRectangle(cornerRadius: 24))
        // Bordo sottile: in tema scuro il pannello non si confonde con lo sfondo.
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(DS.heroSecondary.opacity(0.22), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.28), radius: 20, y: 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .guideAnchor(.tabShortcutPanel, cornerRadius: 24, padding: 5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shortcutPanel")
        .accessibilityAction(.escape, onClose)
    }
}

/// Le voci di una scheda. I conteggi si leggono solo mentre il pannello è aperto.
private struct TabShortcutList: View {
    let tab: Int
    let onSelect: (TabShortcut) -> Void

    @Query private var transactions: [Transaction]
    @Query private var splits: [Split]
    @AppStorage(OverdueConfirmDelay.appStorageKey) private var overdueDelayRaw = OverdueConfirmDelay.nextDay.rawValue

    private var overdueCount: Int {
        OverduePlannedMovements.list(
            from: transactions,
            relativeTo: Calendar.current.startOfDay(for: Date()),
            delay: OverdueConfirmDelay.from(raw: overdueDelayRaw)
        ).count
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(TabShortcut.list(for: tab).enumerated()), id: \.element.id) { index, shortcut in
                let count = shortcut == .toConfirm ? overdueCount : nil
                let enabled = shortcut == .toConfirm ? (count ?? 0) > 0 : (shortcut != .reimburse || !splits.isEmpty)
                Button {
                    haptic(.soft)
                    onSelect(shortcut)
                } label: {
                    HStack(spacing: DS.Space.m) {
                        Image(systemName: shortcut.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DS.heroAccent)
                            .frame(width: 24)
                        Text(shortcut.title)
                            .font(DS.Typo.rowName)
                            .foregroundStyle(DS.heroText)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: DS.Space.s)
                        if let count {
                            Text("\(count)").font(DS.Typo.secondary).foregroundStyle(DS.heroSecondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(enabled ? 1 : 0.4)
                .disabled(!enabled)
                .accessibilityIdentifier("shortcut_\(shortcut.rawValue)")
                .popIn(index * 2 + 2, rise: 10, scale: 1)
            }
        }
    }
}
