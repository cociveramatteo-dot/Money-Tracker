import Foundation

nonisolated struct MemoryPanelSnapshot: Sendable {
    let scope: String
    let available: Bool
    let bytes: Int64
    let entries: [MemoryPanelEntry]
}

nonisolated struct MemoryPanelEntry: Identifiable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case accounts, names, formats, ignored, transfers, people
    }

    let id: String
    let kind: Kind
    let relation: String
    let source: String
    let from: String
    let target: String
    let label: String?
    let state: String
    let confirmations: Int
    let corrections: Int
    let at: Int64
    let deletedAt: Int64?
    let detail: String?
}

nonisolated struct MemoryPanelRemoval: Codable, Sendable {
    static let prefix = "memory-panel-deleted:"
    let id: String
    let table: Table
    let at: Int64
    let rows: [[String?]]

    enum Table: String, Codable, Sendable {
        case format = "format_template"
        case ignore = "ignore_signature"

        var columns: String {
            switch self {
            case .format: "source_key,title_key,spec,state,confirmations,corrections,last_applied_at,created_at"
            case .ignore: "source_key,signature,hits,created_at"
            }
        }

        var placeholders: String {
            switch self {
            case .format: "?,?,?,?,?,?,?,?"
            case .ignore: "?,?,?,?"
            }
        }
    }

    func entry() -> MemoryPanelEntry? {
        switch table {
        case .format: rows.first.map { Self.formatEntry($0, id: id, count: rows.count, deletedAt: at) }
        case .ignore: rows.first.map { Self.ignoreEntry($0, id: id, deletedAt: at) }
        }
    }

    static func formatEntry(_ row: [String?], id: String, count: Int, deletedAt: Int64? = nil) -> MemoryPanelEntry {
        let detail = row[2].flatMap { spec in
            (try? JSONDecoder().decode(BankLearnedFormat.self, from: Data(spec.utf8))).flatMap { format in
                let alias = format.alias.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
                guard !alias.isEmpty, alias.uppercased() != format.currency else { return nil as String? }
                return "\(alias.uppercased()) → \(format.currency)"
            }
        }
        return MemoryPanelEntry(
            id: id, kind: .formats, relation: "", source: row[0] ?? "", from: "", target: "",
            label: nil, state: row[3] ?? "", confirmations: count, corrections: Int(row[5] ?? "") ?? 0,
            at: Int64(row[6] ?? row[7] ?? "") ?? 0, deletedAt: deletedAt, detail: detail
        )
    }

    static func ignoreEntry(_ row: [String?], id: String, deletedAt: Int64? = nil) -> MemoryPanelEntry {
        // Only the normalized title preview is presented. The body skeleton stays private.
        let title = row[1]?.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).dropFirst().first
        return MemoryPanelEntry(
            id: id, kind: .ignored, relation: "", source: row[0] ?? "", from: "", target: "",
            label: title.flatMap { $0.isEmpty ? nil : String($0.prefix(42)) }, state: "",
            confirmations: Int(row[2] ?? "") ?? 0, corrections: 0, at: Int64(row[3] ?? "") ?? 0,
            deletedAt: deletedAt, detail: nil
        )
    }
}
