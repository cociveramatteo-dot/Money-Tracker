import Foundation

/// S-83f1 · Classe del messaggio (§25.1). Decide se un avviso diventa bozza, attesa, voce da insegnare o scarto.
nonisolated enum BankMessageClass: String, Codable, Equatable, Sendable {
    case security, declined, request, reminder, balance, document, marketing
    case status, movement, `internal`, unknown, noise, learnedIgnore
}

/// Lessico condiviso iOS/Android (`bank-lexicon-v1.json`, §25.3). Termini già piegati per il confronto.
nonisolated struct BankLexicon: Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        let t: String
        let l: String
        let s: String
        let k: String?
        let cents: Int64?
        let currency: String?
    }
    struct File: Codable, Equatable, Sendable {
        let version: Int
        let classes: [String: [Entry]]
        let amountRoles: [String: [Entry]]
    }

    let terms: [String: [String]]
    private let termBytes: [String: [[UInt8]]]
    let movementKinds: [(term: String, kind: BankMovementKind, incoming: Bool)]
    let movementKindBytes: [(bytes: [UInt8], kind: BankMovementKind, incoming: Bool)]

    static let empty = BankLexicon(file: File(version: 1, classes: [:], amountRoles: [:]))

    /// Caricato una volta dal bundle dell'app; se manca restano le regole scritte nel motore (sicurezza compresa).
    static let shared: BankLexicon = {
        guard let url = Bundle.main.url(forResource: "bank-lexicon-v1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return .empty }
        return BankLexicon(file: file)
    }()

    init(file: File) {
        var terms: [String: [String]] = [:]
        var termBytes: [String: [[UInt8]]] = [:]
        var folded: [String: [(term: String, kind: BankMovementKind)]] = [:]
        for (name, entries) in file.classes {
            let pairs = entries.map { (term: BankTextNormalizer.foldForMatch($0.t), kind: BankMovementKind(lexiconKind: $0.k)) }
            folded[name] = pairs
            let list = pairs.map(\.term)
            terms[name] = list
            termBytes[name] = list.map { Array($0.utf8) }
        }
        self.terms = terms
        self.termBytes = termBytes
        let incoming = (folded["movementIn"] ?? []).map { (term: $0.term, kind: $0.kind, incoming: true) }
        let outgoing = (folded["movementOut"] ?? []).map { (term: $0.term, kind: $0.kind, incoming: false) }
        movementKinds = incoming + outgoing
        movementKindBytes = movementKinds.map { (bytes: Array($0.term.utf8), kind: $0.kind, incoming: $0.incoming) }
    }

    static func == (lhs: BankLexicon, rhs: BankLexicon) -> Bool { lhs.terms == rhs.terms }

    func contains(_ name: String, in folded: String) -> Bool {
        BankTextNormalizer.fastContainsAnyBytes(folded, termBytes[name] ?? [])
    }

    func containsMovementKind(in folded: String) -> Bool {
        var h = folded
        return h.withUTF8 { hBuf in
            guard let hPtr = hBuf.baseAddress else { return false }
            let hCount = hBuf.count
            for item in movementKindBytes {
                let nCount = item.bytes.count
                if nCount == 0 { return true }
                guard hCount >= nCount else { continue }
                let found = item.bytes.withUnsafeBufferPointer { nBuf -> Bool in
                    guard let nPtr = nBuf.baseAddress else { return false }
                    return memmem(hPtr, hCount, nPtr, nCount) != nil
                }
                if found { return true }
            }
            return false
        }
    }

    func firstMovementKind(in folded: String, incoming: Bool) -> BankMovementKind? {
        var h = folded
        return h.withUTF8 { hBuf in
            guard let hPtr = hBuf.baseAddress else { return nil }
            let hCount = hBuf.count
            for item in movementKindBytes where item.incoming == incoming {
                let nCount = item.bytes.count
                if nCount == 0 { return item.kind }
                guard hCount >= nCount else { continue }
                let found = item.bytes.withUnsafeBufferPointer { nBuf -> Bool in
                    guard let nPtr = nBuf.baseAddress else { return false }
                    return memmem(hPtr, hCount, nPtr, nCount) != nil
                }
                if found { return item.kind }
            }
            return nil
        }
    }
}

nonisolated private extension BankMovementKind {
    init(lexiconKind raw: String?) {
        self = raw.flatMap(BankMovementKind.init(rawValue:)) ?? .unknown
    }
}

/// Strato 1 (§25.2): il primo passo che decide vince.
nonisolated enum BankNotificationClassifier {
    static func isSecurity(_ folded: String, lexicon: BankLexicon) -> Bool {
        BankNoiseFilter.isSecurity(folded) || lexicon.contains("security", in: folded)
    }

    static func titleKey(_ envelope: BankNotificationEnvelope) -> String {
        skeleton(BankTextNormalizer.normalizeWorkingText(title: envelope.title, subtitle: "", body: ""), maxWords: nil)
    }

    /// Esito della classificazione: la classe e, per i movimenti, se il testo lo dichiara provvisorio.
    static func classify(
        folded: String,
        hasAmount: Bool,
        hasMovementWord: Bool,
        learnedIgnore: Bool,
        lexicon: BankLexicon
    ) -> BankMessageClass {
        if folded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .noise }
        if isSecurity(folded, lexicon: lexicon) { return .security }
        if BankNoiseFilter.isDeclined(folded) || lexicon.contains("declined", in: folded) { return .declined }
        if lexicon.contains("request", in: folded) { return .request }
        if learnedIgnore { return .learnedIgnore }
        if lexicon.contains("document", in: folded) { return hasAmount ? .unknown : .document }
        if lexicon.contains("reminder", in: folded) { return .reminder }
        if lexicon.contains("balanceStrong", in: folded) { return .balance }
        if lexicon.contains("marketingStrong", in: folded) { return .marketing }
        if lexicon.contains("status", in: folded) { return hasAmount || hasMovementWord ? .status : .noise }
        if hasAmount && hasMovementWord { return .movement }
        if lexicon.contains("balanceWeak", in: folded), !hasMovementWord { return .balance }
        if lexicon.contains("marketingWeak", in: folded) { return .marketing }
        if lexicon.contains("internal", in: folded) { return .internal }
        if hasAmount { return .unknown }
        if hasMovementWord { return .movement }
        return folded.unicodeScalars.contains { $0.value >= 48 && $0.value <= 57 } ? .unknown : .noise
    }

    // MARK: - «Ignora messaggi come questo» (§25.4)

    /// Segnatura completa `fonte|scheletro(titolo)|scheletro(prime 8 parole del corpo)`.
    static func ignoreSignature(envelope: BankNotificationEnvelope) -> String? {
        let normalizedTitle = BankTextNormalizer.normalizeWorkingText(title: envelope.title, subtitle: "", body: "")
        let normalizedBody = BankTextNormalizer.normalizeWorkingText(title: "", subtitle: envelope.subtitle, body: envelope.body)
        return ignoreSignature(
            sourceId: envelope.sourceId,
            normalizedTitle: normalizedTitle,
            normalizedBody: normalizedBody
        )
    }

    static func ignoreSignature(sourceId: String, normalizedTitle: String, normalizedBody: String) -> String? {
        let source = BankTextNormalizer.foldForMatch(sourceId).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { return nil }
        let title = skeleton(normalizedTitle, maxWords: nil)
        let body = skeleton(normalizedBody, maxWords: 8)
        guard !title.isEmpty || !body.isEmpty else { return nil }
        return "\(source)|\(title)|\(body)"
    }

    /// Ogni parola con cifre → `#`, ogni parola in MAIUSCOLO di almeno 3 lettere → `@`, il resto piegato.
    static func skeleton(_ normalized: String, maxWords: Int?) -> String {
        var words = normalized.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if let maxWords { words = Array(words.prefix(maxWords)) }
        return words.map { word -> String in
            if word.contains(where: \.isNumber) { return "#" }
            let letters = word.filter(\.isLetter)
            if letters.count >= 3, letters.allSatisfy({ $0.isUppercase }) { return "@" }
            return BankTextNormalizer.foldForMatch(word)
        }.joined(separator: " ")
    }

    // MARK: - Titolo breve (§26.3)

    private static let companyForms: Set<String> = [
        "spa", "s.p.a.", "s.p.a", "srl", "s.r.l.", "s.r.l", "snc", "sas", "ltd", "llc", "inc", "gmbh", "ag", "sa", "sl",
        "bv", "plc", "sarl"
    ]
    private static let addressWords: Set<String> = [
        "via", "viale", "piazza", "piazzale", "corso", "largo", "strada", "str", "street", "st.", "avenue", "ave",
        "road", "rd"
    ]
    private static let countryCodes: Set<String> = [
        "it", "ita", "lu", "ie", "nl", "de", "fr", "gb", "us", "es", "ch", "at", "be"
    ]

    /// Al massimo 3 parole significative del nome grezzo: si ferma a forme societarie, indirizzi e codici numerici.
    static func shortTitle(raw: String?, cleaned: String) -> String {
        guard let raw else { return cleaned }
        var kept: [String] = []
        for word in raw.split(whereSeparator: { $0.isWhitespace }).map(String.init) {
            let folded = BankTextNormalizer.foldForMatch(word).trimmingCharacters(in: CharacterSet(charactersIn: ",;:"))
            if companyForms.contains(folded) || addressWords.contains(folded) { break }
            if word.contains(where: \.isNumber) { break }
            kept.append(word)
            if kept.count == 3 { break }
        }
        while kept.count > 1, let last = kept.last, countryCodes.contains(BankTextNormalizer.foldForMatch(last)) {
            kept.removeLast()
        }
        let title = BankMerchantNameCleaner.clean(kept.joined(separator: " "))
        return title.isEmpty ? cleaned : title
    }
}
