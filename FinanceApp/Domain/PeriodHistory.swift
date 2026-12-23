import Foundation

/// Gasto de un mes ya cerrado o en curso, para las gráficas.
struct PeriodTotal: Identifiable, Equatable {
    let start: Date
    let label: String
    let budget: Int
    let spent: Int
    let isCurrent: Bool

    var id: Date { start }
    var saved: Int { budget - spent }

    /// Meses de más antiguo a más reciente. Cada uno acaba donde empieza el siguiente.
    static func history(periods: [PayPeriod], expenses: [Expense], now: Date = .now, calendar: Calendar = .current) -> [PeriodTotal] {
        let sorted = periods.filter { $0.start <= now }.sorted { $0.start < $1.start }
        return sorted.enumerated().map { index, period in
            let isLast = index == sorted.count - 1
            let end = isLast ? Date.distantFuture : sorted[index + 1].start
            let spent = expenses.filter { $0.date >= period.start && $0.date < end }.reduce(0) { $0 + $1.ownCents }
            // El mes se nombra por donde acaba: del 23 de octubre al 24 de noviembre es noviembre.
            let close = PeriodSummary.payday(after: calendar.startOfDay(for: period.start), calendar: calendar)
            let label = close.formatted(.dateTime.month(.abbreviated).locale(Money.locale))
            return PeriodTotal(start: period.start, label: label, budget: period.budgetCents, spent: spent, isCurrent: isLast)
        }
    }
}

enum CSVExport {
    static func text(_ expenses: [Expense]) -> String {
        let header = "Fecha;Concepto;Categoría;Pagado;Tu gasto;Recibido"
        let rows = expenses.sorted { $0.date < $1.date }.map { expense in
            [expense.date.formatted(.iso8601.year().month().day()), quoted(expense.name), quoted(expense.category?.name ?? ""),
             amount(expense.paidCents), amount(expense.ownCents), amount(expense.receivedCents)].joined(separator: ";")
        }
        return ([header] + rows).joined(separator: "\n") + "\n"
    }

    private static func amount(_ cents: Int) -> String { "\(cents / 100),\(String(format: "%02d", cents % 100))" }
    private static func quoted(_ text: String) -> String { "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\"" }
}
