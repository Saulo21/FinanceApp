import AppIntents
import Foundation

enum ExpenseIntentError: Error, CustomLocalizedStringResourceConvertible {
    case invalidAmount

    var localizedStringResource: LocalizedStringResource { "No he entendido el importe del gasto." }
}

/// Para Siri: pregunta lo que falte y confirma lo apuntado.
struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Añadir gasto"
    static let description = IntentDescription("Apunta un gasto con su importe y su categoría.")

    @Parameter(title: "Importe", requestValueDialog: "¿Cuánto?")
    var amount: Double

    @Parameter(title: "Categoría", requestValueDialog: "¿En qué categoría?")
    var category: CategoryEntity

    @Parameter(title: "Concepto")
    var name: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Añadir gasto de \(\.$amount) € en \(\.$category)") { \.$name }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let cents = Money.cents(from: amount), cents > 0 else { throw ExpenseIntentError.invalidAmount }
        let store = Store.shared
        let match = try store.categories().first { $0.id == category.id }
        try store.add(cents: cents, name: name ?? "", category: match, source: .siri)
        let remaining = try store.summary()?.remaining ?? 0
        let state = remaining >= 0 ? "Te quedan \(Money.short(remaining))." : "Te has pasado \(Money.short(-remaining))."
        return .result(dialog: "Apuntado: \(Money.short(cents)) en \(category.name). \(state)")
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
            "Añade un gasto en \(.applicationName)",
            "Apunta un gasto en \(.applicationName)",
            "Añade un gasto de \(\.$category) en \(.applicationName)",
            "Apunta un gasto de \(\.$category) en \(.applicationName)",
        ], shortTitle: "Añadir gasto", systemImageName: "plus.circle")
    }
}
