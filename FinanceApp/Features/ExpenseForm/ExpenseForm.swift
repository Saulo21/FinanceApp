import SwiftData
import SwiftUI

/// Alta y edición de un gasto.
struct ExpenseForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExpenseCategory.sortOrder) private var categories: [ExpenseCategory]

    private let expense: Expense?
    @State private var amount: AmountInput
    @State private var category: ExpenseCategory?
    @State private var name: String
    @State private var date: Date
    @State private var isShared: Bool
    @State private var people: Int
    @State private var confirmsDelete = false
    @State private var saveFailed = false
    @FocusState private var editsName: Bool

    init(expense: Expense? = nil) {
        self.expense = expense
        _amount = State(initialValue: AmountInput(cents: expense?.paidCents ?? 0))
        _category = State(initialValue: expense?.category)
        _name = State(initialValue: expense?.name ?? "")
        _date = State(initialValue: expense?.date ?? .now)
        _isShared = State(initialValue: expense?.isShared ?? false)
        _people = State(initialValue: max(2, expense?.peopleCount ?? 2))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text("\(amount.text) €")
                        .font(.system(size: 60, weight: .bold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(amount.cents == 0 ? Theme.muted : Theme.ink)
                        .accessibilityLabel("Importe: \(amount.text) euros")
                    categoryGrid
                    details
                    if !editsName { keypad }
                }
                .padding(.horizontal, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { saveButton }
            .navigationTitle(expense == nil ? "Nuevo gasto" : "Editar gasto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                if expense != nil {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Borrar", systemImage: "trash") { confirmsDelete = true }
                    }
                }
            }
            .confirmationDialog("¿Borrar este gasto?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Borrar", role: .destructive, action: delete)
            }
            .alert("No se ha podido guardar", isPresented: $saveFailed) {} message: { Text("Vuelve a intentarlo.") }
        }
    }

    private var categoryGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: 3), spacing: 8) {
            ForEach(categories) { item in
                let selected = category?.id == item.id
                Button { category = item } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.accent).frame(height: 22)
                        Text(item.name).font(.footnote.weight(.medium)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(selected ? Theme.tint : Theme.card, in: .rect(cornerRadius: 16))
                    .overlay { if selected { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.accent, lineWidth: 2) } }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var details: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Concepto", text: $name)
                    .focused($editsName).submitLabel(.done)
                    .onSubmit { if category == nil { category = try? Store(context: context).rememberedCategory(for: name) } }
                DatePicker("Fecha", selection: $date, in: ...Date.now, displayedComponents: .date).labelsHidden()
            }
            .frame(height: 48)
            Divider()
            Toggle("Compartido", isOn: $isShared.animation()).frame(height: 48)
            if isShared {
                Divider()
                Stepper(value: $people, in: 2...50) {
                    HStack {
                        Text("Entre \(people)")
                        Spacer()
                        Text("Tú: \(Money.full(Int((Double(amount.cents) / Double(people)).rounded())))").foregroundStyle(Theme.muted)
                    }
                }
                .frame(height: 48)
            }
        }
        .padding(.horizontal, 16)
        .background(Theme.card, in: .rect(cornerRadius: 18))
    }

    private var keypad: some View {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
            ForEach(1..<10) { digit in key { amount.press(digit) } label: { Text("\(digit)") } }
            key { amount.comma() } label: { Text(",") }.accessibilityLabel("Coma")
            key { amount.press(0) } label: { Text("0") }
            key { amount.delete() } label: { Image(systemName: "delete.left") }.accessibilityLabel("Borrar cifra")
        }
    }

    private func key(action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: action) {
            label().font(.title2.weight(.medium)).foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: isShared ? 38 : 48)
                .background(Theme.card, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private var saveButton: some View {
        Button(action: save) {
            Text("Guardar").font(.headline).foregroundStyle(Theme.onAccent)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Theme.accent, in: .capsule)
        }
        .disabled(amount.cents == 0)
        .opacity(amount.cents == 0 ? 0.45 : 1)
        .padding(.horizontal, 20).padding(.vertical, 8)
        .background(Theme.background)
    }

    private func save() {
        let target = expense ?? Expense(cents: amount.cents)
        let count = isShared ? people : 1
        // Solo se vuelve a repartir si cambia algo, para respetar una parte puesta a mano.
        if target.paidCents != amount.cents || target.peopleCount != count {
            target.paidCents = amount.cents
            target.split(among: count)
        }
        target.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        target.date = date
        target.category = category
        if expense == nil { context.insert(target) }
        commit()
    }

    private func delete() {
        if let expense { context.delete(expense) }
        commit()
    }

    private func commit() {
        do { try context.save(); dismiss() } catch { context.rollback(); saveFailed = true }
    }
}
