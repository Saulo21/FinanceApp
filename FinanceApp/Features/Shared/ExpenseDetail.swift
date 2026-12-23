import SwiftData
import SwiftUI

/// Abre el reparto si el gasto es compartido, o la edición si no lo es.
struct ExpenseDetail: View {
    let expense: Expense
    @State private var showsSplit: Bool

    init(expense: Expense) {
        self.expense = expense
        _showsSplit = State(initialValue: expense.isShared)
    }

    var body: some View {
        if showsSplit {
            SharedExpenseView(expense: expense) { showsSplit = false }
        } else {
            ExpenseForm(expense: expense)
        }
    }
}

struct SharedExpenseView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var expense: Expense
    let edit: () -> Void

    private enum Prompt { case ownShare, received }
    @State private var prompt: Prompt?
    @State private var typed = ""
    @State private var confirmsClose = false

    private var owed: Int { expense.paidCents - expense.ownCents }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(expense.title).font(.largeTitle.bold()).foregroundStyle(Theme.ink)
                        Text(subtitle).foregroundStyle(Theme.muted)
                    }
                    Card(padding: 4) {
                        LabeledContent("Pagaste") { Text(Money.full(expense.paidCents)).fontWeight(.semibold).foregroundStyle(Theme.ink) }
                            .frame(height: 52)
                        Divider()
                        Stepper(value: Binding(get: { expense.peopleCount }, set: { expense.split(among: $0); save() }), in: 2...50) {
                            LabeledContent("¿Cuántos erais?") { Text("\(expense.peopleCount)").fontWeight(.bold).foregroundStyle(Theme.ink) }
                        }
                        .frame(height: 60)
                    }
                    ownShare
                    pending
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Editar", action: edit) }
            }
            .navigationBarTitleDisplayMode(.inline)
            .alert(prompt == .ownShare ? "¿Cuál es tu parte?" : "¿Cuánto te han enviado?",
                   isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }), presenting: prompt) { kind in
                TextField("Importe", text: $typed).keyboardType(.decimalPad)
                Button("Guardar") { apply(kind) }
                Button("Cancelar", role: .cancel) {}
            }
            .confirmationDialog("¿Dar por perdidos \(Money.short(expense.pendingCents))?", isPresented: $confirmsClose, titleVisibility: .visible) {
                Button("Sumarlos a mi gasto") { expense.closePending(); save() }
            }
        }
    }

    private var subtitle: String {
        let day = expense.date.formatted(.dateTime.day().month(.wide).locale(Money.locale))
        return [expense.category?.name, day].compactMap(\.self).joined(separator: ", ")
    }

    private var ownShare: some View {
        Button { ask(.ownShare) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text("Tu gasto real"); Spacer(); Image(systemName: "pencil") }
                Text(Money.full(expense.ownCents)).font(.system(size: 48, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                Text("Es lo único que cuenta en tu mes").font(.subheadline)
            }
            .foregroundStyle(.white)
            .padding(20)
            .background(Theme.hero, in: .rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Toca para cambiar tu parte")
    }

    @ViewBuilder private var pending: some View {
        if expense.pendingCents > 0 {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Te falta por recibir").font(.headline)
                        Spacer()
                        Text(Money.full(expense.pendingCents)).font(.title2.bold()).foregroundStyle(Theme.warning).monospacedDigit()
                    }
                    ProgressView(value: Double(expense.receivedCents), total: Double(max(1, owed))).tint(Theme.warning)
                    Text("Recibidos \(Money.short(expense.receivedCents)) de \(Money.short(owed))").font(.subheadline).foregroundStyle(Theme.muted)
                    let next = min(expense.shareCents, expense.pendingCents)
                    Button { expense.receive(next); save() } label: {
                        Text("Apuntar Bizum de \(Money.short(next))").font(.headline).foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 50).background(Theme.tint, in: .capsule)
                    }
                    Button { ask(.received) } label: {
                        Text("Otra cantidad").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent).frame(maxWidth: .infinity, minHeight: 32)
                    }
                }
                .buttonStyle(.plain)
            }
            Button { confirmsClose = true } label: {
                Text("No me van a pagar el resto").font(.subheadline).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, minHeight: 44)
            }
        } else {
            Card { Label("Nadie te debe nada", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
        }
    }

    private func ask(_ kind: Prompt) { typed = ""; prompt = kind }

    private func apply(_ kind: Prompt) {
        guard let cents = Money.parse(typed), cents >= 0 else { return }
        switch kind {
        case .ownShare: expense.setOwnShare(cents)
        case .received: expense.receive(cents)
        }
        save()
    }

    private func save() { try? context.save() }
}

/// Todos los gastos que aún te deben.
struct PendingView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var selected: Expense?

    var body: some View {
        NavigationStack {
            List(expenses.filter { $0.pendingCents > 0 }) { expense in
                Button { selected = expense } label: {
                    LabeledContent(expense.title) { Text(Money.full(expense.pendingCents)).foregroundStyle(Theme.warning).fontWeight(.semibold) }
                        .foregroundStyle(Theme.ink)
                }
            }
            .navigationTitle("Te deben")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
            .sheet(item: $selected) { ExpenseDetail(expense: $0) }
        }
    }
}
