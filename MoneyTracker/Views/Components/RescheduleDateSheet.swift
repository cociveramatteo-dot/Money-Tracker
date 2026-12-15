import SwiftUI

// MARK: - R-10: Soglia configurabile «Da confermare»

enum OverdueConfirmDelay: String, CaseIterable, Identifiable {
    case nextDay   = "next_day"
    case threeDays = "three_days"
    case oneWeek   = "one_week"
    case endOfMonth = "end_of_month"
    case nextMonth = "next_month"

    static let appStorageKey = "overdueConfirmDelay"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .nextDay:   return NSLocalizedString("overdue_delay_next_day", value: "Il giorno dopo", comment: "Overdue delay: next day at midnight")
        case .threeDays: return NSLocalizedString("overdue_delay_three_days", value: "Dopo 3 giorni", comment: "Overdue delay: after 3 days")
        case .oneWeek:   return NSLocalizedString("overdue_delay_one_week", value: "Dopo 1 settimana", comment: "Overdue delay: after 1 week")
        case .endOfMonth: return NSLocalizedString("overdue_delay_end_of_month", value: "A fine mese", comment: "Overdue delay: on the last day of the month")
        case .nextMonth: return NSLocalizedString("overdue_delay_next_month", value: "Il mese dopo", comment: "Overdue delay: next month")
        }
    }

    static func from(raw: String) -> OverdueConfirmDelay {
        OverdueConfirmDelay(rawValue: raw) ?? .nextDay
    }

    /// Determina se un movimento pianificato in data `transactionDate` deve comparire in
    /// «Da confermare» rispetto al giorno `today` secondo la soglia scelta dall'utente.
    func isOverdue(transactionDate: Date, relativeTo today: Date, calendar: Calendar = .current) -> Bool {
        let txDay = calendar.startOfDay(for: transactionDate)
        let refDay = calendar.startOfDay(for: today)
        switch self {
        case .nextDay:
            guard let threshold = calendar.date(byAdding: .day, value: 1, to: txDay) else { return false }
            return refDay >= threshold
        case .threeDays:
            guard let threshold = calendar.date(byAdding: .day, value: 3, to: txDay) else { return false }
            return refDay >= threshold
        case .oneWeek:
            guard let threshold = calendar.date(byAdding: .day, value: 7, to: txDay) else { return false }
            return refDay >= threshold
        case .endOfMonth:
            // La soglia è l'ultimo giorno locale, con almeno un giorno dopo la spesa.
            guard let month = calendar.dateInterval(of: .month, for: txDay),
                  let lastDay = calendar.date(byAdding: .day, value: -1, to: month.end),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: txDay) else { return false }
            return refDay >= max(calendar.startOfDay(for: lastDay), calendar.startOfDay(for: nextDay))
        case .nextMonth:
            return calendar.compare(transactionDate, to: today, toGranularity: .month) == .orderedAscending
        }
    }

    /// Prima data selezionabile per la riprogrammazione: strettamente dopo la data della spesa
    /// e strettamente dopo oggi (così il movimento riprogrammato resta futuro/pianificato ed esce da «Da confermare»).
    static func minRescheduleDay(for transactionDate: Date, today: Date = Date(), calendar: Calendar = .current) -> Date {
        let txDay = calendar.startOfDay(for: transactionDate)
        let refDay = calendar.startOfDay(for: today)
        let base = max(txDay, refDay)
        return calendar.date(byAdding: .day, value: 1, to: base) ?? base
    }
}

// MARK: - R-10: Calendario personalizzato «Riprogramma»

struct RescheduleDateSheet: View {
    let transactionName: String
    let originalDate: Date
    var today: Date = Date()
    let onSave: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    private let calendar: Calendar = {
        var cal = Calendar.current
        cal.firstWeekday = 2 // Lunedì
        return cal
    }()

    @State private var displayedMonth: Date
    @State private var selectedDay: Date? = nil

    private var minSelectableDay: Date {
        OverdueConfirmDelay.minRescheduleDay(for: originalDate, today: today, calendar: calendar)
    }

    private var isValidSelection: Bool {
        guard let selectedDay else { return false }
        return calendar.startOfDay(for: selectedDay) >= minSelectableDay
    }

    init(
        transactionName: String,
        originalDate: Date,
        today: Date = Date(),
        onSave: @escaping (Date) -> Void
    ) {
        self.transactionName = transactionName
        self.originalDate = originalDate
        self.today = today
        self.onSave = onSave
        var cal = Calendar.current
        cal.firstWeekday = 2
        let minDay = OverdueConfirmDelay.minRescheduleDay(for: originalDate, today: today, calendar: cal)
        let monthStart = cal.dateInterval(of: .month, for: minDay)?.start ?? minDay
        _displayedMonth = State(initialValue: monthStart)
    }

    private var canGoPreviousMonth: Bool {
        guard let prev = calendar.date(byAdding: .month, value: -1, to: displayedMonth),
              let interval = calendar.dateInterval(of: .month, for: prev) else { return false }
        return interval.end > minSelectableDay
    }

    private var selectableYears: [Int] {
        let startYear = calendar.component(.year, from: minSelectableDay)
        return Array(startYear...(startYear + 5))
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...]) + Array(symbols[..<offset])
    }

    private var monthGridDays: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: displayedMonth),
              let range = calendar.range(of: .day, in: .month, for: interval.start) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in range {
            if let d = calendar.date(byAdding: .day, value: day - 1, to: interval.start) {
                cells.append(d)
            }
        }
        return cells
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.l) {
                    Text(transactionName)
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.smoke)
                        .padding(.horizontal, DS.Layout.margin)

                    VStack(spacing: DS.Space.m) {
                        // Barra navigazione mese + picker mese/anno
                        HStack {
                            Button {
                                if let prev = calendar.date(byAdding: .month, value: -1, to: displayedMonth) {
                                    displayedMonth = prev
                                }
                            } label: {
                                Image(systemName: "chevron.left")
                                    .scaledFont(size: 14, weight: .semibold)
                                    .frame(width: 40, height: 40)
                            }
                            .disabled(!canGoPreviousMonth)
                            .foregroundStyle(canGoPreviousMonth ? DS.ink : DS.smoke.opacity(0.35))
                            .accessibilityIdentifier("btn_reschedulePrevMonth")

                            Spacer()

                            Menu {
                                ForEach(selectableYears, id: \.self) { yr in
                                    Menu(String(yr)) {
                                        ForEach(1...12, id: \.self) { mo in
                                            if let candidate = calendar.date(from: DateComponents(year: yr, month: mo, day: 1)),
                                               let interval = calendar.dateInterval(of: .month, for: candidate),
                                               interval.end > minSelectableDay {
                                                Button {
                                                    displayedMonth = candidate
                                                } label: {
                                                    Text(candidate.monthYearFormatted)
                                                }
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(displayedMonth.monthYearFormatted)
                                        .font(DS.Typo.rowName.weight(.semibold))
                                        .foregroundStyle(DS.ink)
                                    Image(systemName: "chevron.down")
                                        .scaledFont(size: 11, weight: .semibold)
                                        .foregroundStyle(DS.smoke)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(DS.fog, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .accessibilityIdentifier("btn_rescheduleMonthYear")

                            Spacer()

                            Button {
                                if let next = calendar.date(byAdding: .month, value: 1, to: displayedMonth) {
                                    displayedMonth = next
                                }
                            } label: {
                                Image(systemName: "chevron.right")
                                    .scaledFont(size: 14, weight: .semibold)
                                    .frame(width: 40, height: 40)
                            }
                            .foregroundStyle(DS.ink)
                            .accessibilityIdentifier("btn_rescheduleNextMonth")
                        }

                        // Giorni della settimana
                        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, sym in
                                Text(sym)
                                    .font(DS.Typo.caption.weight(.semibold))
                                    .foregroundStyle(DS.smoke)
                                    .frame(maxWidth: .infinity)
                            }
                            ForEach(Array(monthGridDays.enumerated()), id: \.offset) { _, maybeDate in
                                if let day = maybeDate {
                                    let dayStart = calendar.startOfDay(for: day)
                                    let enabled = dayStart >= minSelectableDay
                                    let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: dayStart) } ?? false
                                    let dayNum = calendar.component(.day, from: dayStart)
                                    Button {
                                        selectedDay = dayStart
                                    } label: {
                                        Text("\(dayNum)")
                                            .font(DS.Typo.secondary.weight(isSelected ? .bold : .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(isSelected ? DS.onAccent : (enabled ? DS.ink : DS.smoke.opacity(0.3)))
                                            .frame(width: 38, height: 38)
                                            .background {
                                                if isSelected {
                                                    Circle().fill(DS.accent)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!enabled)
                                    .accessibilityIdentifier(enabled ? "reschedule_day_\(dayNum)" : "reschedule_day_disabled_\(dayNum)")
                                } else {
                                    Color.clear.frame(height: 38)
                                }
                            }
                        }
                    }
                    .padding(DS.Space.l)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.divider, lineWidth: 1))
                    .padding(.horizontal, DS.Layout.margin)

                    // Riga di testo sotto il calendario compilata al tocco sul calendario
                    HStack(spacing: DS.Space.s) {
                        Image(systemName: "calendar")
                            .scaledFont(size: 15)
                            .foregroundStyle(isValidSelection ? DS.accent : DS.smoke)
                        if let chosen = selectedDay, isValidSelection {
                            Text(chosen.formatted(date: .long, time: .omitted))
                                .font(DS.Typo.rowName.weight(.medium))
                                .foregroundStyle(DS.ink)
                        } else {
                            Text(NSLocalizedString("reschedule_pick_date_hint", value: "Seleziona una data dal calendario", comment: "Reschedule date placeholder"))
                                .font(DS.Typo.secondary)
                                .foregroundStyle(DS.smoke)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, DS.Space.l)
                    .padding(.vertical, 14)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isValidSelection ? DS.accent : DS.divider, lineWidth: 1))
                    .padding(.horizontal, DS.Layout.margin)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("reschedule_selectedDateText")
                }
                .padding(.top, DS.Space.m)
                .padding(.bottom, DS.Space.xl)
            }
            .background(DS.paper)
            .navigationTitle(NSLocalizedString("Riprogramma", comment: "Reschedule sheet title"))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .scaledFont(size: 14, weight: .semibold)
                            .foregroundStyle(DS.ink)
                    }
                    .accessibilityLabel(Text("Annulla"))
                    .accessibilityIdentifier("btn_rescheduleCancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Salva", comment: "Save")) {
                        guard let chosen = selectedDay, isValidSelection else { return }
                        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: chosen) ?? chosen
                        onSave(noon)
                        dismiss()
                    }
                    .disabled(!isValidSelection)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("btn_rescheduleSave")
                }
            }
        }
    }
}
