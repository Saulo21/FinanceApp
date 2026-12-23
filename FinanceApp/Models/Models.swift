import Foundation
import SwiftData

// Todos los campos tienen valor por defecto y las relaciones son opcionales:
// así los datos serán compatibles con iCloud cuando se active.

@Model
final class ExpenseCategory {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "shippingbox"
    var sortOrder: Int = 0
    @Relationship(deleteRule: .nullify, inverse: \Expense.category)
    var expenses: [Expense]? = []

    init(name: String, symbol: String, sortOrder: Int) {
        self.name = name
        self.symbol = symbol
        self.sortOrder = sortOrder
    }

    static let defaults: [(name: String, symbol: String)] = [
        ("Supermercado", "cart"), ("Restaurantes", "fork.knife"), ("Transporte", "car"),
        ("Casa", "house"), ("Ocio", "ticket"), ("Compras", "bag"),
        ("Salud", "heart"), ("Suscripciones", "arrow.triangle.2.circlepath"), ("Otros", "shippingbox"),
    ]
}

@Model
final class Expense {
    enum Source: String { case manual, siri, applePay }

    var id: UUID = UUID()
    var date: Date = Date.now
    var name: String = ""
    /// Lo que salió de la cuenta.
    var paidCents: Int = 0
    /// La parte que es gasto tuyo; menor que `paidCents` en los gastos compartidos.
    var ownCents: Int = 0
    /// Lo que ya te han devuelto por Bizum.
    var receivedCents: Int = 0
    /// Personas entre las que se repartió, contándote a ti.
    var peopleCount: Int = 1
    var sourceRaw: String = Source.manual.rawValue
    var category: ExpenseCategory?

    init(date: Date = .now, name: String = "", cents: Int, category: ExpenseCategory? = nil, source: Source = .manual) {
        self.date = date
        self.name = name
        self.paidCents = cents
        self.ownCents = cents
        self.category = category
        self.sourceRaw = source.rawValue
    }

    var source: Source { Source(rawValue: sourceRaw) ?? .manual }
    var pendingCents: Int { max(0, paidCents - ownCents - receivedCents) }
    var isShared: Bool { peopleCount > 1 }
    /// Lo que toca a cada uno.
    var shareCents: Int { Int((Double(paidCents) / Double(max(1, peopleCount))).rounded()) }

    func split(among people: Int) {
        peopleCount = max(1, people)
        setOwnShare(isShared ? shareCents : paidCents)
    }

    func setOwnShare(_ cents: Int) {
        ownCents = min(max(0, cents), paidCents)
        receivedCents = min(receivedCents, paidCents - ownCents)
    }

    func receive(_ cents: Int) { receivedCents += min(max(0, cents), pendingCents) }

    /// Lo que no te van a devolver pasa a ser gasto tuyo.
    func closePending() { ownCents += pendingCents }

    var title: String { name.isEmpty ? (category?.name ?? "Gasto") : name }
}

/// Un mes tuyo: arranca el día que cobras.
@Model
final class PayPeriod {
    var id: UUID = UUID()
    var start: Date = Date.now
    var budgetCents: Int = 100_000

    init(start: Date, budgetCents: Int = 100_000) {
        self.start = start
        self.budgetCents = budgetCents
    }
}
