import AppIntents
import Foundation

enum ExpenseIntentError: Error, CustomLocalizedStringResourceConvertible {
    case invalidAmount

    var localizedStringResource: LocalizedStringResource { "No he entendido el importe del gasto." }
}

/// Para Siri: entiende el gasto dicho de una vez y solo pregunta lo que falte.
struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Añadir gasto"
    static let description = IntentDescription("Apunta un gasto dicho con naturalidad, como «12 euros en Mercadona».")

    @Parameter(title: "Gasto", description: "Por ejemplo, «12 euros en Mercadona».")
    var details: String?

    @Parameter(title: "Categoría")
    var category: CategoryEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Añadir gasto \(\.$details)") { \.$category }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        let categories = try store.categories()
        let names = categories.map(\.name)

        let question: IntentDialog = category == nil ? "¿Cuánto y en qué?" : "¿Cuánto?"
        var text = details ?? ""
        if text.isEmpty { text = try await $details.requestValue(question) }
        var spoken = SpokenExpense(text, categories: names)
        if spoken == nil {
            text = try await $details.requestValue("No he entendido el importe. Dime, por ejemplo, 12 euros en Mercadona.")
            spoken = SpokenExpense(text, categories: names)
        }
        guard let spoken else { throw ExpenseIntentError.invalidAmount }

        var match = categories.first { $0.id == category?.id } ?? categories.first { $0.name == spoken.category }
        if match == nil { match = try store.rememberedCategory(for: spoken.name) }
        if match == nil { match = categories.first { $0.name == spoken.hint } }
        if match == nil {
            let answer = try await $category.requestValue("¿En qué categoría?")
            match = categories.first { $0.id == answer.id }
        }

        try store.add(cents: spoken.cents, name: spoken.name, category: match, source: .siri)
        let remaining = try store.summary()?.remaining ?? 0
        let state = remaining >= 0 ? "Te quedan \(Money.short(remaining))." : "Te has pasado \(Money.short(-remaining))."
        return .result(dialog: "Apuntado: \(Money.short(spoken.cents)) en \(match?.name ?? "Sin categoría"). \(state)")
    }
}

/// Para la automatización de Atajos que salta al pagar con Apple Pay.
/// El importe llega como texto porque Atajos lo entrega con formato, por ejemplo "12,50 €".
struct RegisterPaymentIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar pago de Apple Pay"
    static let description = IntentDescription("Apunta un pago sin preguntar nada. Úsalo en una automatización de Atajos.")

    @Parameter(title: "Importe")
    var amount: String

    @Parameter(title: "Comercio")
    var merchant: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar pago de \(\.$amount) en \(\.$merchant)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let cents = Money.parse(amount), cents > 0 else { throw ExpenseIntentError.invalidAmount }
        let expense = try Store.shared.add(cents: cents, name: merchant ?? "", source: .applePay)
        return .result(dialog: "\(Money.short(cents)) en \(expense.category?.name ?? "Sin categoría")")
    }
}

struct FinanceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddExpenseIntent(), phrases: [
            // Con "gasto", Siri puede creer que es un pago y ofrecer solo apps de banco.
            "Nuevo ticket en \(.applicationName)",
            "Apunta un ticket en \(.applicationName)",
            "Anota en \(.applicationName)",
            "Registra en \(.applicationName)",
            "Apunta un gasto en \(.applicationName)",
            "Añade un gasto en \(.applicationName)",
            "Nuevo ticket de \(\.$category) en \(.applicationName)",
            "Apunta un gasto de \(\.$category) en \(.applicationName)",
            "Añade un gasto de \(\.$category) en \(.applicationName)",
        ], shortTitle: "Añadir gasto", systemImageName: "plus.circle")
    }
}
