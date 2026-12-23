import SwiftData
import SwiftUI

struct AccountsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \RecurringTransfer.sortOrder) private var recurring: [RecurringTransfer]
    @Query private var transfers: [Transfer]
    @Query private var expenses: [Expense]
    @Query private var periods: [PayPeriod]
    @State private var editingAccount: Account?
    @State private var editingRecurring: RecurringTransfer?

    private var total: Int {
        accounts.filter(\.hasBalance).reduce(0) { $0 + $1.balance(expenses: expenses, transfers: transfers) }
    }

    var body: some View {
        let history = PeriodTotal.history(periods: periods, expenses: expenses)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Cuentas").font(.largeTitle.bold())
                VStack(alignment: .leading, spacing: 2) {
                    Text("En total").font(.subheadline).foregroundStyle(Theme.muted)
                    Text(Money.short(total)).font(.system(size: 44, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    if let last = history.dropLast().last, last.saved > 0 {
                        Text("El mes pasado ahorraste \(Text(Money.short(last.saved)).bold()) de tus gastos").font(.subheadline)
                    }
                }
                Card(padding: 2) {
                    ForEach(accounts) { account in
                        Button { editingAccount = account } label: { row(account) }.buttonStyle(.plain)
                        if account.id != accounts.last?.id { Divider() }
                    }
                }
                Text("Cada mes").font(.headline)
                Card(padding: 2) {
                    ForEach(recurring) { item in
                        recurringRow(item, since: history.last?.start ?? .distantPast)
                        if item.id != recurring.last?.id { Divider() }
                    }
                }
                Text("Toca una cuenta para corregir su saldo, o un movimiento para cambiar su importe.")
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
            .foregroundStyle(Theme.ink)
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $editingAccount) { account in
            AmountSheet(title: account.name, note: "¿Cuánto dinero hay ahora en esta cuenta?",
                        cents: account.hasBalance ? account.balance(expenses: expenses, transfers: transfers) : 0) {
                account.setBalance($0, expenses: expenses, transfers: transfers)
                try? context.save()
            }
        }
        .sheet(item: $editingRecurring) { item in
            AmountSheet(title: item.name, note: "Importe de cada mes. Los ya confirmados no cambian.", cents: item.cents) {
                item.cents = $0
                try? context.save()
            }
        }
    }

    private func row(_ account: Account) -> some View {
        HStack(spacing: 12) {
            IconBadge(symbol: account.symbol)
            Text(account.name).fontWeight(.medium)
            Spacer(minLength: 8)
            if account.hasBalance {
                Text(Money.short(account.balance(expenses: expenses, transfers: transfers))).fontWeight(.semibold).monospacedDigit()
            } else {
                Text("Poner saldo").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        }
        .frame(minHeight: 60)
        .contentShape(.rect)
    }

    private func recurringRow(_ item: RecurringTransfer, since start: Date) -> some View {
        let done = item.confirmation(in: transfers, since: start) != nil
        return HStack(spacing: 12) {
            Button { editingRecurring = item } label: {
                HStack(spacing: 12) {
                    IconBadge(symbol: item.symbol)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.8)
                        Text(item.cents > 0 ? Money.short(item.cents) : "Sin importe").font(.footnote).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            Button {
                if item.cents > 0 || done { try? Store(context: context).toggle(item) } else { editingRecurring = item }
            } label: {
                Group {
                    if done { Label("Hecho", systemImage: "checkmark") } else { Text(item.cents > 0 ? "Confirmar" : "Poner importe") }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(done ? Theme.muted : Theme.accent)
                .padding(.horizontal, 14).frame(height: 44)
                .background(done ? .clear : Theme.tint, in: .capsule)
                .contentShape(.capsule)
            }
            .accessibilityLabel(done ? "\(item.name), hecho. Toca para deshacer" : "Confirmar \(item.name)")
        }
        .buttonStyle(.plain)
        .frame(minHeight: 62)
    }
}

private struct AmountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let note: String
    let save: (Int) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(title: String, note: String, cents: Int, save: @escaping (Int) -> Void) {
        self.title = title
        self.note = note
        self.save = save
        _text = State(initialValue: cents == 0 ? "" : Money.full(cents).replacingOccurrences(of: " €", with: ""))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("0,00", text: $text).keyboardType(.decimalPad).font(.title.bold()).focused($focused)
                } footer: { Text(note) }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { if let cents = Money.parse(text) { save(cents); dismiss() } }.disabled(Money.parse(text) == nil)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }
}
