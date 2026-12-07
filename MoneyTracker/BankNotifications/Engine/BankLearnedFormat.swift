import Foundation

/// In memoria finiscono solo ancore e ruoli, senza valori osservati o testo della notifica.
nonisolated struct BankLearnedFormat: Codable, Equatable, Sendable {
    let before: String
    let after: String
    let alias: String
    let currency: String
    let direction: String
    let kind: String

    private static let token = #"(?<![\p{L}\p{N}.,])([a-z]{0,3})([0-9]+(?:[.,][0-9]+)*)([a-z]{0,3})(?![\p{L}\p{N}.,])"#
    private static let tokenRegex = try! NSRegularExpression(pattern: token)
    private static let words = try! NSRegularExpression(pattern: #"[\p{L}]+(?: +[\p{L}]+){0,2} *$"#)
    private static let nextWord = try! NSRegularExpression(pattern: #"^ +([\p{L}]+)\b"#)

    static func learn(text: String, cents: Int64, currency: String,
                      direction: BankMovementDirection, kind: BankMovementKind) -> Self? {
        guard direction != .unknown, currency.range(of: #"^[A-Z]{3}$"#, options: .regularExpression) != nil else { return nil }
        let folded = BankTextNormalizer.foldForMatch(text)
        let ns = folded as NSString
        let regex = tokenRegex
        let candidates: [Self] = regex.matches(in: folded, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            let prefixAlias = ns.substring(with: match.range(at: 1))
            let suffixAlias = ns.substring(with: match.range(at: 3))
            guard prefixAlias.isEmpty || suffixAlias.isEmpty else { return nil }
            let alias = prefixAlias + suffixAlias
            let number = ns.substring(with: match.range(at: 2))
            guard case .found(let amount) = BankAmountParser.extract(normalizedText: "\(number) \(currency)"),
                  amount.cents == cents else { return nil }
            let prefix = ns.substring(to: match.range.location)
            let suffix = ns.substring(from: NSMaxRange(match.range))
            guard let left = words.firstMatch(in: prefix, range: NSRange(prefix.startIndex..., in: prefix)),
                  let leftRange = Range(left.range, in: prefix) else { return nil }
            let before = prefix[leftRange].trimmingCharacters(in: .whitespaces)
            let after: String
            if suffix.isEmpty || suffix.hasPrefix("\n") {
                after = "<eol>"
            } else if let right = nextWord.firstMatch(in: suffix, range: NSRange(suffix.startIndex..., in: suffix)),
                      let rightRange = Range(right.range(at: 1), in: suffix) {
                after = String(suffix[rightRange])
            } else {
                return nil
            }
            guard before.count <= 40, after.count <= 40 else { return nil }
            let candidate = Self(before: before, after: after,
                                 alias: suffixAlias.isEmpty ? alias : ":" + alias,
                                 currency: currency, direction: direction.rawValue, kind: kind.rawValue)
            return candidate.amount(in: text)?.cents == cents ? candidate : nil
        }
        return candidates.count == 1 ? candidates.first : nil
    }

    /// Sostituisce un solo token circoscritto dalle ancore e riusa i controlli del parser,
    /// compresi quelli per saldo, valuta, importi concorrenti e precisione.
    func amount(in text: String) -> BankParsedAmount? {
        let folded = BankTextNormalizer.foldForMatch(text)
        let suffixAlias = alias.hasPrefix(":")
        let marker = NSRegularExpression.escapedPattern(for: suffixAlias ? String(alias.dropFirst()) : alias)
        let number = #"([0-9]+(?:[.,][0-9]+)*)(?![0-9.,])"#
        let value = suffixAlias ? number + marker : marker + number
        let right = after == "<eol>" ? #"(?=\n|$)"# : "(?= +" + NSRegularExpression.escapedPattern(for: after) + #"\b)"#
        let pattern = #"(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: before) +
            " +(" + value + ")" + right
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let matches = regex.matches(in: folded, range: NSRange(folded.startIndex..., in: folded))
        guard matches.count == 1, let match = matches.first,
              let valueRange = Range(match.range(at: 1), in: folded),
              let numberRange = Range(match.range(at: 2), in: folded) else { return nil }
        var canonical = folded
        let canonicalAmount = "\(folded[numberRange]) \(currency)"
        canonical.replaceSubrange(valueRange, with: canonicalAmount)
        guard case .found(let amount) = BankAmountParser.extract(normalizedText: canonical),
              case .found(let expected) = BankAmountParser.extract(normalizedText: canonicalAmount),
              amount == expected else { return nil }
        return amount
    }
}

nonisolated struct BankFormatCandidate: Equatable, Sendable {
    let id: Int64
    let titleKey: String
    let spec: BankLearnedFormat
    let consolidated: Bool
    let amountDisabled: Bool
}

nonisolated struct BankFormatConfirmation: Codable, Equatable, Sendable {
    let cents: Int64
    let currency: String
    let direction: BankMovementDirection
}

nonisolated struct BankFormatFeedback: Codable, Equatable, Sendable {
    let templateId: Int64?
    let titleKey: String
    let spec: BankLearnedFormat?
    let correctedAmount: Bool
    let amountApplied: Bool
}
