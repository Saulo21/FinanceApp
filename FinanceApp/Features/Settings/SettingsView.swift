import AppIntents
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PayPeriod.start, order: .reverse) private var periods: [PayPeriod]
    @Query private var expenses: [Expense]
    @State private var export: URL?

    var body: some View {
        NavigationStack {
            Form {
                if let period = periods.first(where: { $0.start <= .now }) {
                    PeriodSection(period: period)
                }
                Section {
                    Button("He cobrado hoy") { try? Store(context: context).startPeriod(); dismiss() }
                } footer: {
                    Text("Empieza un mes nuevo con tu tope completo.")
                }
                Section {
                    Label("«Oye Siri, nuevo ticket en Mis finanzas»", systemImage: "mic")
                    ShortcutsLink()
                } header: {
                    Text("Siri")
                } footer: {
                    Text("Cuando te pregunte, dilo de una vez: «12 euros en Mercadona».")
                }
                if let export {
                    Section {
                        ShareLink("Exportar gastos", item: export)
                    } footer: {
                        Text("Un archivo CSV que puedes abrir en Numbers o Excel.")
                    }
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Hecho") { try? context.save(); dismiss() } } }
            .onDisappear { try? context.save() }
            .task {
                guard !expenses.isEmpty else { return }
                let file = URL.temporaryDirectory.appending(path: "Gastos.csv")
                // La marca inicial hace que Excel lea bien los acentos.
                if (try? Data(("\u{FEFF}" + CSVExport.text(expenses)).utf8).write(to: file)) != nil { export = file }
            }
        }
    }
}

private struct PeriodSection: View {
    @Bindable var period: PayPeriod

    var body: some View {
        Section("Tu mes") {
            DatePicker("Último cobro", selection: Binding(get: { period.start }, set: { period.start = Calendar.current.startOfDay(for: $0) }),
                       in: ...Date.now, displayedComponents: .date)
            Stepper(value: $period.budgetCents, in: 5000...1_000_000, step: 5000) {
                LabeledContent("Tope mensual", value: Money.short(period.budgetCents))
            }
        }
    }
}
