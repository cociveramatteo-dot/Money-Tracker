import SwiftUI

/// Calendario delle aperture: quadratino verde se quel giorno l'app è stata aperta, vuoto se no.
struct AppOpenCalendarView: View {
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @State private var month = Date()
    @State private var showsPercent = false
    @State private var opened: Set<String> = []

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    private var firstMonth: Date {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let first = opened.min().flatMap { formatter.date(from: $0) } ?? Date()
        return calendar.dateInterval(of: .month, for: first)?.start ?? first
    }

    private var canGoBack: Bool {
        (calendar.dateInterval(of: .month, for: month)?.start ?? month) > firstMonth
    }

    private var canGoForward: Bool {
        !calendar.isDate(month, equalTo: Date(), toGranularity: .month) && month < Date()
    }

    var body: some View {
        let model = AppOpenMonth(month: month, today: Date(), opened: opened, calendar: calendar)
        VStack(spacing: DS.Space.s) {
            HStack(spacing: 0) {
                arrow("chevron.left", enabled: canGoBack, identifier: "calendar_previous", label: "Mese precedente") { move(-1) }
                Text(month, format: .dateTime.month(.abbreviated).year())
                    .font(DS.Typo.rowName).foregroundStyle(DS.heroText)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("calendar_month")
                arrow("chevron.right", enabled: canGoForward, identifier: "calendar_next", label: "Mese successivo") { move(1) }
                Spacer(minLength: DS.Space.s)
                // Tocco: alterna «giorni verdi / giorni del mese» e percentuale.
                Button {
                    haptic(.soft)
                    showsPercent.toggle()
                } label: {
                    Text(showsPercent ? "\(model.percent)%" : "\(model.openedCount)/\(model.days.count)")
                        .font(DS.Typo.rowName.monospacedDigit())
                        .foregroundStyle(DS.heroAccent)
                        .frame(minWidth: 52, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("calendar_counter")
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(0..<model.leadingBlanks, id: \.self) { index in
                    Color.clear.frame(height: 1).id("blank\(index)")
                }
                ForEach(Array(model.days.enumerated()), id: \.element.id) { index, day in
                    RoundedRectangle(cornerRadius: 6)
                        .fill(day.opened ? DS.heroAccent : DS.heroText.opacity(day.isFuture ? 0.05 : 0.13))
                        .overlay {
                            if day.isToday {
                                RoundedRectangle(cornerRadius: 6).strokeBorder(DS.heroText, lineWidth: 1.5)
                            }
                        }
                        .aspectRatio(1, contentMode: .fit)
                        // Si accendono a onda, riga dopo riga; a ogni cambio mese.
                        .popIn(index / 4, rise: 0, scale: 0.5)
                        .id("\(month.timeIntervalSinceReferenceDate)-\(index)")
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("\(model.openedCount)/\(model.days.count)"))
            .accessibilityIdentifier("calendar_grid")
        }
        .onAppear { load() }
    }

    private func load() {
        guard demoModeEnabled else {
            opened = AppOpenLog.days()
            return
        }
        // Demo: un esempio pieno, con qualche giorno saltato (i dati veri non si toccano).
        let today = Date()
        opened = Set((0..<70).compactMap { offset -> String? in
            guard offset % 9 != 4, offset % 13 != 7,
                  let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return AppOpenLog.dayKey(date, calendar: calendar)
        })
    }

    private func move(_ value: Int) {
        haptic(.soft)
        month = calendar.date(byAdding: .month, value: value, to: month) ?? month
    }

    private func arrow(_ symbol: String, enabled: Bool, identifier: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(DS.heroSecondary)
                .frame(width: 32, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }
}
