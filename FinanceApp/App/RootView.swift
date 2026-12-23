import SwiftUI

struct RootView: View {
    enum Tab: CaseIterable {
        case home, movements, analysis, accounts

        var title: String {
            switch self {
            case .home: "Inicio"
            case .movements: "Movimientos"
            case .analysis: "Análisis"
            case .accounts: "Cuentas"
            }
        }

        var symbol: String {
            switch self {
            case .home: "house"
            case .movements: "list.bullet"
            case .analysis: "chart.bar"
            case .accounts: "creditcard"
            }
        }
    }

    @State private var tab = Tab.home
    @State private var isAdding = false

    var body: some View {
        Group {
            switch tab {
            case .home: HomeView()
            case .movements: MovementsView()
            case .analysis: AnalysisView()
            case .accounts: AccountsView()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $isAdding) { ExpenseForm() }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Tab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 3) {
                            Image(systemName: item.symbol).font(.system(size: 19, weight: .medium))
                            Text(item.title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(tab == item ? Theme.accent : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(tab == item ? Theme.tint : .clear, in: .capsule)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            .padding(4)
            .background(Theme.card, in: .capsule)
            .shadow(color: .black.opacity(0.12), radius: 12, y: 5)

            Button { isAdding = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 25, weight: .medium))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 62, height: 62)
                    .background(Theme.accent, in: .circle)
            }
            .accessibilityLabel("Añadir gasto")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}
