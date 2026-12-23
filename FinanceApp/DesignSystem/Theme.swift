import SwiftUI

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Theme {
    static let background = Color.adaptive(0xF1F3F4, 0x0B0F11)
    static let card = Color.adaptive(0xFFFFFF, 0x1A2023)
    static let ink = Color.adaptive(0x12181B, 0xF2F5F6)
    static let muted = Color.adaptive(0x58646A, 0xA3AFB4)
    static let accent = Color.adaptive(0x0B5F63, 0x6CC7C8)
    static let tint = Color.adaptive(0xDCECEC, 0x17383A)
    static let onAccent = Color.adaptive(0xFFFFFF, 0x0A2324)
    static let warning = Color.adaptive(0x9A4A00, 0xF5B273)

    // Cabecera de Inicio: igual en claro y en oscuro.
    static let hero = Color(hex: 0x07474B)
    static let heroTrack = Color(hex: 0x1C6266)
    static let heroSoft = Color(hex: 0xC4DEDD)
    static let mint = Color(hex: 0x8CE5C9)
    static let sun = Color(hex: 0xFFC27A)
}

struct IconBadge: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(Theme.accent)
            .frame(width: 40, height: 40)
            .background(Theme.tint, in: .rect(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}

/// Tarjeta blanca redondeada que agrupa contenido.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, padding)
            .background(Theme.card, in: .rect(cornerRadius: 22))
            .foregroundStyle(Theme.ink)
    }
}

struct ExpenseRow: View {
    let expense: Expense

    private var detail: String {
        let calendar = Calendar.current
        var day = expense.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Money.locale))
        if calendar.isDateInToday(expense.date) { day = "Hoy" }
        if calendar.isDateInYesterday(expense.date) { day = "Ayer" }
        if expense.isShared { return "\(day), pagaste \(Money.short(expense.paidCents))" }
        switch expense.source {
        case .manual: return day
        case .siri: return day + ", con Siri"
        case .applePay: return day + ", Apple Pay"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(symbol: expense.category?.symbol ?? "questionmark")
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title).fontWeight(.medium).lineLimit(1)
                if expense.category == nil {
                    Text("Toca para elegir categoría").font(.footnote).foregroundStyle(Theme.warning)
                } else {
                    Text(detail).font(.footnote).foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 8)
            Text(Money.full(expense.ownCents)).fontWeight(.semibold).monospacedDigit()
        }
        .foregroundStyle(Theme.ink)
        .frame(minHeight: 62)
        .contentShape(.rect)
    }
}
