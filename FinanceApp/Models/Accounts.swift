import Foundation
import SwiftData

@Model
final class Account {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "creditcard"
    var sortOrder: Int = 0
    /// Cuenta de la que salen los gastos del mes.
    var isSpending: Bool = false
    /// Falso hasta que indicas cuánto dinero hay.
    var hasBalance: Bool = false
    /// Diferencia entre el saldo real y la suma de movimientos apuntados.
    /// Así, corregir el saldo no obliga a reconstruir el historial.
    var offsetCents: Int = 0

    init(name: String, symbol: String, sortOrder: Int, isSpending: Bool = false) {
        self.name = name
        self.symbol = symbol
        self.sortOrder = sortOrder
        self.isSpending = isSpending
    }

    /// Efecto neto en esta cuenta de todo lo apuntado.
    func flow(expenses: [Expense], transfers: [Transfer]) -> Int {
        var total = 0
        for transfer in transfers {
            if transfer.toID == id { total += transfer.cents }
            if transfer.fromID == id { total -= transfer.cents }
        }
        if isSpending { total -= expenses.reduce(0) { $0 + $1.paidCents - $1.receivedCents } }
        return total
    }

    func balance(expenses: [Expense], transfers: [Transfer]) -> Int {
        offsetCents + flow(expenses: expenses, transfers: transfers)
    }

    func setBalance(_ cents: Int, expenses: [Expense], transfers: [Transfer]) {
        offsetCents = cents - flow(expenses: expenses, transfers: transfers)
        hasBalance = true
    }
}

/// Dinero que cambia de cuenta. No es un gasto del mes.
/// Sin origen es un ingreso; sin destino, un cargo.
@Model
final class Transfer {
    var id: UUID = UUID()
    var date: Date = Date.now
    var name: String = ""
    var cents: Int = 0
    var fromID: UUID?
    var toID: UUID?
    var recurringID: UUID?

    init(date: Date = .now, name: String, cents: Int, fromID: UUID?, toID: UUID?, recurringID: UUID? = nil) {
        self.date = date
        self.name = name
        self.cents = cents
        self.fromID = fromID
        self.toID = toID
        self.recurringID = recurringID
    }
}

/// Movimiento que se repite cada mes y solo hay que confirmar.
@Model
final class RecurringTransfer {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "arrow.left.arrow.right"
    var cents: Int = 0
    var sortOrder: Int = 0
    var fromID: UUID?
    var toID: UUID?

    init(name: String, symbol: String, cents: Int, sortOrder: Int, fromID: UUID?, toID: UUID?) {
        self.name = name
        self.symbol = symbol
        self.cents = cents
        self.sortOrder = sortOrder
        self.fromID = fromID
        self.toID = toID
    }

    func confirmation(in transfers: [Transfer], since start: Date) -> Transfer? {
        transfers.first { $0.recurringID == id && $0.date >= start }
    }
}
