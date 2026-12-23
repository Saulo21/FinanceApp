import Charts
import SwiftData
import SwiftUI

struct AnalysisView: View {
    @Query private var expenses: [Expense]
    @Query private var periods: [PayPeriod]

    private struct CategoryTotal: Identifiable {
        let name: String, symbol: String
        var cents: Int
        var id: String { name }
    }

    var body: some View {
        let history = PeriodTotal.history(periods: periods, expenses: expenses)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Análisis").font(.largeTitle.bold()).foregroundStyle(Theme.ink)
                chart(Array(history.suffix(6)))
                if let current = history.last { categories(current) }
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private func chart(_ totals: [PeriodTotal]) -> some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text("Gasto por mes").font(.headline)
                Spacer()
                Text("en euros").font(.footnote).foregroundStyle(Theme.muted)
            }
            Chart {
                ForEach(totals) { total in
                    BarMark(x: .value("Mes", total.start.ISO8601Format()), y: .value("Gasto", Double(total.spent) / 100), width: 40)
                        .foregroundStyle(total.isCurrent ? Theme.accent : Theme.accent.opacity(0.4))
                        .clipShape(.rect(topLeadingRadius: 6, topTrailingRadius: 6))
                        .annotation(position: .overlay, alignment: .bottom) {
                            if total.spent > 0 {
                                Text(Money.grouped(total.spent / 100)).font(.caption.weight(.semibold)).monospacedDigit().fixedSize()
                                    .foregroundStyle(total.isCurrent ? Theme.onAccent : Theme.ink).padding(.bottom, 4)
                            }
                        }
                        .accessibilityLabel(total.label)
                        .accessibilityValue(Money.short(total.spent))
                }
                if let budget = totals.last?.budget {
                    RuleMark(y: .value("Tope", Double(budget) / 100))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .foregroundStyle(Theme.warning)
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let key = value.as(String.self), let total = totals.first(where: { $0.start.ISO8601Format() == key }) {
                            Text(total.label).font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
            .frame(height: 150)
            .padding(.vertical, 12)
            if let budget = totals.last?.budget {
                Text("Línea discontinua: tu tope de \(Money.short(budget))").font(.footnote).foregroundStyle(Theme.warning)
            }
        }
    }

    private func categories(_ period: PeriodTotal) -> some View {
        let totals = categoryTotals(since: period.start)
        let largest = totals.first?.cents ?? 1
        return Card {
            HStack(alignment: .firstTextBaseline) {
                Text("Este mes").font(.headline)
                Spacer()
                Text(Money.short(period.spent)).font(.headline).monospacedDigit()
            }
            .padding(.bottom, 8)
            if totals.isEmpty { Text("Aún no hay gastos este mes.").foregroundStyle(Theme.muted) }
            ForEach(totals) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.symbol).foregroundStyle(Theme.accent).frame(width: 24)
                    Text(item.name).frame(width: 104, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                    GeometryReader { space in
                        Capsule().fill(Theme.accent)
                            .frame(width: max(6, space.size.width * Double(item.cents) / Double(max(1, largest))), height: 10)
                            .frame(maxHeight: .infinity)
                    }
                    Text(Money.full(item.cents)).fontWeight(.semibold).monospacedDigit().fixedSize()
                        .frame(minWidth: 72, alignment: .trailing)
                }
                .font(.subheadline)
                .frame(height: 38)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func categoryTotals(since start: Date) -> [CategoryTotal] {
        var totals: [String: CategoryTotal] = [:]
        for expense in expenses where expense.date >= start && expense.ownCents > 0 {
            let name = expense.category?.name ?? "Sin categoría"
            totals[name, default: CategoryTotal(name: name, symbol: expense.category?.symbol ?? "questionmark", cents: 0)].cents += expense.ownCents
        }
        return totals.values.sorted { ($0.cents, $1.name) > ($1.cents, $0.name) }
    }
}
