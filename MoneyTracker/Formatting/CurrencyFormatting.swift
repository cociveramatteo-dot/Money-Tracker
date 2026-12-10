import Foundation

// MARK: - Currency & date formatting helpers

// Double resta usato solo dal layer di presentazione che lo richiede esplicitamente
// (assi di Swift Charts, che vuole un tipo `Plottable` — Decimal non conforma).
// Ogni importo monetario nei modelli/calcoli è invece `Decimal` (vedi estensione sotto):
// evita i micro-errori di arrotondamento binario tipici di Double sugli importi.
extension Double {

    static var activeCurrencyCode: String {
        UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
    }

    @MainActor static var currencySymbol: String {
        FormatterCache.currencyFormatter().currencySymbol
    }

    @MainActor var currencyFormatted: String {
        let f = FormatterCache.currencyFormatter()
        return f.string(from: NSNumber(value: self)) ?? "\(Double.currencySymbol)\(self)"
    }

    @MainActor var currencyCompact: String {
        guard abs(self) >= 1000 else { return currencyFormatted }
        let sign = self < 0 ? "-" : ""
        return "\(sign)\(Double.currencySymbol)\(Int(abs(self) / 1000))k"
    }
}

extension Decimal {

    static var activeCurrencyCode: String {
        UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR"
    }

    @MainActor static var currencySymbol: String {
        FormatterCache.currencyFormatter().currencySymbol
    }

    @MainActor var currencyFormatted: String {
        let f = FormatterCache.currencyFormatter()
        return f.string(from: self as NSDecimalNumber) ?? "\(Decimal.currencySymbol)\(self)"
    }

    @MainActor var currencyCompact: String {
        guard abs(self) >= 1000 else { return currencyFormatted }
        let sign = self < 0 ? "-" : ""
        let thousands = NSDecimalNumber(decimal: abs(self) / 1000).intValue
        return "\(sign)\(Decimal.currencySymbol)\(thousands)k"
    }

    /// Parsing robusto dell'input utente: accetta sia "," sia "." come separatore
    /// decimale (tastiera italiana vs. inglese), sempre normalizzato a "." prima del
    /// parsing così il risultato non dipende dal locale del dispositivo.
    /// Arrotondato a 2 cifre decimali: i campi di importo (AddTransactionView,
    /// AddTransferView, BudgetView, GoalsView, AccountsView, soglia di saldo in
    /// NotificationManager) sono `TextField` liberi senza limite di cifre dopo la
    /// virgola — senza questo arrotondamento un utente potrebbe digitare "10.999" e
    /// salvarlo esatto in `Transaction.amount`, mentre ogni punto della UI che mostra
    /// l'importo (currencyFormatted, fixedFractionString) arrotonda a 2 cifre: il
    /// totale calcolato da AccountBalanceCache userebbe il valore a 3 cifre non visibile
    /// da nessuna parte, disallineando saldo mostrato e somma delle righe mostrate.
    static func parseAmount(_ raw: String) -> Decimal? {
        let normalized = raw.replacingOccurrences(of: ",", with: ".")
        // Decimal(string:) accepts numeric prefixes; require the entire input.
        let numericRange = normalized.range(of: #"^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$"#,
                                            options: .regularExpression)
        guard numericRange == normalized.startIndex..<normalized.endIndex,
              let value = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        var rounded = Decimal()
        var source = value
        NSDecimalRound(&rounded, &source, 2, .plain)
        return rounded
    }

    /// Converte un Double proveniente da una sorgente esterna che non garantisce
    /// precisione decimale (es. il parametro `Double` richiesto da AppIntents/Siri) in
    /// un Decimal esatto a 2 cifre. `Decimal(_ value: Double)` erediterebbe il rumore
    /// binario del Double (es. 19.99 non è rappresentabile esattamente in base 2);
    /// passando da una stringa formattata a 2 decimali (arrotondamento corretto
    /// garantito da `%.2f`) il risultato è invece l'esatto valore in centesimi.
    init(roundedFromDouble value: Double) {
        // Stessa regola di `parseAmount` (da 5 in su): si parte dalla rappresentazione più corta del Double
        // (2.675 → "2.675", non 2.67499999…) e si arrotonda con `.plain`. `%.2f` arrotondava al pari (0,125 → 0,12).
        let posix = Locale(identifier: "en_US_POSIX")
        var exact = Decimal(string: "\(value)", locale: posix) ?? Decimal(string: String(format: "%.6f", value), locale: posix) ?? 0
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 2, .plain)
        self = rounded
    }

    /// Conversione esplicita a Double, isolata ai punti che la richiedono davvero
    /// (es. Swift Charts). Da non usare per nuovi calcoli finanziari.
    var asDouble: Double { NSDecimalNumber(decimal: self).doubleValue }

    /// Rappresentazione senza zeri decimali superflui per precompilare campi di editing
    /// (es. "50" invece di "50.00", ma "12.5" se il valore ha davvero dei decimali).
    /// Sempre con "." come separatore, coerente con `parseAmount` che si aspetta lo stesso.
    var editableString: String {
        let whole = NSDecimalNumber(decimal: self).intValue
        if Decimal(whole) == self { return String(whole) }
        let f = NumberFormatter()
        f.numberStyle           = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        f.usesGroupingSeparator = false
        f.decimalSeparator      = "."
        return f.string(from: self as NSDecimalNumber) ?? "\(self)"
    }

    /// Rappresentazione a 2 decimali fissi, "." come separatore, nessun raggruppamento —
    /// per export machine-readable (CSV) dove serve un formato stabile indipendente dal
    /// locale, non quello di visualizzazione (`currencyFormatted`).
    var fixedFractionString: String {
        let f = NumberFormatter()
        // S-71s4: cifre ASCII anche con lingua/regione che usa altre cifre (es. arabo, hindi), e
        // arrotondamento a metà lontano da zero come `parseAmount` e l'export Android (HALF_UP).
        f.locale                = Locale(identifier: "en_US_POSIX")
        f.roundingMode          = .halfUp
        f.numberStyle           = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.usesGroupingSeparator = false
        f.decimalSeparator      = "."
        return f.string(from: self as NSDecimalNumber) ?? "\(self)"
    }
}

extension Date {
    @MainActor var monthYearFormatted: String {
        FormatterCache.monthYear.string(from: self).capitalized
    }
    @MainActor var dayMonthFormatted: String {
        if Calendar.current.isDateInToday(self) { return String(localized: "Oggi") }
        if Calendar.current.isDateInYesterday(self) { return String(localized: "Ieri") }
        return FormatterCache.dayMonth.string(from: self)
    }
    // nonisolated: funzioni pure su Calendar.current, usate anche da contesti
    // non-main-actor (calcoli ricorrenze/Sync) — non devono ereditare il default @MainActor del progetto.
    nonisolated var startOfMonth: Date {
        Calendar.current.dateInterval(of: .month, for: self)?.start ?? self
    }
    nonisolated var endOfMonth: Date {
        Calendar.current.dateInterval(of: .month, for: self)?.end ?? self
    }
    nonisolated func isSameMonth(as other: Date) -> Bool {
        Calendar.current.isDate(self, equalTo: other, toGranularity: .month)
    }
    nonisolated func isSameWeek(as other: Date) -> Bool {
        Calendar.current.isDate(self, equalTo: other, toGranularity: .weekOfYear)
    }
    nonisolated func isSameYear(as other: Date) -> Bool {
        Calendar.current.isDate(self, equalTo: other, toGranularity: .year)
    }
}

/// Percentuali intere con la stessa regola dei soldi: da 5 in su (`%.0f` arrotonda al pari: 12,5 → 12).
enum PercentFormatting {
    /// `fraction` è una frazione (0,125 = 12,5%).
    static func whole(_ fraction: Double) -> String {
        guard fraction.isFinite else { return "0%" }
        let value = (fraction * 100).rounded(.toNearestOrAwayFromZero)
        return "\(Int(value))%"
    }
}
