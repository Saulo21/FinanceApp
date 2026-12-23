import Foundation
import SwiftData

/// Acceso a los datos, compartido por la interfaz, Siri y Atajos.
@MainActor
struct Store {
    let context: ModelContext

    static let container: ModelContainer = {
        #if DEBUG
        // `-demo` arranca con datos inventados que no se guardan.
        let demo = ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        let demo = false
        #endif
        do {
            let container = try makeContainer(inMemory: demo)
            let store = Store(context: container.mainContext)
            try store.prepare()
            #if DEBUG
            if demo { try store.addDemoData() }
            #endif
            return container
        } catch {
            fatalError("No se han podido abrir los datos: \(error)")
        }
    }()

    static var shared: Store { Store(context: container.mainContext) }

    static func makeContainer(inMemory: Bool) throws -> ModelContainer {
        // En el primer arranque la carpeta aún no existe y Core Data llena la consola de avisos.
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        return try ModelContainer(for: Expense.self, ExpenseCategory.self, PayPeriod.self,
                           Account.self, Transfer.self, RecurringTransfer.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory))
    }

    /// Crea las categorías y el primer mes si aún no existen.
    func prepare(now: Date = .now) throws {
        if try context.fetchCount(FetchDescriptor<ExpenseCategory>()) == 0 {
            for (index, item) in ExpenseCategory.defaults.enumerated() {
                context.insert(ExpenseCategory(name: item.name, symbol: item.symbol, sortOrder: index))
            }
        }
        if try context.fetchCount(FetchDescriptor<PayPeriod>()) == 0 {
            context.insert(PayPeriod(start: PeriodSummary.lastUsualPayday(before: now, calendar: .current)))
        }
        if try context.fetchCount(FetchDescriptor<Account>()) == 0 { addDefaultAccounts() }
        try context.save()
    }

    private func addDefaultAccounts() {
        let spending = Account(name: "Gastos", symbol: "creditcard", sortOrder: 0, isSpending: true)
        let salary = Account(name: "Nómina y ahorro", symbol: "building.columns", sortOrder: 1)
        let funds = Account(name: "Fondos indexados", symbol: "chart.line.uptrend.xyaxis", sortOrder: 2)
        let phone = Account(name: "Pago del móvil", symbol: "iphone", sortOrder: 3)
        [spending, salary, funds, phone].forEach(context.insert)
        [
            RecurringTransfer(name: "Nómina", symbol: "banknote", cents: 0, sortOrder: 0, fromID: nil, toID: salary.id),
            RecurringTransfer(name: "Traspaso a gastos", symbol: "arrow.right", cents: 100_000, sortOrder: 1, fromID: salary.id, toID: spending.id),
            RecurringTransfer(name: "Aportación a fondos", symbol: "chart.line.uptrend.xyaxis", cents: 0, sortOrder: 2, fromID: salary.id, toID: funds.id),
            RecurringTransfer(name: "Cuota del móvil", symbol: "iphone", cents: 0, sortOrder: 3, fromID: phone.id, toID: nil),
        ].forEach(context.insert)
    }

    /// Confirma un movimiento mensual; si ya lo estaba, lo deshace.
    func toggle(_ item: RecurringTransfer) throws {
        let start = try currentPeriod()?.start ?? .distantPast
        if let done = item.confirmation(in: try context.fetch(FetchDescriptor<Transfer>()), since: start) {
            context.delete(done)
        } else if item.cents > 0 {
            context.insert(Transfer(name: item.name, cents: item.cents, fromID: item.fromID, toID: item.toID, recurringID: item.id))
        }
        try context.save()
    }

    func categories() throws -> [ExpenseCategory] {
        try context.fetch(FetchDescriptor<ExpenseCategory>(sortBy: [SortDescriptor(\.sortOrder)]))
    }

    func currentPeriod(now: Date = .now) throws -> PayPeriod? {
        var query = FetchDescriptor<PayPeriod>(predicate: #Predicate { $0.start <= now },
                                               sortBy: [SortDescriptor(\.start, order: .reverse)])
        query.fetchLimit = 1
        return try context.fetch(query).first
    }

    func summary(now: Date = .now) throws -> PeriodSummary? {
        guard let period = try currentPeriod(now: now) else { return nil }
        let start = period.start
        let expenses = try context.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.date >= start && $0.date <= now }))
        return PeriodSummary(start: start, budget: period.budgetCents, spent: expenses.reduce(0) { $0 + $1.ownCents }, now: now)
    }

    /// Empieza un mes nuevo con el mismo tope que el anterior.
    func startPeriod(on date: Date = .now) throws {
        let day = Calendar.current.startOfDay(for: date)
        let current = try currentPeriod(now: date)
        if let current, Calendar.current.isDate(current.start, inSameDayAs: day) { return }
        context.insert(PayPeriod(start: day, budgetCents: current?.budgetCents ?? 100_000))
        try context.save()
    }

    @discardableResult
    func add(cents: Int, name: String = "", category: ExpenseCategory? = nil, source: Expense.Source) throws -> Expense {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let expense = Expense(name: name, cents: cents, category: try category ?? rememberedCategory(for: name), source: source)
        context.insert(expense)
        try context.save()
        return expense
    }

    /// Categoría que usaste la última vez en ese mismo comercio.
    func rememberedCategory(for name: String) throws -> ExpenseCategory? {
        let key = Self.normalized(name)
        guard !key.isEmpty else { return nil }
        return try context.fetch(FetchDescriptor<Expense>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
            .first { $0.category != nil && Self.normalized($0.name) == key }?.category
    }

    private static func normalized(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Money.locale)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    #if DEBUG
    private func addDemoData() throws {
        let categories = try categories()
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -19, to: calendar.startOfDay(for: .now))!
        try context.fetch(FetchDescriptor<PayPeriod>()).forEach { $0.start = start }
        let items: [(Int, String, Int, Int?, Expense.Source)] = [
            (0, "Mercadona", 3420, 0, .applePay), (0, "Cafetería Sol", 480, nil, .applePay), (1, "Cena con amigos", 2000, 1, .applePay),
            (2, "Gasolinera", 4200, 2, .applePay), (3, "", 950, 4, .siri), (6, "Zapatillas", 8990, 5, .manual),
            (9, "Compra grande", 15220, 0, .applePay), (14, "Alquiler de coche", 22740, 2, .manual),
        ]
        for (days, name, cents, category, source) in items {
            let date = calendar.date(byAdding: .day, value: -days, to: .now)!
            let shared = name == "Cena con amigos"
            let expense = Expense(date: date, name: name, cents: shared ? cents * 10 : cents, category: category.map { categories[$0] }, source: source)
            if shared { expense.split(among: 10); expense.receive(12_000) }
            context.insert(expense)
        }
        for (days, cents) in [(50, 91_500), (80, 87_000), (111, 112_000), (141, 94_000)] {
            let date = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: .now))!
            context.insert(PayPeriod(start: date))
            context.insert(Expense(date: date.addingTimeInterval(3600), name: "Gastos del mes", cents: cents, category: categories[8]))
        }
        try context.save()
        let expenses = try context.fetch(FetchDescriptor<Expense>())
        for account in try context.fetch(FetchDescriptor<Account>()) {
            account.setBalance([36_000, 845_000, 523_000, 4_500][account.sortOrder], expenses: expenses, transfers: [])
        }
        for item in try context.fetch(FetchDescriptor<RecurringTransfer>()) { item.cents = [0, 100_000, 20_000, 2_990][item.sortOrder] }
        try context.save()
    }
    #endif
}
