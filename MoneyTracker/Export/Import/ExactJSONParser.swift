import Foundation

/// RFC 8259 JSON parser that preserves the exact raw numeric lexeme as `String`
/// so monetary amounts convert directly to `Decimal` without ever passing through `Double`.
nonisolated enum ExactJSONValue: Equatable, Sendable {
    case object([String: ExactJSONValue])
    case array([ExactJSONValue])
    case string(String)
    case number(String)
    case bool(Bool)
    case null

    var objectValue: [String: ExactJSONValue]? {
        if case .object(let d) = self { return d }
        return nil
    }

    var arrayValue: [ExactJSONValue]? {
        if case .array(let a) = self { return a }
        return nil
    }

    var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    var numberLexeme: String? {
        if case .number(let n) = self { return n }
        return nil
    }

    var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }

    var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    var intValue: Int? {
        guard case .number(let raw) = self,
              !raw.contains("."), !raw.contains("e"), !raw.contains("E") else {
            return nil
        }
        return Int(raw)
    }

    var isNonEmptyCollection: Bool {
        switch self {
        case .array(let a): return !a.isEmpty
        case .object(let o): return !o.isEmpty
        case .null: return false
        default: return true
        }
    }
}

nonisolated struct ExactJSONParser {
    private let bytes: [UInt8]
    private var idx: Int = 0
    private let maxDepth: Int

    static func parse(_ data: Data, maxDepth: Int = ImportLimits.maxJSONDepth) throws -> ExactJSONValue {
        var bytes = [UInt8](data)
        // Strip UTF-8 BOM if present
        if bytes.count >= 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF {
            bytes.removeFirst(3)
        }
        var parser = ExactJSONParser(bytes: bytes, maxDepth: maxDepth)
        parser.skipWhitespace()
        guard parser.idx < parser.bytes.count else {
            throw ImportReadError.emptyFile
        }
        let value = try parser.parseValue(depth: 0)
        parser.skipWhitespace()
        guard parser.idx == parser.bytes.count else {
            throw ImportReadError.malformedJSON
        }
        return value
    }

    private mutating func skipWhitespace() {
        while idx < bytes.count {
            switch bytes[idx] {
            case 0x20, 0x09, 0x0A, 0x0D:
                idx += 1
            default:
                return
            }
        }
    }

    private mutating func parseValue(depth: Int) throws -> ExactJSONValue {
        guard depth <= maxDepth else { throw ImportReadError.malformedJSON }
        skipWhitespace()
        guard idx < bytes.count else { throw ImportReadError.malformedJSON }

        switch bytes[idx] {
        case 0x7B: // {
            return try parseObject(depth: depth + 1)
        case 0x5B: // [
            return try parseArray(depth: depth + 1)
        case 0x22: // "
            return .string(try parseString())
        case 0x74: // true
            try consumeLiteral([0x74, 0x72, 0x75, 0x65])
            return .bool(true)
        case 0x66: // false
            try consumeLiteral([0x66, 0x61, 0x6C, 0x73, 0x65])
            return .bool(false)
        case 0x6E: // null
            try consumeLiteral([0x6E, 0x75, 0x6C, 0x6C])
            return .null
        case 0x2D, 0x30...0x39: // - or 0-9
            return .number(try parseNumber())
        default:
            throw ImportReadError.malformedJSON
        }
    }

    private mutating func parseObject(depth: Int) throws -> ExactJSONValue {
        idx += 1 // '{'
        skipWhitespace()
        var dict: [String: ExactJSONValue] = [:]
        if idx < bytes.count, bytes[idx] == 0x7D { // '}'
            idx += 1
            return .object(dict)
        }
        while true {
            skipWhitespace()
            guard idx < bytes.count, bytes[idx] == 0x22 else {
                throw ImportReadError.malformedJSON
            }
            let key = try parseString()
            skipWhitespace()
            guard idx < bytes.count, bytes[idx] == 0x3A else { // ':'
                throw ImportReadError.malformedJSON
            }
            idx += 1
            let val = try parseValue(depth: depth)
            dict[key] = val
            skipWhitespace()
            guard idx < bytes.count else { throw ImportReadError.malformedJSON }
            if bytes[idx] == 0x7D { // '}'
                idx += 1
                return .object(dict)
            }
            guard bytes[idx] == 0x2C else { // ','
                throw ImportReadError.malformedJSON
            }
            idx += 1
        }
    }

    private mutating func parseArray(depth: Int) throws -> ExactJSONValue {
        idx += 1 // '['
        skipWhitespace()
        var arr: [ExactJSONValue] = []
        if idx < bytes.count, bytes[idx] == 0x5D { // ']'
            idx += 1
            return .array(arr)
        }
        while true {
            let val = try parseValue(depth: depth)
            arr.append(val)
            skipWhitespace()
            guard idx < bytes.count else { throw ImportReadError.malformedJSON }
            if bytes[idx] == 0x5D { // ']'
                idx += 1
                return .array(arr)
            }
            guard bytes[idx] == 0x2C else { // ','
                throw ImportReadError.malformedJSON
            }
            idx += 1
        }
    }

    private mutating func parseString() throws -> String {
        idx += 1 // opening '"'
        var out: [UInt8] = []
        while idx < bytes.count {
            let b = bytes[idx]
            if b == 0x22 { // closing '"'
                idx += 1
                guard let str = String(bytes: out, encoding: .utf8) else {
                    throw ImportReadError.unreadableEncoding
                }
                return str
            }
            if b < 0x20 {
                // Unescaped control character is forbidden by RFC 8259
                throw ImportReadError.malformedJSON
            }
            if b == 0x5C { // '\'
                idx += 1
                guard idx < bytes.count else { throw ImportReadError.malformedJSON }
                let esc = bytes[idx]
                idx += 1
                switch esc {
                case 0x22: out.append(0x22) // "
                case 0x5C: out.append(0x5C) // \
                case 0x2F: out.append(0x2F) // /
                case 0x62: out.append(0x08) // \b
                case 0x66: out.append(0x0C) // \f
                case 0x6E: out.append(0x0A) // \n
                case 0x72: out.append(0x0D) // \r
                case 0x74: out.append(0x09) // \t
                case 0x75: // \uXXXX
                    let codeUnit = try parseHex4()
                    let scalarValue: UInt32
                    if (0xD800...0xDBFF).contains(codeUnit) {
                        // High surrogate must be followed by \uXXXX low surrogate
                        guard idx + 1 < bytes.count, bytes[idx] == 0x5C, bytes[idx + 1] == 0x75 else {
                            throw ImportReadError.malformedJSON
                        }
                        idx += 2
                        let low = try parseHex4()
                        guard (0xDC00...0xDFFF).contains(low) else {
                            throw ImportReadError.malformedJSON
                        }
                        scalarValue = 0x10000 + ((UInt32(codeUnit) - 0xD800) << 10) + (UInt32(low) - 0xDC00)
                    } else if (0xDC00...0xDFFF).contains(codeUnit) {
                        throw ImportReadError.malformedJSON
                    } else {
                        scalarValue = UInt32(codeUnit)
                    }
                    guard let scalar = UnicodeScalar(scalarValue) else {
                        throw ImportReadError.malformedJSON
                    }
                    out.append(contentsOf: String(scalar).utf8)
                default:
                    throw ImportReadError.malformedJSON
                }
            } else {
                out.append(b)
                idx += 1
            }
        }
        throw ImportReadError.malformedJSON
    }

    private mutating func parseHex4() throws -> UInt16 {
        guard idx + 4 <= bytes.count else { throw ImportReadError.malformedJSON }
        var value: UInt16 = 0
        for _ in 0..<4 {
            let b = bytes[idx]
            idx += 1
            let digit: UInt16
            switch b {
            case 0x30...0x39: digit = UInt16(b - 0x30)
            case 0x41...0x46: digit = UInt16(b - 0x41 + 10)
            case 0x61...0x66: digit = UInt16(b - 0x61 + 10)
            default: throw ImportReadError.malformedJSON
            }
            value = (value << 4) | digit
        }
        return value
    }

    private mutating func parseNumber() throws -> String {
        let start = idx
        if bytes[idx] == 0x2D { // '-'
            idx += 1
            guard idx < bytes.count else { throw ImportReadError.malformedJSON }
        }
        if bytes[idx] == 0x30 { // '0'
            idx += 1
        } else if (0x31...0x39).contains(bytes[idx]) {
            idx += 1
            while idx < bytes.count, (0x30...0x39).contains(bytes[idx]) { idx += 1 }
        } else {
            throw ImportReadError.malformedJSON
        }
        if idx < bytes.count, bytes[idx] == 0x2E { // '.'
            idx += 1
            guard idx < bytes.count, (0x30...0x39).contains(bytes[idx]) else {
                throw ImportReadError.malformedJSON
            }
            while idx < bytes.count, (0x30...0x39).contains(bytes[idx]) { idx += 1 }
        }
        if idx < bytes.count, (bytes[idx] == 0x65 || bytes[idx] == 0x45) { // 'e' / 'E'
            idx += 1
            if idx < bytes.count, (bytes[idx] == 0x2B || bytes[idx] == 0x2D) {
                idx += 1
            }
            guard idx < bytes.count, (0x30...0x39).contains(bytes[idx]) else {
                throw ImportReadError.malformedJSON
            }
            while idx < bytes.count, (0x30...0x39).contains(bytes[idx]) { idx += 1 }
        }
        guard let lexeme = String(bytes: bytes[start..<idx], encoding: .utf8) else {
            throw ImportReadError.malformedJSON
        }
        return lexeme
    }

    private mutating func consumeLiteral(_ expected: [UInt8]) throws {
        guard idx + expected.count <= bytes.count else { throw ImportReadError.malformedJSON }
        for (offset, b) in expected.enumerated() where bytes[idx + offset] != b {
            throw ImportReadError.malformedJSON
        }
        idx += expected.count
    }
}
