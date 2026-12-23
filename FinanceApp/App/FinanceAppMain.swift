import AppIntents
import SwiftData
import SwiftUI

@main
struct FinanceAppMain: App {
    init() { FinanceShortcuts.updateAppShortcutParameters() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.locale, Money.locale)
                .tint(Theme.accent)
        }
        .modelContainer(Store.container)
    }
}
