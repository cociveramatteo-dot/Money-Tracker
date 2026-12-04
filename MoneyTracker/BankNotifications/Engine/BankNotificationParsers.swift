import CryptoKit
import Foundation

nonisolated enum BankTextNormalizer {
    static let maxLength = 2_000

    static func normalizeWorkingText(title: String, subtitle: String, body: String) -> String {
        let joined = [title, subtitle, body].filter { !$0.isEmpty }.joined(separator: "\n")
        let truncated = joined.count > maxLength ? String(joined.prefix(maxLength)) : joined
        var out = String()
        out.reserveCapacity(truncated.count)
        var lastWasSpace = false

        for scalar in truncated.unicodeScalars {
            let v = scalar.value
            if v == 0x0D { continue } // \r
            if v == 0x0A { // \n
                if lastWasSpace && out.last == " " { out.removeLast() }
                out.append("\n")
                lastWasSpace = false
                continue
            }
            if (v >= 0x200B && v <= 0x200F) || v == 0x2060 || v == 0xFEFF { continue }
            if v < 0x20 && v != 0x09 { continue }
            if v == 0x00A0 || v == 0x202F || v == 0x2009 || v == 0x09 || v == 0x20 {
                if !lastWasSpace {
                    out.append(" ")
                    lastWasSpace = true
                }
            } else {
                out.unicodeScalars.append(scalar)
                lastWasSpace = false
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func foldForMatch(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
    }

    static func maskForTeach(_ text: String) -> String {
        var masked = text
        if let ibanRx = try? NSRegularExpression(pattern: "\\b[A-Z]{2}\\d{2}[A-Z0-9]{10,30}\\b") {
            masked = ibanRx.stringByReplacingMatches(in: masked, range: NSRange(masked.startIndex..., in: masked), withTemplate: "[IBAN]")
        }
        if let digRx = try? NSRegularExpression(pattern: "\\d{6,}") {
            masked = digRx.stringByReplacingMatches(in: masked, range: NSRange(masked.startIndex..., in: masked), withTemplate: "••••")
        }
        return String(masked.prefix(400))
    }
}

nonisolated enum BankNoiseFilter {
    private static let codeKeywords = [
        "codice di sicurezza", "codice di verifica", "codice dispositivo",
        "3d secure", "securecode", "one-time", "passcode", "password",
        "codice", "otp", "pin", "3ds", "verification code", "security code"
    ]

    private static let approvalOrLoginKeywords = [
        "autorizza l'operazione", "conferma l'operazione", "approva",
        "tocca per verificare", "tap to verify", "conferma il pagamento",
        "nuovo dispositivo", "operazione sospetta", "paga con postepay",
        "nuovo accesso", "accesso al tuo conto", "login"
    ]

    private static let declinedKeywords = [
        "rifiutat", "negat", "non autorizzat", "declined",
        "non andat", "fallit", "annullat"
    ]

    private static let refundKeywords = ["storno", "rimborso", "rimborsat", "refund", "reversal", "riaccredit"]

    private static let reminderOrPromoKeywords = [
        "promemoria", "ti ricordiamo", "verra addebitat", "sara addebitat",
        "in scadenza", "scade", "riepilogo", "estratto conto disponibile",
        "iocontrollo", "offerta", "promo", "scopri", "pagopa"
    ]

    static let movementKeywords = [
        "ricevuto un bonifico", "bonifico ricevuto", "bonifico in entrata",
        "accredito", "accreditat", "a tuo favore", "received", "credited", "money in",
        "stipendio", "pensione", "hai ricevuto", "ti ha inviato", "ricarica ricevuta", "sent you",
        "storno", "rimborso", "rimborsat", "refund", "reversal", "riaccredit",
        "ordine di bonifico", "bonifico disposto", "disposto", "bonifico inviato",
        "hai inviato", "you sent", "transfer sent", "bonifico",
        "prelievo", "prelevat", "atm", "bancomat", "withdrawal", "cash withdrawal",
        "addebito diretto", "sdd", "domiciliazione", "direct debit",
        "pagamento", "pagato", "acquisto", "autorizzat", "utilizzo carta",
        "speso", "spesa di", "addebit", "you spent", "you paid",
        "payment", "purchase", "card transaction", "movimento", "importo"
    ]

    private static let isolatedCodeRegex = try! NSRegularExpression(
        pattern: "(?<![0-9€$£.,])\\b\\d{4,8}\\b(?![.,]\\d|\\s?(?:€|eur|euro|\\$|usd|£|gbp|chf))"
    )
    private static let verifyWordRegex = try! NSRegularExpression(pattern: "\\bverify\\b")

    static func containsAuthenticationCode(_ foldedText: String) -> Bool {
        let securityText = foldedText.replacingOccurrences(
            of: #"\bcodice (?:dell['’])?operazione\b"#, with: "", options: .regularExpression
        )
        return codeKeywords.contains(where: { securityText.contains($0) }) &&
            isolatedCodeRegex.firstMatch(in: foldedText, range: NSRange(foldedText.startIndex..., in: foldedText)) != nil
    }

    static func shouldDrop(foldedText: String) -> Bool {
        if foldedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        let fullRange = NSRange(foldedText.startIndex..., in: foldedText)

        if containsAuthenticationCode(foldedText) { return true }
        if approvalOrLoginKeywords.contains(where: { foldedText.contains($0) }) {
            return true
        }
        if foldedText.contains("richiesta di autorizzazione"),
           (foldedText.contains("conferma") || foldedText.contains("approva") || foldedText.contains("tocca")) {
            return true
        }
        if verifyWordRegex.firstMatch(in: foldedText, range: fullRange) != nil && !foldedText.contains("verified") {
            return true
        }
        if declinedKeywords.contains(where: { foldedText.contains($0) }),
           !refundKeywords.contains(where: { foldedText.contains($0) }) {
            return true
        }
        if reminderOrPromoKeywords.contains(where: { foldedText.contains($0) }) {
            return true
        }
        if foldedText.contains("cashback"), !movementKeywords.contains(where: { foldedText.contains($0) }) {
            return true
        }

        let hasAsciiDigit = foldedText.unicodeScalars.contains { $0.value >= 0x30 && $0.value <= 0x39 }
        let hasMovementWord = movementKeywords.contains(where: { foldedText.contains($0) })
        if !hasAsciiDigit && !hasMovementWord { return true }
        return false
    }
}

nonisolated enum BankAmountExtractionResult: Equatable, Sendable {
    case found(BankParsedAmount)
    case none
    case ambiguous
    case invalidValue
}

/// Estrazione importi rigorosamente con `Decimal` (mai `Double`, §7.2).
nonisolated enum BankAmountParser {
    private static let maxAmount = Decimal(string: "1000000000.00")!
    private static let isoCurrencies: Set<String> = [
        "EUR", "USD", "GBP", "CHF", "JPY", "KRW", "CAD", "AUD", "PLN",
        "SEK", "NOK", "DKK", "CZK", "HUF", "RON", "BRL", "MXN", "INR", "CNY"
    ]
    private static let excludedPrecedingWords = [
        "saldo", "disponibil", "residuo", "plafond", "limite", "soglia",
        "balance", "available", "cashback", "commissione", "massimale"
    ]

    private static let numPattern = "[+\\-\\u2212]?[ \t]*(?:[0-9]{1,3}(?:[ \t'’][0-9]{3})+|[0-9]+)(?:[.,][0-9]+)*"
    private static let prefixRegex = try! NSRegularExpression(
        pattern: "(?<![A-Za-z0-9.,])(US\\$|Fr\\.|€|\\$|£|EUR|USD|GBP|CHF|JPY|KRW|CAD|AUD|PLN|SEK|NOK|DKK|CZK|HUF|RON|BRL|MXN|INR|CNY)[ \t]*(\(numPattern))(?![0-9A-Za-z.,])"
    )
    private static let suffixRegex = try! NSRegularExpression(
        pattern: "(?<![A-Za-z0-9.,])(\(numPattern))[ \t]*(€|\\$|£|EUR|euro|EURO|USD|GBP|CHF|Fr\\.|JPY|KRW|CAD|AUD|PLN|SEK|NOK|DKK|CZK|HUF|RON|BRL|MXN|INR|CNY)(?![0-9A-Za-z])"
    )

    private struct RawCandidate {
        let startOffset: Int
        let endOffset: Int
        let rawNumber: String
        let currencyCode: String
    }

    private static func mapCurrency(_ raw: String) -> String? {
        switch raw {
        case "€", "EUR", "euro", "EURO": return "EUR"
        case "$", "US$", "USD": return "USD"
        case "£", "GBP": return "GBP"
        case "CHF", "Fr.": return "CHF"
        default:
            let up = raw.uppercased()
            return isoCurrencies.contains(up) ? up : nil
        }
    }

    static func extract(normalizedText: String, afterAnchor: String? = nil) -> BankAmountExtractionResult {
        let searchText: String
        if let anchor = afterAnchor, !anchor.isEmpty {
            let folded = BankTextNormalizer.foldForMatch(normalizedText)
            let foldedAnchor = BankTextNormalizer.foldForMatch(anchor)
            if let range = folded.range(of: foldedAnchor) {
                let offset = folded.distance(from: folded.startIndex, to: range.upperBound)
                if offset < normalizedText.count {
                    let idx = normalizedText.index(normalizedText.startIndex, offsetBy: offset)
                    searchText = String(normalizedText[idx...])
                } else {
                    searchText = normalizedText
                }
            } else {
                searchText = normalizedText
            }
        } else {
            searchText = normalizedText
        }

        let ns = searchText as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        var rawCandidates: [RawCandidate] = []

        for m in prefixRegex.matches(in: searchText, range: fullRange) {
            let curRaw = ns.substring(with: m.range(at: 1))
            guard let cur = mapCurrency(curRaw) else { continue }
            rawCandidates.append(RawCandidate(
                startOffset: m.range.location,
                endOffset: m.range.location + m.range.length,
                rawNumber: ns.substring(with: m.range(at: 2)),
                currencyCode: cur
            ))
        }
        for m in suffixRegex.matches(in: searchText, range: fullRange) {
            let curRaw = ns.substring(with: m.range(at: 2))
            guard let cur = mapCurrency(curRaw) else { continue }
            let start = m.range.location
            let end = start + m.range.length
            let overlaps = rawCandidates.contains { start < $0.endOffset && end > $0.startOffset }
            if !overlaps {
                rawCandidates.append(RawCandidate(
                    startOffset: start,
                    endOffset: end,
                    rawNumber: ns.substring(with: m.range(at: 1)),
                    currencyCode: cur
                ))
            }
        }
        rawCandidates.sort { $0.startOffset < $1.startOffset }

        if rawCandidates.isEmpty { return .none }

        var parsed: [BankParsedAmount] = []
        var settled: [BankParsedAmount] = []
        var sawInvalid = false
        for candidate in rawCandidates {
            let role = amountRole(in: ns, before: candidate.startOffset)
            if role == .auxiliary { continue }
            switch parseNumber(candidate.rawNumber, currency: candidate.currencyCode) {
            case .ok(let amount):
                parsed.append(amount)
                if role == .settled { settled.append(amount) }
            case .outOfRangeOrZero: sawInvalid = true
            case .malformed: break
            }
        }

        if parsed.isEmpty { return sawInvalid ? .invalidValue : .none }

        // An explicitly settled value can disambiguate a foreign original, not another charge in the same currency.
        let settledCurrencies = Set(settled.map(\.currency))
        let sameCurrencyAmounts = parsed.filter { settledCurrencies.contains($0.currency) }
        let candidates = settledCurrencies.count == 1 ? sameCurrencyAmounts : parsed
        let unique = Set(candidates.map { "\($0.cents)|\($0.currency)" })
        let signs = Set(candidates.map(\.explicitSign).filter { $0 != 0 })
        guard unique.count == 1, signs.count < 2 else { return .ambiguous }
        return .found(candidates.first(where: { $0.explicitSign != 0 }) ?? candidates[0])
    }

    private enum AmountRole {
        case auxiliary, settled, unspecified
    }

    private static let roleBoundary = try! NSRegularExpression(pattern: #"[\n;|!?]|\.\s"#)
    private static let roleLabel = try! NSRegularExpression(
        pattern: #"\b(?:importo (?:addebitato|contabilizzato)|addebito|addebitat[oi]|pagamento|pagat[oi]|accredito|accreditat[oi]|bonifico|prelievo|rimborso|charged|debited|posted amount|payment|paid|refund|saldo|disponibil\w*|residuo|plafond|limite|soglia|balance|available|cashback|commissione|massimale|fee)\b"#
    )

    private static func amountRole(in text: NSString, before offset: Int) -> AmountRole {
        let start = max(0, offset - 45)
        let prefix = BankTextNormalizer.foldForMatch(text.substring(with: NSRange(location: start, length: offset - start)))
        let full = NSRange(prefix.startIndex..., in: prefix)
        let boundary = roleBoundary.matches(in: prefix, range: full).last.map { NSMaxRange($0.range) } ?? 0
        let clause = NSRange(location: boundary, length: full.length - boundary)
        guard let match = roleLabel.matches(in: prefix, range: clause).last else { return .unspecified }
        let label = (prefix as NSString).substring(with: match.range)
        if label == "fee" || excludedPrecedingWords.contains(where: { label.hasPrefix($0) }) { return .auxiliary }
        if ["importo addebitato", "importo contabilizzato", "addebitato", "addebitati",
            "charged", "debited", "posted amount"].contains(label) { return .settled }
        return .unspecified
    }

    private enum NumberParseOutcome {
        case ok(BankParsedAmount)
        case outOfRangeOrZero
        case malformed
    }

    private static func isAllAsciiDigits(_ s: String) -> Bool {
        !s.isEmpty && s.unicodeScalars.allSatisfy { $0.value >= 0x30 && $0.value <= 0x39 }
    }

    private static func parseNumber(_ raw: String, currency: String) -> NumberParseOutcome {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var sign = 0
        if s.hasPrefix("+") {
            sign = 1
            s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
        } else if s.hasPrefix("-") || s.hasPrefix("\u{2212}") {
            sign = -1
            s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
        }

        if s.contains(" ") || s.contains("'") || s.contains("’") {
            let intPart = s.components(separatedBy: CharacterSet(charactersIn: ",.")).first ?? ""
            let groups = intPart.components(separatedBy: CharacterSet(charactersIn: " '’"))
            if groups.count < 2 || !(1...3).contains(groups[0].count) || groups.dropFirst().contains(where: { $0.count != 3 || !isAllAsciiDigits($0) }) {
                return .malformed
            }
            s = s.replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "'", with: "")
                .replacingOccurrences(of: "’", with: "")
        }

        let hasDot = s.contains(".")
        let hasComma = s.contains(",")

        let intStr: String
        let fracStr: String
        if hasDot && hasComma {
            let lastDot = s.lastIndex(of: ".")!
            let lastComma = s.lastIndex(of: ",")!
            let decSep: Character = lastDot > lastComma ? "." : ","
            let thouSep: Character = decSep == "." ? "," : "."
            let decIdx = max(lastDot, lastComma)
            let ip = String(s[..<decIdx])
            let fp = String(s[s.index(after: decIdx)...])
            if fp.contains(thouSep) || !isAllAsciiDigits(fp) { return .malformed }
            if fp.count > 2 { return .outOfRangeOrZero }
            let groups = ip.split(separator: thouSep, omittingEmptySubsequences: false).map(String.init)
            if !(1...3).contains(groups[0].count) || groups.dropFirst().contains(where: { $0.count != 3 || !isAllAsciiDigits($0) }) {
                return .malformed
            }
            intStr = groups.joined()
            fracStr = fp
        } else if hasDot || hasComma {
            let sep: Character = hasDot ? "." : ","
            let parts = s.split(separator: sep, omittingEmptySubsequences: false).map(String.init)
            if parts.contains(where: { !isAllAsciiDigits($0) }) { return .malformed }
            if parts.count == 2 {
                if (1...2).contains(parts[1].count) {
                    intStr = parts[0]
                    fracStr = parts[1]
                } else if parts[1].count == 3 {
                    if !(1...3).contains(parts[0].count) { return .malformed }
                    intStr = parts[0] + parts[1]
                    fracStr = ""
                } else {
                    return .malformed
                }
            } else {
                if !(1...3).contains(parts[0].count) || parts.dropFirst().contains(where: { $0.count != 3 }) {
                    return .malformed
                }
                intStr = parts.joined()
                fracStr = ""
            }
        } else {
            if !isAllAsciiDigits(s) { return .malformed }
            intStr = s
            fracStr = ""
        }

        let paddedFrac = fracStr.count == 0 ? "00" : (fracStr.count == 1 ? fracStr + "0" : fracStr)
        let decimalStr = "\(intStr).\(paddedFrac)"
        guard let dec = Decimal(string: decimalStr, locale: Locale(identifier: "en_US_POSIX")) else {
            return .malformed
        }
        if dec <= 0 || dec > maxAmount { return .outOfRangeOrZero }
        guard let intVal = Int64(intStr), let fracVal = Int64(paddedFrac) else {
            return .outOfRangeOrZero
        }
        let cents = intVal * 100 + fracVal
        return .ok(BankParsedAmount(value: dec, cents: cents, currency: currency, explicitSign: sign))
    }
}

nonisolated enum BankMerchantNameCleaner {
    private static let leadingRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: "^(?:pos|pagobancomat|bancomat|carta|card|acquisto|pagamento)\\s+", options: .caseInsensitive),
        try! NSRegularExpression(pattern: "^(?:sumup|paypal|sq|zettle|crv|izettle|nexi)\\s*[*_]\\s*", options: .caseInsensitive)
    ]
    private static let cleanupRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: "<[^>]*>"),
        try! NSRegularExpression(pattern: "(?:\\*{2,}|•{2,})\\d{3,4}"),
        try! NSRegularExpression(pattern: "\\*\\d{4,}"),
        try! NSRegularExpression(pattern: "\\b\\d{6,}\\b"),
        try! NSRegularExpression(pattern: "\\b\\d{1,2}[/.]\\d{1,2}(?:[/.]\\d{2,4})?\\b"),
        try! NSRegularExpression(pattern: "\\b\\d{1,2}[:.]\\d{2}\\b"),
        try! NSRegularExpression(pattern: "\\s+(?:IT|LU|IE|NL|DE|FR|GB|US|ES|CH|AT|BE)\\s*$")
    ]

    static func clean(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for rx in leadingRegexes {
            s = rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
        }
        for rx in cleanupRegexes {
            s = rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        }
        while s.contains("  ") { s = s.replacingOccurrences(of: "  ", with: " ") }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " .,-:;"))

        let letters = s.filter { $0.isLetter }
        if !letters.isEmpty && letters.allSatisfy({ $0.isUppercase }) {
            s = s.lowercased().split(separator: " ").map { word in
                guard let first = word.first else { return "" }
                return first.uppercased() + word.dropFirst()
            }.joined(separator: " ")
        }
        return String(s.prefix(60)).trimmingCharacters(in: .whitespaces)
    }

    static func memoryKey(cleanedMerchant: String) -> String? {
        var folded = BankTextNormalizer.foldForMatch(cleanedMerchant)
        while folded.contains("  ") { folded = folded.replacingOccurrences(of: "  ", with: " ") }
        folded = folded.trimmingCharacters(in: .whitespacesAndNewlines)
        return folded.count >= 2 ? folded : nil
    }
}

nonisolated enum BankFingerprint {
    private static let operationReference = try! NSRegularExpression(
        pattern: #"\b(?:id operazione|riferimento operazione|transaction id)(?:[ \t]*[:#][ \t]*|[ \t]+)([a-z0-9][a-z0-9-]{7,39})(?![a-z0-9-])"#
    )

    static func operationHash(_ folded: String, envelope: BankNotificationEnvelope) -> String? {
        let ns = folded as NSString
        let references = Set(operationReference.matches(in: folded, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range(at: 1)) }
            .filter { $0.contains(where: \.isNumber) })
        guard references.count == 1, let reference = references.first else { return nil }
        return hash([envelope.channel.rawValue, envelope.sourceId, reference])
    }

    static func deliveryHash(_ envelope: BankNotificationEnvelope) -> String? {
        guard let identity = envelope.deliveryIdentity, !identity.isEmpty else { return nil }
        return hash([envelope.channel.rawValue, envelope.sourceId, identity,
                     envelope.title, envelope.subtitle, envelope.body])
    }

    private static func hash(_ fields: [String]) -> String {
        let payload = fields.map { "\($0.utf8.count):\($0)" }.joined()
        return SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func compute(
        channel: BankNotificationChannel,
        sourceId: String,
        direction: BankMovementDirection,
        amountCents: Int64,
        currency: String,
        last4: String?,
        normalizedMerchant: String,
        eventAtEpochSeconds: Int64
    ) -> String {
        let bucket = eventAtEpochSeconds / 600
        return computeWithBucket(
            channel: channel,
            sourceId: sourceId,
            direction: direction,
            amountCents: amountCents,
            currency: currency,
            last4: last4,
            normalizedMerchant: normalizedMerchant,
            bucket: bucket
        )
    }

    static func computeWithBucket(
        channel: BankNotificationChannel,
        sourceId: String,
        direction: BankMovementDirection,
        amountCents: Int64,
        currency: String,
        last4: String?,
        normalizedMerchant: String,
        bucket: Int64
    ) -> String {
        let canonical = [
            channel.rawValue,
            sourceId.lowercased(),
            direction.rawValue,
            String(amountCents),
            currency.uppercased(),
            last4 ?? "",
            normalizedMerchant,
            String(bucket)
        ].joined(separator: "|")
        let digest = SHA256.hash(data: Data(canonical.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func matchesRecent(
        existingFingerprint: String,
        channel: BankNotificationChannel,
        sourceId: String,
        direction: BankMovementDirection,
        amountCents: Int64,
        currency: String,
        last4: String?,
        normalizedMerchant: String,
        eventAtEpochSeconds: Int64
    ) -> Bool {
        let bucket = eventAtEpochSeconds / 600
        let cur = computeWithBucket(channel: channel, sourceId: sourceId, direction: direction, amountCents: amountCents, currency: currency, last4: last4, normalizedMerchant: normalizedMerchant, bucket: bucket)
        if existingFingerprint == cur { return true }
        let prev = computeWithBucket(channel: channel, sourceId: sourceId, direction: direction, amountCents: amountCents, currency: currency, last4: last4, normalizedMerchant: normalizedMerchant, bucket: bucket - 1)
        return existingFingerprint == prev
    }
}
