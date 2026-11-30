import Foundation

// MARK: - Limits & Constants (§3.1, §4, §13)

nonisolated enum SplitLimits {
    static let supportedSchemaVersion: Int = 1
    static let creditDirection: String = "credit"
    static let modeEqual: String = "equal"
    static let modeCustom: String = "custom"
    static let paymentKindMoney: String = "money"
    static let paymentKindOffset: String = "offset"

    static let maxParticipants: Int = 50
    /// Limite lunghezza nome partecipante (§6.1, §13): fatto rispettare dal form UI;
    /// `SplitParticipantCodec` e `SplitMath` non rifiutano nomi più lunghi per tolleranza sync.
    static let maxParticipantNameLength: Int = 40
    static let maxParticipantsJSONBytes: Int = 64 * 1024 // 64 KiB (§13)
    static let maxAmount: Decimal = 1_000_000_000
}

// MARK: - Pure Value Snapshots (Zero SwiftData, Decimal Only)

/// Istantanea pura di un movimento (ingresso di `SplitMath` / `SplitIndex`).
nonisolated struct SplitTxSnapshot: Equatable, Hashable, Sendable {
    let id: UUID
    let amount: Decimal
    let type: String                // "Uscita" | "Entrata"
    let date: Date
    let isDone: Bool
    let isTransfer: Bool
    let templateId: String
    let recurringFrequency: String
    let accountId: UUID?

    init(
        id: UUID,
        amount: Decimal,
        type: String,
        date: Date,
        isDone: Bool = true,
        isTransfer: Bool = false,
        templateId: String = "",
        recurringFrequency: String = "",
        accountId: UUID? = nil
    ) {
        self.id = id
        self.amount = amount
        self.type = type
        self.date = date
        self.isDone = isDone
        self.isTransfer = isTransfer
        self.templateId = templateId
        self.recurringFrequency = recurringFrequency
        self.accountId = accountId
    }
}

/// Istantanea pura di un partecipante (gli altri, mai l'utente; §3.1).
nonisolated struct SplitParticipantSnapshot: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let name: String        // "" = senza nome → «Persona N» calcolato a video
    let owed: Decimal?      // solo in mode "custom"; nil in "equal"
    let settledAt: Date?    // non nil = «saldato a mano» (residuo perdonato)
    let order: Int          // posizione nella lista (resto centesimi, Persona N)

    init(
        id: UUID,
        name: String = "",
        owed: Decimal? = nil,
        settledAt: Date? = nil,
        order: Int
    ) {
        self.id = id
        self.name = name
        self.owed = owed
        self.settledAt = settledAt
        self.order = order
    }
}

/// Istantanea pura di una divisione (`Split`, §3.1).
nonisolated struct SplitSnapshot: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let expenseTransactionId: UUID
    let direction: String           // "credit" in v1
    let schemaVersion: Int          // 1 in v1
    let mode: String                // "equal" | "custom"
    let includeMe: Bool
    let participantsJSON: String
    let archivedAt: Date?
    let ruleId: UUID?               // riservato v2, nil in v1
    let createdAt: Date

    init(
        id: UUID,
        expenseTransactionId: UUID,
        direction: String = SplitLimits.creditDirection,
        schemaVersion: Int = SplitLimits.supportedSchemaVersion,
        mode: String = SplitLimits.modeEqual,
        includeMe: Bool = true,
        participantsJSON: String,
        archivedAt: Date? = nil,
        ruleId: UUID? = nil,
        createdAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.id = id
        self.expenseTransactionId = expenseTransactionId
        self.direction = direction
        self.schemaVersion = schemaVersion
        self.mode = mode
        self.includeMe = includeMe
        self.participantsJSON = participantsJSON
        self.archivedAt = archivedAt
        self.ruleId = ruleId
        self.createdAt = createdAt
    }
}

/// Istantanea pura di un incasso o compensazione (`SplitPayment`, §3.1).
nonisolated struct SplitPaymentSnapshot: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let splitId: UUID
    let participantId: UUID?        // nil = «altri incassi» (§4.3, caso 33)
    let kind: String                // "money" | "offset"
    let amount: Decimal             // verità per "offset"; copia informativa per "money" (A3)
    let transactionId: UUID?        // obbligatorio per "money", nil per "offset"
    let date: Date
    let createdAt: Date

    init(
        id: UUID,
        splitId: UUID,
        participantId: UUID? = nil,
        kind: String = SplitLimits.paymentKindMoney,
        amount: Decimal,
        transactionId: UUID? = nil,
        date: Date,
        createdAt: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.id = id
        self.splitId = splitId
        self.participantId = participantId
        self.kind = kind
        self.amount = amount
        self.transactionId = transactionId
        self.date = date
        self.createdAt = createdAt
    }
}

// MARK: - Participant JSON Codec (§3.1, §13 — Decimal as String, Tolerant Decode)

nonisolated enum SplitParticipantCodec {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    // S-80s: creati una volta sola. Prima la decodifica ne creava due per split a ogni ricostruzione
    // dell'indice (500 split → 1000 formattatori). `ISO8601DateFormatter` è thread-safe.
    private nonisolated(unsafe) static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private nonisolated(unsafe) static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let decimalPattern = try! NSRegularExpression(
        pattern: #"^[+-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"#
    )

    private struct RawParticipant: Codable {
        let id: String
        let name: String
        let owed: String?
        let settledAt: String?
        let order: Int
    }

    /// Codifica deterministica con chiavi ordinate e `Decimal` come stringa (§3.1, S-16).
    static func encode(_ participants: [SplitParticipantSnapshot]) -> String {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let payload = participants.map { p in
            RawParticipant(
                id: p.id.uuidString,
                name: p.name,
                owed: p.owed.map { NSDecimalNumber(decimal: $0).stringValue },
                settledAt: p.settledAt.map { iso.string(from: $0) },
                order: p.order
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }

    /// Decodifica tollerante (§13): JSON rotto o > 64 KiB → `nil` (nessun crash, split «Da sistemare»).
    /// Accetta `owed` come stringa (canonico) o numero JSON senza passare da `Double`.
    static func decode(_ json: String) -> [SplitParticipantSnapshot]? {
        let data = Data(json.utf8)
        guard data.count <= SplitLimits.maxParticipantsJSONBytes else { return nil }
        guard let rawItems = parseJSONArrayOfObjects(data) else { return nil }
        guard rawItems.count <= SplitLimits.maxParticipants else { return nil }

        let iso1 = isoPlain
        let iso2 = isoFractional

        var result: [SplitParticipantSnapshot] = []
        result.reserveCapacity(rawItems.count)

        for item in rawItems {
            guard case .string(let idStr) = item["id"],
                  let id = UUID(uuidString: idStr.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                return nil
            }
            let name: String
            if let nameVal = item["name"] {
                guard case .string(let s) = nameVal else { return nil }
                name = s
            } else {
                name = ""
            }
            guard case .number(let orderLexeme) = item["order"],
                  let order = Int(orderLexeme) else {
                return nil
            }

            let owed: Decimal?
            if let owedVal = item["owed"], case .null = owedVal {
                owed = nil
            } else if let owedVal = item["owed"] {
                guard let parsed = parseExactDecimal(owedVal) else { return nil }
                owed = parsed
            } else {
                owed = nil
            }

            let settledAt: Date?
            if let settledVal = item["settledAt"], case .null = settledVal {
                settledAt = nil
            } else if let settledVal = item["settledAt"] {
                guard case .string(let s) = settledVal,
                      let d = iso1.date(from: s) ?? iso2.date(from: s) else {
                    return nil
                }
                settledAt = d
            } else {
                settledAt = nil
            }

            result.append(SplitParticipantSnapshot(
                id: id,
                name: name,
                owed: owed,
                settledAt: settledAt,
                order: order
            ))
        }
        return result
    }

    // MARK: Minimal Exact-Decimal JSON Reader (Zero Double)

    private enum JVal {
        case object([String: JVal])
        case array([JVal])
        case string(String)
        case number(String)
        case bool(Bool)
        case null
    }

    private static func parseExactDecimal(_ val: JVal) -> Decimal? {
        let raw: String
        switch val {
        case .string(let s): raw = s.trimmingCharacters(in: .whitespacesAndNewlines)
        case .number(let n): raw = n
        default: return nil
        }
        guard !raw.isEmpty else { return nil }
        let whole = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        guard decimalPattern.firstMatch(in: raw, options: [], range: whole)?.range == whole,
              let dec = Decimal(string: raw, locale: posixLocale),
              !dec.isNaN else {
            return nil
        }
        return dec
    }

    private static func parseJSONArrayOfObjects(_ data: Data) -> [[String: JVal]]? {
        var parser = MiniJSONParser(bytes: [UInt8](data))
        guard let root = parser.parseRoot(), case .array(let elems) = root else { return nil }
        var objects: [[String: JVal]] = []
        objects.reserveCapacity(elems.count)
        for el in elems {
            guard case .object(let dict) = el else { return nil }
            objects.append(dict)
        }
        return objects
    }

    private struct MiniJSONParser {
        let bytes: [UInt8]
        var idx: Int = 0

        mutating func parseRoot() -> JVal? {
            skipWS()
            guard let val = parseValue(depth: 0) else { return nil }
            skipWS()
            return idx == bytes.count ? val : nil
        }

        private mutating func skipWS() {
            while idx < bytes.count, bytes[idx] == 0x20 || bytes[idx] == 0x09 || bytes[idx] == 0x0A || bytes[idx] == 0x0D {
                idx += 1
            }
        }

        private mutating func parseValue(depth: Int) -> JVal? {
            guard depth <= 16 else { return nil }
            skipWS()
            guard idx < bytes.count else { return nil }
            switch bytes[idx] {
            case 0x7B: return parseObject(depth: depth + 1)
            case 0x5B: return parseArray(depth: depth + 1)
            case 0x22: return parseString().map(JVal.string)
            case 0x74: return consume([0x74, 0x72, 0x75, 0x65]) ? .bool(true) : nil
            case 0x66: return consume([0x66, 0x61, 0x6C, 0x73, 0x65]) ? .bool(false) : nil
            case 0x6E: return consume([0x6E, 0x75, 0x6C, 0x6C]) ? .null : nil
            case 0x2D, 0x30...0x39: return parseNumber().map(JVal.number)
            default: return nil
            }
        }

        private mutating func parseObject(depth: Int) -> JVal? {
            idx += 1
            skipWS()
            var dict: [String: JVal] = [:]
            if idx < bytes.count, bytes[idx] == 0x7D { idx += 1; return .object(dict) }
            while true {
                skipWS()
                guard idx < bytes.count, bytes[idx] == 0x22, let k = parseString() else { return nil }
                skipWS()
                guard idx < bytes.count, bytes[idx] == 0x3A else { return nil }
                idx += 1
                guard let v = parseValue(depth: depth) else { return nil }
                dict[k] = v
                skipWS()
                guard idx < bytes.count else { return nil }
                if bytes[idx] == 0x7D { idx += 1; return .object(dict) }
                guard bytes[idx] == 0x2C else { return nil }
                idx += 1
            }
        }

        private mutating func parseArray(depth: Int) -> JVal? {
            idx += 1
            skipWS()
            var arr: [JVal] = []
            if idx < bytes.count, bytes[idx] == 0x5D { idx += 1; return .array(arr) }
            while true {
                guard let v = parseValue(depth: depth) else { return nil }
                arr.append(v)
                skipWS()
                guard idx < bytes.count else { return nil }
                if bytes[idx] == 0x5D { idx += 1; return .array(arr) }
                guard bytes[idx] == 0x2C else { return nil }
                idx += 1
            }
        }

        private mutating func parseString() -> String? {
            idx += 1
            var out: [UInt8] = []
            while idx < bytes.count {
                let b = bytes[idx]
                if b == 0x22 { idx += 1; return String(bytes: out, encoding: .utf8) }
                if b < 0x20 { return nil }
                if b == 0x5C {
                    idx += 1
                    guard idx < bytes.count else { return nil }
                    let esc = bytes[idx]
                    idx += 1
                    switch esc {
                    case 0x22: out.append(0x22)
                    case 0x5C: out.append(0x5C)
                    case 0x2F: out.append(0x2F)
                    case 0x62: out.append(0x08)
                    case 0x66: out.append(0x0C)
                    case 0x6E: out.append(0x0A)
                    case 0x72: out.append(0x0D)
                    case 0x74: out.append(0x09)
                    case 0x75:
                        guard let u16 = parseHex4() else { return nil }
                        let scalar: UInt32
                        if (0xD800...0xDBFF).contains(u16) {
                            guard idx + 1 < bytes.count, bytes[idx] == 0x5C, bytes[idx + 1] == 0x75 else { return nil }
                            idx += 2
                            guard let low = parseHex4(), (0xDC00...0xDFFF).contains(low) else { return nil }
                            scalar = 0x10000 + ((UInt32(u16) - 0xD800) << 10) + (UInt32(low) - 0xDC00)
                        } else if (0xDC00...0xDFFF).contains(u16) {
                            return nil
                        } else {
                            scalar = UInt32(u16)
                        }
                        guard let uni = UnicodeScalar(scalar) else { return nil }
                        out.append(contentsOf: String(uni).utf8)
                    default: return nil
                    }
                } else {
                    out.append(b)
                    idx += 1
                }
            }
            return nil
        }

        private mutating func parseHex4() -> UInt16? {
            guard idx + 4 <= bytes.count else { return nil }
            var v: UInt16 = 0
            for _ in 0..<4 {
                let b = bytes[idx]
                idx += 1
                let d: UInt16
                switch b {
                case 0x30...0x39: d = UInt16(b - 0x30)
                case 0x41...0x46: d = UInt16(b - 0x41 + 10)
                case 0x61...0x66: d = UInt16(b - 0x61 + 10)
                default: return nil
                }
                v = (v << 4) | d
            }
            return v
        }

        private mutating func parseNumber() -> String? {
            let start = idx
            if bytes[idx] == 0x2D { idx += 1; guard idx < bytes.count else { return nil } }
            if bytes[idx] == 0x30 {
                idx += 1
            } else if (0x31...0x39).contains(bytes[idx]) {
                idx += 1
                while idx < bytes.count, (0x30...0x39).contains(bytes[idx]) { idx += 1 }
            } else {
                return nil
            }
            if idx < bytes.count, bytes[idx] == 0x2E {
                idx += 1
                guard idx < bytes.count, (0x30...0x39).contains(bytes[idx]) else { return nil }
                while idx < bytes.count, (0x30...0x39).contains(bytes[idx]) { idx += 1 }
            }
            if idx < bytes.count, bytes[idx] == 0x65 || bytes[idx] == 0x45 {
                idx += 1
                if idx < bytes.count, bytes[idx] == 0x2B || bytes[idx] == 0x2D { idx += 1 }
                guard idx < bytes.count, (0x30...0x39).contains(bytes[idx]) else { return nil }
                while idx < bytes.count, (0x30...0x39).contains(bytes[idx]) { idx += 1 }
            }
            return String(bytes: bytes[start..<idx], encoding: .utf8)
        }

        private mutating func consume(_ lit: [UInt8]) -> Bool {
            guard idx + lit.count <= bytes.count else { return false }
            for (o, b) in lit.enumerated() where bytes[idx + o] != b { return false }
            idx += lit.count
            return true
        }
    }
}
