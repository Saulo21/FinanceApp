import Foundation

/// Estado del mes en curso. El mes empieza al cobrar, no el día 1.
struct PeriodSummary: Equatable {
    static let usualPayday = 24

    let start: Date
    let nextPayday: Date
    let budget: Int
    let spent: Int
    let totalDays: Int
    let daysLeft: Int

    init(start: Date, budget: Int, spent: Int, now: Date = .now, calendar: Calendar = .current) {
        let first = calendar.startOfDay(for: start)
        let today = calendar.startOfDay(for: now)
        self.start = first
        self.budget = budget
        self.spent = spent
        nextPayday = Self.payday(after: first, calendar: calendar)
        totalDays = max(1, calendar.dateComponents([.day], from: first, to: nextPayday).day ?? 30)
        daysLeft = max(0, calendar.dateComponents([.day], from: today, to: nextPayday).day ?? 0)
    }

    var remaining: Int { budget - spent }
    var perDay: Int { max(0, remaining) / max(1, daysLeft) }
    var moneyFraction: Double { budget > 0 ? min(1, max(0, Double(remaining) / Double(budget))) : 0 }
    var timeFraction: Double { min(1, Double(daysLeft) / Double(totalDays)) }

    /// Positivo si llevas gastado menos de lo que tocaría a estas alturas.
    var paceMargin: Int { budget * max(0, totalDays - daysLeft) / totalDays - spent }

    enum Pace: Equatable { case good, tight, over, exceeded }

    var pace: Pace {
        if remaining < 0 { return .exceeded }
        if paceMargin >= 0 { return .good }
        // Un día de margen evita avisos el mismo día que cobras.
        return -paceMargin <= budget / totalDays ? .tight : .over
    }

    /// Próximo día 24, dejando al menos 15 días: cobrar el 23 no cierra el mes al día siguiente.
    static func payday(after start: Date, calendar: Calendar) -> Date {
        let earliest = calendar.date(byAdding: .day, value: 15, to: start) ?? start
        if calendar.component(.day, from: earliest) == usualPayday { return earliest }
        return calendar.nextDate(after: earliest, matching: DateComponents(day: usualPayday), matchingPolicy: .nextTime) ?? earliest
    }

    /// Último día 24 que ya ha pasado; es el punto de partida hasta que registres un cobro.
    static func lastUsualPayday(before now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        if calendar.component(.day, from: today) == usualPayday { return today }
        return calendar.nextDate(after: today, matching: DateComponents(day: usualPayday), matchingPolicy: .nextTime, direction: .backward) ?? today
    }
}
