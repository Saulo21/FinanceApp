import Foundation

/// El dinero se maneja siempre en céntimos enteros para evitar errores de redondeo.
enum Money {
    static let locale = Locale(identifier: "es_ES")

    /// "1.234,50 €"
    static func full(_ cents: Int) -> String {
        "\(cents < 0 ? "-" : "")\(grouped(abs(cents) / 100)),\(String(format: "%02d", abs(cents) % 100)) €"
    }

    /// Como `full`, pero sin decimales cuando son cero: "420 €".
    static func short(_ cents: Int) -> String {
        cents % 100 == 0 ? "\(cents < 0 ? "-" : "")\(grouped(abs(cents) / 100)) €" : full(cents)
    }

    /// Euros enteros, descartando los céntimos: "38 €".
    static func whole(_ cents: Int) -> String { short(cents / 100 * 100) }

    static func grouped(_ euros: Int) -> String {
        var digits = String(euros), result = ""
        while digits.count > 3 {
            result = "." + digits.suffix(3) + result
            digits.removeLast(3)
        }
        return digits + result
    }

    static func cents(from euros: Double) -> Int? {
        guard euros.isFinite, abs(euros) < 10_000_000 else { return nil }
        return Int((euros * 100).rounded())
    }

    /// Interpreta importes como "12,50 €", "€12.50", "1.234,56 €" o "1,234.56".
    static func parse(_ text: String) -> Int? {
        let clean = text.filter { ("0"..."9").contains($0) || $0 == "," || $0 == "." }
        guard clean.contains(where: \.isNumber) else { return nil }
        var euros = clean, decimals = ""
        if let index = clean.lastIndex(where: { $0 == "," || $0 == "." }) {
            let tail = clean[clean.index(after: index)...]
            let separators = clean.filter { !$0.isNumber }
            // Un único tipo de separador seguido de tres cifras es de miles: "1.234".
            let isThousands = tail.count == 3 && Set(separators).count == 1
            if !isThousands {
                guard tail.count <= 2 else { return nil }
                euros = String(clean[..<index])
                decimals = String(tail)
            }
        }
        euros.removeAll { !$0.isNumber }
        guard euros.count <= 7 else { return nil }
        let padded = decimals.padding(toLength: 2, withPad: "0", startingAt: 0)
        let value = (Int(euros) ?? 0) * 100 + (Int(padded) ?? 0)
        return text.contains("-") ? -value : value
    }
}

/// Texto que se va formando con el teclado numérico de la app.
struct AmountInput: Equatable {
    private(set) var text = "0"

    init(cents: Int = 0) {
        guard cents > 0 else { return }
        text = "\(cents / 100)"
        if cents % 100 != 0 { text += "," + String(format: "%02d", cents % 100) }
    }

    var cents: Int { Money.parse(text) ?? 0 }

    mutating func press(_ digit: Int) {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
        if parts.count == 2 {
            if parts[1].count < 2 { text += "\(digit)" }
        } else if text == "0" {
            text = "\(digit)"
        } else if text.count < 6 {
            text += "\(digit)"
        }
    }

    mutating func comma() { if !text.contains(",") { text += "," } }

    mutating func delete() { text = text.count > 1 ? String(text.dropLast()) : "0" }
}
