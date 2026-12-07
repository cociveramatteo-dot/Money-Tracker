import AppIntents
import Foundation
import SwiftData

/// Guided flow for the Siri phrases. Existing configured Shortcuts keep AddExpenseIntent.
struct AddSpokenExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi spesa con Siri"
    static let description = IntentDescription("Registra una spesa con domande guidate.")
    static let openAppWhenRun = false

    @Parameter(title: "Descrizione")
    var name: String?

    @Parameter(title: "Importo")
    var amount: Double?

    @Parameter(title: "Conto")
    var accountName: String?

    @Parameter(title: "Categoria")
    var categoryName: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dialog = try await SpokenTransaction.dialog(
            type: .uscita, name: $name, amount: $amount, account: $accountName, category: $categoryName
        )
        return .result(dialog: dialog)
    }
}

struct AddSpokenIncomeIntent: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi entrata con Siri"
    static let description = IntentDescription("Registra un’entrata con domande guidate.")
    static let openAppWhenRun = false

    @Parameter(title: "Descrizione")
    var name: String?

    @Parameter(title: "Importo")
    var amount: Double?

    @Parameter(title: "Conto")
    var accountName: String?

    @Parameter(title: "Categoria")
    var categoryName: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dialog = try await SpokenTransaction.dialog(
            type: .entrata, name: $name, amount: $amount, account: $accountName, category: $categoryName
        )
        return .result(dialog: dialog)
    }
}

enum SpokenTransaction {
    @MainActor
    static func dialog(
        type: TransactionType,
        name: IntentParameter<String?>,
        amount: IntentParameter<Double?>,
        account: IntentParameter<String?>,
        category: IntentParameter<String?>
    ) async throws -> IntentDialog {
        guard SharedWriteAccessFlag.canWrite() else {
            return IntentDialog(stringLiteral: FullAccessGate.intentBlockedMessage)
        }
        let isIncome = type == .entrata
        guard let description = name.wrappedValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !description.isEmpty else {
            throw name.needsValueError(isIncome ? "Per cosa hai ricevuto questi soldi?" : "Per cosa hai speso?")
        }
        guard let value = amount.wrappedValue else {
            throw amount.needsValueError(isIncome ? "Quanto hai ricevuto?" : "Quanto hai speso?")
        }
        guard IntentAmount.isValid(value) else {
            throw amount.needsValueError("L'importo deve essere un numero positivo (max 1 miliardo)")
        }
        guard let context = IntentContainer.shared?.mainContext else {
            return "Il database non è disponibile. Apri l'app per risolvere il problema."
        }

        let accounts = try context.fetch(FetchDescriptor<Account>(predicate: #Predicate { !$0.isArchived }))
        guard !accounts.isEmpty else {
            return "Non hai conti attivi in Bucktrail. Aggiungine uno nell’app e riprova."
        }
        guard let accountName = account.wrappedValue else {
            throw account.needsValueError(isIncome ? "Su quale conto hai ricevuto i soldi?" : "Da che conto?")
        }
        guard let matchedName = Self.match(accountName, in: accounts.map(\.name)),
              let matchedAccount = accounts.first(where: { $0.name == matchedName }) else {
            throw account.needsValueError("Non trovo quel conto tra i tuoi. Prova a dire il nome esatto.")
        }

        let categories = try context.fetch(FetchDescriptor<Category>())
        let available = IntentCategoryMenu.allCategories(custom: categories.map(\.name))
        let chosenCategory: String
        if let categoryName = category.wrappedValue {
            guard let match = Self.match(categoryName, in: available, displayName: {
                IntentCategoryMenu.localizedCategoryName($0)
            }) else {
                throw category.needsValueError("Non esiste questa categoria. Prova a dirmene un’altra.")
            }
            chosenCategory = match
        } else if let proposal = await IntentCategoryMenu.remembered(for: description, type: type, context: context) {
            let question = String.localizedStringWithFormat(
                NSLocalizedString("memory_spoken_category_proposal", comment: ""),
                IntentCategoryMenu.localizedCategoryName(proposal)
            )
            throw category.needsValueError(IntentDialog(stringLiteral: question))
        } else if let suggestion = IntentCategoryMenu.suggested(
            for: description, context: context, available: Set(available)
        ) {
            chosenCategory = suggestion
        } else {
            throw category.needsValueError("In quale categoria?")
        }

        if isIncome {
            return try AddIncomeIntent.saveIncome(
                name: description, amount: value, account: matchedAccount, categoryName: chosenCategory,
                categories: categories, in: context
            )
        }
        return try AddExpenseIntent.saveExpense(
            name: description, amount: value, account: matchedAccount, categoryName: chosenCategory,
            categories: categories, in: context
        )
    }

    nonisolated static func match(
        _ spoken: String, in names: [String], displayName: (String) -> String = { $0 }
    ) -> String? {
        let input = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }
        let exact = names.filter { $0 == input }
        if exact.count == 1 { return exact.first }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        let matches = names.filter {
            $0.compare(input, options: options) == .orderedSame
                || displayName($0).compare(input, options: options) == .orderedSame
        }
        return matches.count == 1 ? matches.first : nil
    }
}
