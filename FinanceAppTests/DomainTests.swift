import Foundation
import SwiftData
import Testing
@testable import FinanceApp

private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}

struct MoneyTests {
    @Test(arguments: [("12,50 €", 1250), ("€12.50", 1250), ("12", 1200), ("12,5", 1250), ("0,05", 5), ("1.234,56 €", 123_456),
                      ("1,234.56", 123_456), ("1.234", 123_400), ("12,50\u{a0}€", 1250), ("EUR 7.90", 790), ("-3,00 €", -300)])
    func parses(text: String, cents: Int) { #expect(Money.parse(text) == cents) }

    @Test(arguments: ["", "€", "gratis", "1,2345"])
    func rejects(text: String) { #expect(Money.parse(text) == nil) }

    @Test func formats() {
        #expect(Money.full(123_405) == "1.234,05 €")
        #expect(Money.short(42_000) == "420 €")
        #expect(Money.full(-50) == "-0,50 €")
        #expect(Money.whole(3818) == "38 €")
        #expect(Money.cents(from: 19.99) == 1999)
    }

    @Test func keypad() {
        var input = AmountInput()
        input.press(0); input.press(1); input.press(2); input.comma(); input.comma(); input.press(5); input.press(0); input.press(9)
        #expect(input.text == "12,50")
        #expect(input.cents == 1250)
        input.delete(); input.delete(); input.delete()
        #expect(input.text == "12")
        #expect(AmountInput(cents: 1205).text == "12,05")
    }
}

struct PeriodTests {
    @Test func matchesTheDesign() {
        let summary = PeriodSummary(start: day(2026, 10, 23), budget: 100_000, spent: 58_000, now: day(2026, 11, 13))
        #expect(summary.remaining == 42_000)
        #expect(summary.daysLeft == 11)
        #expect(summary.totalDays == 32)
        #expect(Money.whole(summary.perDay) == "38 €")
        #expect(Money.whole(summary.paceMargin) == "76 €")
        #expect(summary.pace == .good)
    }

    @Test func paydayMovesWithTheActualStart() {
        for start in [day(2026, 12, 22), day(2026, 12, 24), day(2026, 12, 28)] {
            let next = PeriodSummary.payday(after: start, calendar: .current)
            #expect(Calendar.current.isDate(next, inSameDayAs: day(2027, 1, 24)))
        }
    }

    @Test func overspendingAndLatePayday() {
        let summary = PeriodSummary(start: day(2026, 10, 23), budget: 100_000, spent: 112_000, now: day(2026, 11, 26))
        #expect(summary.pace == .exceeded)
        #expect(summary.daysLeft == 0)
        #expect(summary.perDay == 0)
        #expect(summary.moneyFraction == 0)
    }

    @Test func spendingOnPaydayIsNotAnAlarm() {
        #expect(PeriodSummary(start: day(2026, 10, 23), budget: 100_000, spent: 2000, now: day(2026, 10, 23)).pace == .tight)
    }
}

@MainActor
struct StoreTests {
    // El contenedor debe seguir vivo mientras se use su contexto.
    let container: ModelContainer
    let store: Store

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        store = Store(context: container.mainContext)
        try store.prepare()
    }

    @Test func seedsOnlyOnce() throws {
        try store.prepare()
        #expect(try store.categories().count == 9)
        #expect(try store.context.fetchCount(FetchDescriptor<PayPeriod>()) == 1)
    }

    @Test func remembersTheCategoryOfAShop() throws {
        let food = try store.categories()[0]
        try store.add(cents: 1000, name: "Mercadona", category: food, source: .manual)
        #expect(try store.add(cents: 500, name: " MERCADONA ", source: .applePay).category?.name == "Supermercado")
        #expect(try store.add(cents: 500, name: "Otra tienda", source: .applePay).category == nil)
        #expect(try store.add(cents: 500, source: .applePay).category == nil)
    }

    @Test func onlyYourShareCounts() throws {
        let dinner = try store.add(cents: 20_000, name: "Cena", source: .applePay)
        dinner.ownCents = 2000
        dinner.receivedCents = 12_000
        #expect(try store.summary()?.spent == 2000)
        #expect(dinner.pendingCents == 6000)
    }

    @Test func payingStartsANewMonthWithTheSameBudget() throws {
        try store.context.fetch(FetchDescriptor<PayPeriod>()).forEach { $0.start = .now.addingTimeInterval(-30 * 86400); $0.budgetCents = 90_000 }
        try store.startPeriod()
        try store.startPeriod()
        #expect(try store.context.fetchCount(FetchDescriptor<PayPeriod>()) == 2)
        #expect(try store.summary()?.remaining == 90_000)
    }
}

@MainActor
struct IntentTests {
    /// Usa la base de datos real del simulador, así que borra lo que crea.
    @Test func applePayPaymentIsSavedWithTheRememberedCategory() async throws {
        let store = Store.shared
        let shop = "Comercio de prueba \(UUID().uuidString)"
        defer {
            let created = (try? store.context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.name == shop }))) ?? []
            created.forEach(store.context.delete)
            try? store.context.save()
        }
        let food = try store.categories()[0]
        try store.add(cents: 100, name: shop, category: food, source: .manual)

        let intent = RegisterPaymentIntent()
        intent.amount = "12,50 €"
        intent.merchant = shop
        _ = try await intent.perform()

        let saved = try store.context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.name == shop && $0.paidCents == 1250 }))
        #expect(saved.count == 1)
        #expect(saved.first?.source == .applePay)
        #expect(saved.first?.category?.id == food.id)
    }

    @Test func rejectsAnUnreadableAmount() async {
        let intent = RegisterPaymentIntent()
        intent.amount = "gratis"
        await #expect(throws: ExpenseIntentError.self) { _ = try await intent.perform() }
    }
}

@MainActor
struct SharedAndAccountsTests {
    let container: ModelContainer
    let store: Store

    init() throws {
        container = try Store.makeContainer(inMemory: true)
        store = Store(context: container.mainContext)
        try store.prepare()
    }

    @Test func dinnerForTen() throws {
        let dinner = try store.add(cents: 20_000, name: "Cena", source: .manual)
        dinner.split(among: 10)
        #expect(dinner.ownCents == 2000)
        #expect(dinner.pendingCents == 18_000)
        dinner.receive(12_000)
        #expect(dinner.pendingCents == 6000)
        dinner.closePending()
        #expect(dinner.ownCents == 8000)
        #expect(dinner.pendingCents == 0)
        dinner.receive(500)
        #expect(dinner.receivedCents == 12_000)
        dinner.split(among: 1)
        #expect(dinner.ownCents == 20_000)
        #expect(dinner.receivedCents == 0)
    }

    @Test func balanceFollowsMoneyThatReallyMoves() throws {
        let accounts = try store.context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.sortOrder)]))
        let spending = accounts[0], salary = accounts[1]
        func balance(_ account: Account) throws -> Int {
            account.balance(expenses: try store.context.fetch(FetchDescriptor<Expense>()), transfers: try store.context.fetch(FetchDescriptor<Transfer>()))
        }
        try store.add(cents: 5000, source: .manual)
        spending.setBalance(100_000, expenses: try store.context.fetch(FetchDescriptor<Expense>()), transfers: [])
        salary.setBalance(500_000, expenses: [], transfers: [])
        let dinner = try store.add(cents: 20_000, source: .manual)
        dinner.split(among: 10)
        #expect(try balance(spending) == 80_000)
        dinner.receive(2000)
        #expect(try balance(spending) == 82_000)

        let move = try #require(try store.context.fetch(FetchDescriptor<RecurringTransfer>()).first { $0.name == "Traspaso a gastos" })
        try store.toggle(move)
        #expect(try balance(spending) == 182_000)
        #expect(try balance(salary) == 400_000)
        #expect(try store.summary()?.spent == 7000)
        try store.toggle(move)
        #expect(try balance(spending) == 82_000)
    }

    @Test func historySplitsExpensesByPayday() throws {
        let periods = [PayPeriod(start: day(2026, 10, 23)), PayPeriod(start: day(2026, 11, 24))]
        let expenses = [Expense(date: day(2026, 11, 20), cents: 91_500), Expense(date: day(2026, 11, 25), cents: 1000)]
        let history = PeriodTotal.history(periods: periods, expenses: expenses, now: day(2026, 12, 1))
        #expect(history.map(\.spent) == [91_500, 1000])
        #expect(history.map(\.label) == ["nov", "dic"])
        #expect(history[0].saved == 8500)
    }

    @Test func exportsCSV() {
        let expense = Expense(date: day(2026, 12, 1), name: "Bar \"Sol\"; centro", cents: 1205)
        #expect(CSVExport.text([expense]).contains("2026-12-01;\"Bar \"\"Sol\"\"; centro\";\"\";12,05;12,05;0,00"))
    }
}

struct SpokenExpenseTests {
    private let categories = ExpenseCategory.defaults.map(\.name)

    @Test(arguments: [("12 euros en Mercadona", 1200), ("12,50 € en ocio", 1250), ("doce con cincuenta en ocio", 1250),
                      ("12 euros con 50", 1250), ("treinta y cinco euros", 3500), ("50 céntimos", 50), ("12 coma 5", 1250),
                      ("un café 1,50", 150), ("un euro", 100), ("mil doscientos euros", 120_000), ("ciento veinte euros y 5 céntimos", 12_005),
                      ("7 Eleven 3 euros", 300), ("12.", 1200), ("20 € y 30 céntimos", 2030)])
    func readsAmount(text: String, cents: Int) { #expect(SpokenExpense(text, categories: categories)?.cents == cents) }

    @Test(arguments: ["", "en Mercadona", "un café", "cero euros"])
    func rejects(text: String) { #expect(SpokenExpense(text, categories: categories) == nil) }

    @Test(arguments: [("12 euros en restaurante", "Restaurantes", nil, ""), ("12 euros en Mercadona", nil, "Supermercado", "Mercadona"),
                      ("40 euros de gasolina", nil, "Transporte", "Gasolina"), ("30 euros en Casa Pepe", nil, nil, "Casa Pepe"),
                      ("30 euros en casa", "Casa", nil, ""), ("15 euros en ocio en el Teatro Real", "Ocio", nil, "Teatro Real"),
                      ("cena con amigos 20 euros", nil, "Restaurantes", "Cena con amigos"), ("60 euros en la compra", nil, "Supermercado", "Compra"),
                      ("9 euros suscripción", "Suscripciones", nil, "")] as [(String, String?, String?, String)])
    func readsConcept(text: String, category: String?, hint: String?, name: String) throws {
        let spoken = try #require(SpokenExpense(text, categories: categories))
        #expect(spoken.category == category)
        #expect(spoken.name == name)
        if category == nil { #expect(spoken.hint == hint) }
    }
}
