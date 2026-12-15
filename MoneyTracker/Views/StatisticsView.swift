import SwiftUI
import SwiftData
import Charts

struct StatisticsView: View {
    @Query(sort: [SortDescriptor(\Transaction.date, order: .reverse), SortDescriptor(\Transaction.createdAt, order: .reverse)]) private var transactions: [Transaction]
    @Query private var splits: [Split]
    @Query private var splitPayments: [SplitPayment]
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("currencyCode") private var currencyCode: String = "EUR"
    @AppStorage("hideBalance") private var hideBalance: Bool = false
    @State private var selectedMonth = Date()
    @State private var trendMonths: Int = 6   // toggle 6 / 12
    /// 0→1: le barre del grafico si disegnano dal basso quando entri nella scheda o cambi 6/12 mesi.
    /// Quanti mesi del grafico sono già saliti: crescono uno dopo l'altro.
    @State private var risenMonths = 0
    /// Cambio mese: il contenuto arriva dal lato del tempo verso cui ti muovi.
    @State private var monthSlide: CGFloat = 0
    @State private var chartIntro: Task<Void, Never>?
    /// Mese sotto il dito (tieni premuto e scorri sul grafico).
    @State private var scrubbedMonth: String?
    /// Torna `false` anche quando il sistema annulla il gesto, caso in cui `onEnded` non arriva.
    @GestureState private var scrubbing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var splitIndexCache = SplitIndexCache()

    // MonthStat resta in Double: alimenta Swift Charts (BarMark/LineMark), che richiede
    // un tipo Plottable — Decimal non conforma. La somma avviene comunque in Decimal,
    // convertita a Double solo alla fine (asDouble), non nei modelli.
    private func monthlyTrend(byMonth: [Date: [Transaction]], splitIndex: SplitIndex) -> [MonthStat] {
        SplitConsumers.monthlyTrendDecimals(
            byMonth: byMonth,
            selectedMonth: selectedMonth,
            monthsCount: trendMonths,
            splitIndex: splitIndex
        ).map { point in
            MonthStat(
                label: point.date.shortMonthFormatted,
                expenses: point.expenses.asDouble,
                income: point.income.asDouble,
                date: point.date
            )
        }
    }

    private func prevMonthSpent(byMonth: [Date: [Transaction]], splitIndex: SplitIndex) -> Decimal {
        SplitConsumers.prevMonthSpent(
            byMonth: byMonth,
            selectedMonth: selectedMonth,
            splitIndex: splitIndex
        )
    }

    // MARK: - Cached byMonth dictionary (PERF-02)
    // transactionsByMonth is O(n) over all transactions; rebuild only when the query changes.
    @State private var cachedByMonth: [Date: [Transaction]] = [:]

    private func rebuildByMonth() {
        let cal = Calendar.current
        var dict: [Date: [Transaction]] = [:]
        // !isTransfer: alimenta trend, confronto anno su anno e medie mensili —
        // gli stessi motivi di monthPartitioned sopra.
        for t in transactions where t.isDone && !t.isTransfer {
            let key = cal.dateInterval(of: .month, for: t.date)?.start ?? t.date
            dict[key, default: []].append(t)
        }
        cachedByMonth = dict
    }

    // MARK: - PDF Report

    @State private var pdfURL: URL?          = nil
    @State private var isGeneratingPDF: Bool  = false
    @State private var showShareSheet: Bool   = false
    @State private var showSettings: Bool     = false
    @State private var showHabits: Bool       = false

    private func generatePDF() {
        guard !isGeneratingPDF else { return }
        isGeneratingPDF = true

        // Estrae i dati necessari come Sendable value types sul main thread,
        // così il Task.detached non tocca mai tipi @MainActor (Transaction/@Model).
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        let monthDone = transactions
            .filter { $0.isDone && $0.date.isSameMonth(as: selectedMonth) }
            .sortedForDisplay()
        // S-80o: con zero split `countedAmount` resta nil e il report è identico a prima.
        let hasSplits = splitIndex != .empty
        let snapshots = monthDone.map { PDFTxSnapshot(
                name:       $0.name,
                amount:     $0.amount,
                date:       $0.date,
                isIncome:   $0.transactionType == .entrata,
                isDone:     $0.isDone,
                isTransfer: $0.isTransfer,
                category:   $0.category,
                countedAmount: hasSplits && (splitIndex.isSplitExpense($0) || splitIndex.isReimbursement($0))
                    ? splitIndex.statsAmount(of: $0) : nil
            ) }
        let openCredit = hasSplits
            ? SplitExport.openCredit(expenseIds: monthDone.map(\.id), index: splitIndex)
            : 0
        let prevSpent = prevMonthSpent(byMonth: cachedByMonth, splitIndex: splitIndex)
        let month     = selectedMonth

        Task.detached(priority: .userInitiated) {
            let url = await PDFReportGenerator.generate(
                month: month,
                transactions: snapshots,
                prevMonthSpent: prevSpent,
                openCredit: openCredit
            )
            await MainActor.run {
                pdfURL = url
                isGeneratingPDF = false
            }
        }
    }

    // MARK: - Body

    private func playChartIntro() {
        chartIntro?.cancel()
        guard !reduceMotion, !Motion.isOff else { risenMonths = .max; return }
        risenMonths = 0
        // Prima il grafico va in pagina a barre basse, poi salgono una dopo l'altra: animando subito,
        // alla prima apertura Swift Charts animava anche l'inserimento e le barre entravano da sinistra.
        let step = max(12, 240 / max(trendMonths, 1))
        chartIntro = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            for month in 1...trendMonths {
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.45)) { risenMonths = month }
                try? await Task.sleep(for: .milliseconds(step))
            }
            risenMonths = .max
        }
    }

    var body: some View {
        // PERF-03 / caso 52: SplitIndex in cache a impronta e singola scansione del mese.
        let splitIndex = splitIndexCache.index(
            splits: splits,
            payments: splitPayments,
            transactions: transactions,
            currencyCode: currencyCode
        )
        let summary       = SplitConsumers.monthStatistics(transactions: transactions, month: selectedMonth, splitIndex: splitIndex)
        let monthIncome   = summary.income
        let monthSpent    = summary.expenses
        // «Rettifica saldo» non è una spesa: resta nei totali, ma non compare in «Per categoria» né nelle sue percentuali.
        let byMonth       = cachedByMonth           // O(1) — dict already built in rebuildByMonth()
        let trend         = monthlyTrend(byMonth: byMonth, splitIndex: splitIndex)
        // «Per categoria» segue il mese scelto sul grafico.
        let picked        = trend.first { $0.label == scrubbedMonth }
        let shownSummary  = picked.map { SplitConsumers.monthStatistics(transactions: transactions, month: $0.date, splitIndex: splitIndex) } ?? summary
        let categoryData  = Self.visibleCategories(shownSummary.categories.map { CategoryStat(name: $0.name, icon: $0.icon, amount: $0.amount) })
        let categoriesTotal = categoryData.reduce(Decimal.zero) { $0 + $1.amount }
        return NavigationStack {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {

                let headerStack = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s))
                    : AnyLayout(HStackLayout())
                headerStack {
                    Text("Statistiche")
                        .font(DS.Typo.screenTitle)
                        .tracking(DS.Typo.screenTitleTracking)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                    HStack(spacing: 0) {
                    GuideHelpButton(map: .statistics, identifier: "btn_statisticsMapHelp")
                    Button { haptic(.soft); generatePDF() } label: {
                        HStack(spacing: 6) {
                            if isGeneratingPDF { ProgressView() }
                            else { Image(systemName: "square.and.arrow.down") }
                            Text("PDF").lineLimit(1).fixedSize()
                        }
                        .font(DS.Typo.secondary).foregroundStyle(DS.ink)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.fog))
                    }
                    .disabled(isGeneratingPDF)
                    .accessibilityIdentifier("statistics_pdf")
                    .guideAnchor(.statisticsPdfButton, cornerRadius: 12, padding: 5)
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape").dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 44, height: 44)
                    }.accessibilityLabel("Impostazioni")
                    }
                }
                .foregroundStyle(DS.ink).padding(.horizontal, DS.Layout.margin)

                MonthBar(month: $selectedMonth)
                    .frame(minHeight: 44)
                    .padding(.horizontal, DS.Layout.margin)
                    .guideAnchor(.statisticsMonthBar, cornerRadius: 12, padding: 2)

                let summaryLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: DS.Space.s))
                    : AnyLayout(HStackLayout(spacing: DS.Space.s))
                summaryLayout {
                    summaryTile("Uscite", amount: monthSpent, color: DS.ink)
                    summaryTile("Entrate", amount: monthIncome, color: DS.accent)
                    summaryTile("Netto", amount: monthIncome - monthSpent, color: DS.heroAccent, hero: true)
                }
                .padding(.horizontal, 16)
                .offset(x: monthSlide * 34).opacity(1 - abs(monthSlide) * 0.8)

                VStack(alignment: .leading, spacing: 10) {
                    let headerLayout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s))
                        : AnyLayout(HStackLayout(spacing: DS.Space.s))
                    headerLayout {
                        Text("Andamento")
                            .font(DS.Typo.rowName)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 3) {
                            ForEach([6, 12], id: \.self) { n in
                                Button { trendMonths = n } label: {
                                    Text(String.localizedStringWithFormat(
                                        NSLocalizedString("statistics_range_months", comment: "Compact trend range"), n
                                    ))
                                        .font(DS.Typo.caption)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .foregroundStyle(trendMonths == n ? DS.ink : DS.smoke)
                                        .padding(.horizontal, DS.Space.xs)
                                        .frame(minWidth: 44, minHeight: 44)
                                        .background(trendMonths == n ? DS.surface : DS.divider,
                                                    in: RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("statistics_range_\(n)")
                                .accessibilityAddTraits(trendMonths == n ? [.isSelected] : [])
                            }
                        }.padding(3).background(DS.divider, in: RoundedRectangle(cornerRadius: 10))
                        .guideAnchor(.statisticsRangeToggle, cornerRadius: 10, padding: 3)
                    }
                    HStack(spacing: 14) {
                        if let stat = trend.first(where: { $0.label == scrubbedMonth }) {
                            Text(stat.date.monthYearFormatted).font(DS.Typo.caption.weight(.semibold)).foregroundStyle(DS.ink)
                            Spacer(minLength: 0)
                            Text("−\(money(Decimal(stat.expenses)))").font(DS.Typo.caption.weight(.semibold)).monospacedDigit().foregroundStyle(DS.ink)
                            Text("+\(money(Decimal(stat.income)))").font(DS.Typo.caption.weight(.semibold)).monospacedDigit().foregroundStyle(DS.accent)
                        } else {
                            legendItem(color: DS.ink, label: "Uscite")
                            legendItem(color: DS.heroAccent, label: "Entrate")
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    if trend.allSatisfy({ $0.expenses == 0 && $0.income == 0 }) {
                        Text("Nessun dato disponibile.").font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                    } else {
                        Chart {
                            ForEach(Array(trend.enumerated()), id: \.element.id) { index, stat in
                                let up: Double = index < risenMonths ? 1 : 0
                                BarMark(x: .value("Mese", stat.label), y: .value("Importo", stat.expenses * up), width: .ratio(0.65))
                                    .foregroundStyle(DS.ink)
                                    .position(by: .value("Tipo", "Uscite")).cornerRadius(4)
                                    .opacity(scrubbedMonth == nil || scrubbedMonth == stat.label ? 1 : 0.3)
                                BarMark(x: .value("Mese", stat.label), y: .value("Importo", stat.income * up), width: .ratio(0.65))
                                    .foregroundStyle(DS.heroAccent)
                                    .position(by: .value("Tipo", "Entrate")).cornerRadius(4)
                                    .opacity(scrubbedMonth == nil || scrubbedMonth == stat.label ? 1 : 0.3)
                            }
                        }
                        .frame(height: 130)
                        .chartOverlay { proxy in
                            GeometryReader { geometry in
                                Color.clear.contentShape(Rectangle())
                                    // Basta un tocco; sullo stesso mese si torna a quello corrente.
                                    .onTapGesture { location in
                                        guard let frame = proxy.plotFrame else { return }
                                        tapMonth(at: location.x - geometry[frame].minX, proxy: proxy)
                                    }
                                    .simultaneousGesture(
                                        DragGesture(minimumDistance: 10)
                                            .updating($scrubbing) { drag, active, _ in
                                                if abs(drag.translation.width) > abs(drag.translation.height) { active = true }
                                            }
                                            .onChanged { drag in
                                                guard scrubbing || abs(drag.translation.width) > abs(drag.translation.height),
                                                      let frame = proxy.plotFrame else { return }
                                                scrub(at: drag.location.x - geometry[frame].minX, proxy: proxy)
                                            }
                                    )
                                    .gesture(
                                        LongPressGesture(minimumDuration: 0.25)
                                            .sequenced(before: DragGesture(minimumDistance: 0))
                                            .updating($scrubbing) { _, active, _ in active = true }
                                            .onChanged { value in
                                                guard case .second(true, let drag?) = value,
                                                      let frame = proxy.plotFrame else { return }
                                                scrub(at: drag.location.x - geometry[frame].minX, proxy: proxy)
                                            }
                                    )
                            }
                            // Il mese scelto si lascia toccando un punto qualsiasi fuori dal grafico.
                            .onTapOutside(isActive: scrubbedMonth != nil) {
                                withAnimation(reduceMotion ? nil : Motion.move) { scrubbedMonth = nil }
                            }
                        }
                        // Dominio fisso: le barre crescono dal basso senza che la scala cambi mentre si disegnano.
                        .chartYScale(domain: 0...max(trend.flatMap { [$0.expenses, $0.income] }.max() ?? 1, 1))
                        .chartYAxis(.hidden)
                        .chartXAxis {
                            AxisMarks { value in
                                AxisValueLabel {
                                    if let label = value.as(String.self) {
                                        Text(trendMonths == 12 ? String(label.prefix(1)) : label).font(DS.Typo.tabLabel)
                                            .fontWeight(label == trend.last?.label ? .bold : .regular)
                                            .foregroundStyle(DS.smoke)
                                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                    }
                                }
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(trendAccessibilitySummary(trend))
                    }
                }
                .padding(16).background(DS.surface, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 16).padding(.top, 10)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Per categoria").font(DS.Typo.rowName)
                            .accessibilityIdentifier("statistics_categories_title")
                        if let picked {
                            Spacer()
                            Text(picked.date.monthYearFormatted).font(DS.Typo.caption).foregroundStyle(DS.smoke)
                                .accessibilityIdentifier("statistics_categories_month")
                        }
                    }
                    .padding(.bottom, 4)
                    if categoryData.isEmpty {
                        Text("Nessuna uscita questo mese.").font(DS.Typo.secondary).foregroundStyle(DS.smoke)
                    }
                    ForEach(Array(categoryData.enumerated()), id: \.element.id) { index, cat in
                        VStack(alignment: .leading, spacing: 5) {
                            categoryRowHeader(cat, monthSpent: categoriesTotal)
                            GeometryReader { geo in
                                Capsule().fill(DS.divider)
                                Filling(value: (categoryData.first?.amount ?? 0) > 0
                                        ? (cat.amount / categoryData[0].amount).asDouble : 0,
                                        delay: Double(min(index, 8)) * Motion.stagger) { shown in
                                    Capsule().fill(CategoryTint.tint(for: cat.name).foreground)
                                        .frame(width: geo.size.width * shown)
                                }
                            }.frame(height: 6)
                        }.padding(.vertical, 5)
                    }
                }
                .foregroundStyle(DS.ink).padding(16)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 16).padding(.top, 10)
                .offset(x: monthSlide * 34).opacity(1 - abs(monthSlide) * 0.8)

                let hasDetectedHabits = !SplitConsumers.habits(from: transactions, splitIndex: splitIndex).isEmpty
                GuideInlineTipSlot(id: .t10Habits, condition: hasDetectedHabits)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                Button {
                    GuideStore.shared.tips.recordAction(.openedHabits)
                    showHabits = true
                } label: {
                    HStack(spacing: DS.Space.m) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .scaledFont(size: 16)
                            .foregroundStyle(DS.ink)
                            .accessibilityHidden(true)
                        Text("Abitudini")
                            .font(DS.Typo.rowName)
                            .foregroundStyle(DS.ink)
                        Spacer(minLength: DS.Space.s)
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 13, weight: .semibold)
                            .foregroundStyle(DS.smoke)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(DS.fog))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .accessibilityIdentifier("btn_openHabits")

                Spacer(minLength: 100)
            }
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .trailRefresh { await SyncService.shared.manualRefresh(context: context) }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onChange(of: GuideStore.shared.requestedPushHabits) { _, shouldPush in
            guard shouldPush else { return }
            GuideStore.shared.requestedPushHabits = false
            showHabits = true
        }
        .onChange(of: GuideStore.shared.requestedDismissSheetsToken) { _, _ in
            showSettings = false
            if GuideStore.shared.currentStep?.pushesHabits != true {
                showHabits = false
            }
        }
        .sheet(isPresented: $showShareSheet, onDismiss: { pdfURL = nil }) {
            if let url = pdfURL { ShareSheet(items: [url]) }
        }
        .themedNavBar()
        .onChange(of: pdfURL) { _, url in if url != nil { showShareSheet = true } }
        .onChange(of: selectedMonth) { old, new in
            pdfURL = nil
            scrubbedMonth = nil
            guard !reduceMotion, !Motion.isOff else { return }
            monthSlide = new > old ? 1 : -1
            withAnimation(Motion.move) { monthSlide = 0 }
        }
        // PERF-02: rebuild the byMonth dictionary only when the transaction list changes
        .onAppear {
            rebuildByMonth()
            playChartIntro()
        }
        .onChange(of: trendMonths) { _, _ in
            scrubbedMonth = nil
            playChartIntro()
        }
        .onChange(of: transactions) { _, _ in rebuildByMonth() }
        .navigationDestination(isPresented: $showHabits) { HabitsView() }
        } // NavigationStack
    }

    private func summaryTile(_ title: LocalizedStringKey, amount: Decimal, color: Color, hero: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(DS.Typo.caption).foregroundStyle(hero ? DS.heroSecondary : DS.smoke)
            Text(money(amount)).font(DS.Typo.rowAmount).foregroundStyle(color).rollingNumber(amount)
                .lineLimit(1).minimumScaleFactor(0.65).monospacedDigit()
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(hero ? DS.hero : DS.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Helper

    // Swift Charts non espone di suo alcuna informazione a VoiceOver: senza questa
    // label il grafico a barre risulterebbe muto per un utente non vedente.
    @MainActor
    private func trendAccessibilitySummary(_ trend: [MonthStat]) -> String {
        let format = NSLocalizedString("statistiche_riepilogo_mese", comment: "VoiceOver trend summary for one month")
        return trend.map { stat in
            // MonthStat è in Double (Swift Charts): oscurato con lo stesso segno delle altre cifre (S-86).
            let income = hideBalance ? money(0) : stat.income.currencyFormatted
            let expenses = hideBalance ? money(0) : stat.expenses.currencyFormatted
            return String(format: format, stat.label, income, expenses)
        }.joined(separator: ". ")
    }

    /// «Oscura importi» vale anche per le statistiche, come in Home e Movimenti (S-86).
    private func money(_ value: Decimal) -> String { value.currencyFormatted(hidden: hideBalance) }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: DS.Space.xs) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 12, height: 8)
            Text(LocalizedStringKey(label))
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
        }
    }

    static let adjustmentCategoryName = "Rettifica saldo"

    /// Categorie mostrate in «Per categoria»: senza la rettifica del saldo.
    static func visibleCategories(_ all: [CategoryStat]) -> [CategoryStat] {
        all.filter { $0.name != adjustmentCategoryName }
    }

    /// Il valore segue il dito, con un tocco leggero a ogni mese.
    private func scrub(at x: CGFloat, proxy: ChartProxy) {
        guard let label: String = proxy.value(atX: x), label != scrubbedMonth else { return }
        haptic(.soft)
        withAnimation(reduceMotion ? nil : Motion.move) { scrubbedMonth = label }
    }

    private func tapMonth(at x: CGFloat, proxy: ChartProxy) {
        guard let label: String = proxy.value(atX: x) else { return }
        haptic(.soft)
        withAnimation(reduceMotion ? nil : Motion.move) { scrubbedMonth = label == scrubbedMonth ? nil : label }
    }

    @ViewBuilder
    private func categoryRowHeader(_ cat: CategoryStat, monthSpent: Decimal) -> some View {
        let percentText = monthSpent > 0 ? PercentFormatting.whole((cat.amount / monthSpent).asDouble) : "0%"
        let stacked = VStack(alignment: .leading, spacing: 2) {
            DS.categoryText(cat.name)
                .font(DS.Typo.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(percentText)
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                    .lineLimit(1)
                Spacer(minLength: 4)
                CountingMoney(value: cat.amount, money: money)
                    .font(DS.Typo.rowAmount)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        if dynamicTypeSize.isAccessibilitySize {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    DS.categoryText(cat.name)
                        .font(DS.Typo.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 4)
                    Text(percentText)
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    CountingMoney(value: cat.amount, money: money)
                        .font(DS.Typo.rowAmount)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                stacked
            }
        }
    }
}

// MARK: - Data models for Charts

struct CategoryStat: Identifiable {
    var id: String { name }   // stabile: i nomi categoria sono unici nel dataset
    let name: String
    let icon: String
    let amount: Decimal
}

struct MonthStat: Identifiable {
    var id: Date { date }            // label abbreviato ("Gen") si ripete tra anni diversi
    let label: String
    let expenses: Double
    let income: Double
    let date: Date
}

// MARK: - Date extension for chart labels

extension Date {
    @MainActor var shortMonthFormatted: String {
        String(FormatterCache.shortMonth.string(from: self).prefix(3).capitalized)
    }
}

// MARK: - ShareSheet (UIActivityViewController wrapper)
//
// Permette di presentare il foglio di condivisione nativo via .sheet —
// il foglio appare automaticamente appena il PDF è pronto (un solo tap).

import UIKit

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
