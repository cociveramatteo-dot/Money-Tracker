import Foundation

/// Resolves suggestions against the current catalog. Legacy name keys are accepted only
/// when they identify a single live category.
nonisolated enum MemoryReuse {
    struct CategoryChoice: Hashable, Sendable {
        let id: String
        let name: String
    }

    struct Credit: Equatable, Sendable {
        let splitId: UUID
        let participantId: UUID
        let name: String
        let remaining: Decimal
    }

    static func counterparty(_ description: String) -> String? {
        let text = MemoryScope.normalizedKey(description)
        let prefixes = ["spesa da ", "uscita da ", "entrata da ", "expense at ", "income from "]
        let party = prefixes.first(where: { text.hasPrefix($0) }).map { String(text.dropFirst($0.count)) } ?? text
        return BankMerchantNameCleaner.memoryKey(cleanedMerchant: BankMerchantNameCleaner.clean(party))
    }

    static func category(
        for description: String,
        direction: BankMovementDirection,
        catalog: [CategoryChoice],
        service: MemoryService? = nil,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> CategoryChoice? {
        guard let party = counterparty(description) else { return nil }
        return await category(party: party, direction: direction, catalog: catalog, service: service, now: now)
    }

    static func category(
        party: String, direction: BankMovementDirection, catalog: [CategoryChoice],
        service: MemoryService? = nil, now: Int64 = Int64(Date().timeIntervalSince1970)
    ) async -> CategoryChoice? {
        guard direction != .unknown, !catalog.isEmpty else { return nil }
        let byName = Dictionary(grouping: catalog, by: \.name)
        var byKey = byName.compactMapValues { $0.count == 1 ? $0.first : nil }
        for item in catalog { byKey[item.id] = item }
        let scope = MemoryScopeDefaults.load()
        let reader = service ?? .readOnlyForActiveAppScope()
        let suggestion = await reader.suggestCategory(
            counterpartyKey: party, direction: direction, validCategoryIds: Set(byKey.keys), now: now
        )
        guard service != nil || MemoryScopeDefaults.load() == scope else { return nil }
        return suggestion.topCategoryId.flatMap { byKey[$0] }
    }

    static func recurringMatches(
        title: String, cents: Int64, eventAt: Int64, accountId: String?,
        candidates: [ExistingTxForDedup]
    ) -> String? {
        let key = MemoryScope.normalizedKey(title)
        guard !key.isEmpty, cents > 0 else { return nil }
        let matches = candidates.filter {
            $0.direction == .out && !$0.isTransfer && $0.amountCents == cents
                && (accountId == nil || $0.accountId == accountId)
                && abs(Double($0.dateEpochSeconds) - Double(eventAt)) <= ($0.isDone ? 2 : 7) * 86_400
                && MemoryScope.normalizedKey($0.name) == key
        }
        return matches.count == 1 ? matches.first?.id : nil
    }

    static func credit(personIds: Set<String>, amount: Decimal, candidates: [Credit]) -> Credit? {
        guard personIds.count == 1, let personId = personIds.first, amount > 0 else { return nil }
        let eligible = candidates.filter {
            $0.participantId.uuidString.lowercased() == personId.lowercased()
                && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && $0.remaining >= amount
        }
        return eligible.count == 1 ? eligible.first : nil
    }
}

extension Category {
    var memoryChoice: MemoryReuse.CategoryChoice { .init(id: id.uuidString, name: name) }
}
