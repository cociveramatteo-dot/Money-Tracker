import Foundation
import SwiftData

/// S-71s1 · Collega e scollega in blocco i movimenti dai conti durante import e Annulla.
///
/// Il setter `Transaction.account` (e la regola nullify di `delete`) fa aggiornare a SwiftData l'inversa
/// `Account.transactions` a ogni movimento: con decine di migliaia di movimenti il costo diventa quadratico.
/// Qui si fa un'unica assegnazione di `Account.transactions` per conto. Il risultato salvato è identico
/// (stesso conto per ogni movimento). Si usa solo dentro `ImportStoreActor`, sullo stesso `ModelContext`,
/// prima del `save()`: un `rollback()` annulla anche queste modifiche.
nonisolated struct TransactionAccountLinker {
    /// Un solo collegamento per movimento: se lo stesso movimento viene prenotato due volte vince l'ultimo,
    /// come accadeva con le assegnazioni dirette.
    private var pending: [(transaction: Transaction, account: Account?)] = []
    private var pendingIndex: [ObjectIdentifier: Int] = [:]

    /// Prenota il collegamento di `transaction` ad `account` (`nil` = nessun conto).
    mutating func link(_ transaction: Transaction, to account: Account?) {
        let key = ObjectIdentifier(transaction)
        if let index = pendingIndex[key] {
            pending[index].account = account
        } else {
            pendingIndex[key] = pending.count
            pending.append((transaction, account))
        }
    }

    /// Applica i collegamenti prenotati: prima toglie i movimenti dal conto attuale (un'assegnazione per conto),
    /// poi li aggiunge al conto di destinazione (un'assegnazione per conto).
    mutating func commit() {
        Self.unlink(pending.compactMap { entry in
            guard let current = entry.transaction.account, current !== entry.account else { return nil }
            return entry.transaction
        })
        var byAccount: [ObjectIdentifier: (account: Account, transactions: [Transaction])] = [:]
        for entry in pending {
            guard let account = entry.account, entry.transaction.account !== account else { continue }
            byAccount[ObjectIdentifier(account), default: (account, [])].transactions.append(entry.transaction)
        }
        for (_, group) in byAccount {
            group.account.transactions.append(contentsOf: group.transactions)
        }
        pending.removeAll()
        pendingIndex.removeAll()
    }

    /// Toglie i movimenti dai rispettivi conti con un'assegnazione per conto (dopo, `account == nil`).
    /// Da chiamare prima di `delete` di molti movimenti, per non pagare la regola nullify uno per uno.
    static func unlink(_ transactions: [Transaction]) {
        var byAccount: [ObjectIdentifier: (account: Account, ids: Set<ObjectIdentifier>)] = [:]
        for transaction in transactions {
            guard let account = transaction.account else { continue }
            byAccount[ObjectIdentifier(account), default: (account, [])].ids.insert(ObjectIdentifier(transaction))
        }
        for (_, entry) in byAccount {
            entry.account.transactions = entry.account.transactions.filter { !entry.ids.contains(ObjectIdentifier($0)) }
        }
    }
}
