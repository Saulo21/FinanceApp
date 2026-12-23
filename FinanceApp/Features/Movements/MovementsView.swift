import SwiftData
import SwiftUI

struct MovementsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @State private var search = ""
    @State private var editing: Expense?

    private var days: [(day: Date, items: [Expense])] {
        let found = search.isEmpty ? expenses : expenses.filter {
            $0.name.localizedStandardContains(search) || ($0.category?.name ?? "").localizedStandardContains(search)
        }
        return Dictionary(grouping: found) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(days, id: \.day) { group in
                    Section {
                        ForEach(group.items) { expense in
                            Button { editing = expense } label: { ExpenseRow(expense: expense) }
                                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                                .listRowBackground(Theme.card)
                                .swipeActions {
                                    Button("Borrar", role: .destructive) { context.delete(expense); try? context.save() }
                                }
                        }
                    } header: {
                        HStack {
                            Text(group.day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Money.locale)))
                            Spacer()
                            Text(Money.full(group.items.reduce(0) { $0 + $1.ownCents })).monospacedDigit()
                        }
                        .textCase(nil)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .overlay {
                if days.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "Aún no hay gastos" : "Sin resultados", systemImage: "list.bullet")
                }
            }
            .navigationTitle("Movimientos")
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Comercio o categoría")
            .sheet(item: $editing) { ExpenseDetail(expense: $0) }
        }
    }
}
