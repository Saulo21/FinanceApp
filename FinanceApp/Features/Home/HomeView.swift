import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query(sort: \PayPeriod.start, order: .reverse) private var periods: [PayPeriod]
    @State private var now = Date.now
    @State private var editing: Expense?
    @State private var showsSettings = false
    @State private var showsPending = false
    @State private var confirmsPayday = false

    private var summary: PeriodSummary? {
        guard let period = periods.first(where: { $0.start <= now }) else { return nil }
        let end = max(now, expenses.first?.date ?? now)
        let spent = expenses.filter { $0.date >= period.start && $0.date <= end }.reduce(0) { $0 + $1.ownCents }
        return PeriodSummary(start: period.start, budget: period.budgetCents, spent: spent, now: now)
    }

    private var pending: Int { expenses.reduce(0) { $0 + $1.pendingCents } }

    var body: some View {
        ScrollView {
            if let summary {
                VStack(spacing: 0) {
                    hero(summary)
                    VStack(alignment: .leading, spacing: 20) {
                        cards(summary).padding(.top, -34)
                        latest
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(alignment: .top) { Theme.hero.frame(height: 300).ignoresSafeArea() }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $editing) { ExpenseDetail(expense: $0) }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .sheet(isPresented: $showsPending) { PendingView() }
        .confirmationDialog("¿Has cobrado hoy?", isPresented: $confirmsPayday, titleVisibility: .visible) {
            Button("Sí, empezar mes nuevo") { try? Store(context: context).startPeriod(); now = .now }
        } message: {
            Text("Vuelves a tener tu tope completo. Lo que te haya sobrado cuenta como ahorro.")
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = .now } }
        .onChange(of: expenses.count) { now = .now }
    }

    private func hero(_ summary: PeriodSummary) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Text("\(shortDate(summary.start)) – \(shortDate(summary.nextPayday))").font(.callout.weight(.semibold))
                Button { showsSettings = true } label: {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .medium))
                        .frame(width: 44, height: 44).background(.white.opacity(0.12), in: .circle)
                }
                .accessibilityLabel("Ajustes")
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.bottom, 14)

            ZStack {
                MoneyArc(money: summary.moneyFraction, time: summary.timeFraction)
                VStack(spacing: 0) {
                    Text(summary.remaining < 0 ? "Te has pasado" : "Te quedan").foregroundStyle(Theme.heroSoft)
                    amount(abs(summary.remaining))
                    Text("de \(Money.short(summary.budget))").foregroundStyle(Theme.heroSoft)
                }
                .font(.callout.weight(.medium))
                .frame(width: 214)
            }
            .frame(height: 246, alignment: .top)
            .accessibilityElement(children: .combine)

            VStack(spacing: 3) {
                Text(daysText(summary.daysLeft)).fontWeight(.semibold)
                Text(paceText(summary)).foregroundStyle(summary.pace == .good ? Theme.mint : Theme.sun)
            }
            .font(.callout)
            .multilineTextAlignment(.center)

            if summary.daysLeft <= 5 {
                Button { confirmsPayday = true } label: {
                    Text("Ya he cobrado").font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.hero)
                        .padding(.horizontal, 22).frame(height: 44)
                        .background(Theme.mint, in: .capsule)
                }
                .padding(.top, 12)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.bottom, 52)
        .background(Theme.hero, in: .rect(bottomLeadingRadius: 40, bottomTrailingRadius: 40))
    }

    private func amount(_ cents: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(Money.grouped(cents / 100)).font(.system(size: 80, weight: .bold)).tracking(-3)
            Text(cents % 100 == 0 ? "€" : String(format: ",%02d €", cents % 100)).font(.system(size: 30, weight: .semibold))
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .frame(height: 88)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Money.short(cents))
    }

    private func cards(_ summary: PeriodSummary) -> some View {
        HStack(spacing: 12) {
            StatCard(symbol: "creditcard", label: "Puedes gastar", value: Money.whole(summary.perDay), note: "al día hasta cobrar", color: Theme.accent)
            if pending > 0 {
                Button(action: openPending) {
                    StatCard(symbol: "person.2", label: "Te deben", value: Money.short(pending), note: "de gastos compartidos", color: Theme.warning)
                }
                .buttonStyle(.plain)
            } else {
                StatCard(symbol: "chart.bar", label: "Has gastado", value: Money.short(summary.spent), note: "desde que cobraste", color: Theme.accent)
            }
        }
    }

    /// Con un solo gasto pendiente se abre directamente.
    private func openPending() {
        let items = expenses.filter { $0.pendingCents > 0 }
        if items.count == 1 { editing = items[0] } else { showsPending = true }
    }

    private var latest: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Últimos gastos").font(.headline)
            VStack(spacing: 0) {
                if expenses.isEmpty {
                    Text("Aún no hay gastos. Toca + para apuntar el primero.")
                        .foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 20)
                }
                ForEach(expenses.prefix(3)) { expense in
                    Button { editing = expense } label: { ExpenseRow(expense: expense) }.buttonStyle(.plain)
                    if expense.id != expenses.prefix(3).last?.id { Divider() }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 2)
            .background(Theme.card, in: .rect(cornerRadius: 22))
        }
        .foregroundStyle(Theme.ink)
    }

    private func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(Money.locale))
    }

    private func daysText(_ days: Int) -> String {
        switch days {
        case 0: "Ya te toca cobrar"
        case 1: "Queda 1 día para cobrar"
        default: "Quedan \(days) días para cobrar"
        }
    }

    private func paceText(_ summary: PeriodSummary) -> String {
        switch summary.pace {
        case .good: "Vas bien: \(Money.whole(summary.paceMargin)) por debajo de tu ritmo"
        case .tight: "Vas justo a tu ritmo"
        case .over: "Ojo: \(Money.whole(-summary.paceMargin)) por encima de tu ritmo"
        case .exceeded: "Has superado tu tope de \(Money.short(summary.budget))"
        }
    }
}

private struct StatCard: View {
    let symbol: String, label: String, value: String, note: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(label, systemImage: symbol).font(.footnote.weight(.semibold)).foregroundStyle(color)
            Text(value).font(.system(size: 28, weight: .bold)).foregroundStyle(Theme.ink).monospacedDigit()
            Text(note).font(.footnote).foregroundStyle(Theme.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Theme.card, in: .rect(cornerRadius: 22))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
        .accessibilityElement(children: .combine)
    }
}
