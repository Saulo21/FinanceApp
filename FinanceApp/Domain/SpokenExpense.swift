import Foundation

/// Interpreta un gasto dicho de una vez, como "12 euros en Mercadona" o "doce con cincuenta en restaurantes".
struct SpokenExpense: Equatable {
    var cents: Int
    /// Categoría nombrada de forma expresa ("en ocio").
    var category: String?
    /// Categoría deducida del concepto ("gasolina" → Transporte).
    var hint: String?
    var name: String

    init?(_ text: String, categories: [String]) {
        let words = text.replacingOccurrences(of: "€", with: " € ")
            .split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!¡?¿\"")) }
            .filter { !$0.isEmpty }
        let keys = words.map(Self.fold)
        guard let amount = Self.amount(in: keys), amount.cents > 0 else { return nil }
        cents = amount.cents

        // Al quitar el importe, lo de delante y lo de detrás forman el concepto.
        var rest = Array(words[..<amount.range.lowerBound] + words[amount.range.upperBound...])
        for candidate in categories {
            if let range = Self.range(of: candidate, in: rest.map(Self.fold)) {
                category = candidate
                rest.removeSubrange(range)
                break
            }
        }
        while let first = rest.first, Self.fillers.contains(Self.fold(first)) { rest.removeFirst() }
        while let last = rest.last, Self.fillers.contains(Self.fold(last)) { rest.removeLast() }

        let concept = rest.joined(separator: " ")
        name = concept.prefix(1).uppercased() + concept.dropFirst()
        hint = rest.lazy.compactMap { Self.hints[Self.fold($0)] }.first { categories.contains($0) }
    }

    // MARK: - Categoría

    static let synonyms: [String: [String]] = [
        "Supermercado": ["súper", "supermercados", "compra"],
        "Restaurantes": ["restaurante", "cena", "bar", "cafetería"],
        "Transporte": ["gasolina", "taxi", "coche"],
        "Casa": ["hogar"],
        "Compras": ["ropa"],
        "Salud": ["farmacia", "médico"],
        "Suscripciones": ["suscripción"],
        "Otros": ["otro"],
    ]

    private static let hints: [String: String] = {
        var hints = [
            "mercadona": "Supermercado", "lidl": "Supermercado", "carrefour": "Supermercado",
            "cafe": "Restaurantes", "desayuno": "Restaurantes", "almuerzo": "Restaurantes",
            "gasolinera": "Transporte", "parking": "Transporte", "metro": "Transporte", "guagua": "Transporte",
            "autobus": "Transporte", "tren": "Transporte", "uber": "Transporte", "cabify": "Transporte",
            "alquiler": "Casa", "cine": "Ocio", "concierto": "Ocio", "dentista": "Salud",
            "netflix": "Suscripciones", "spotify": "Suscripciones",
        ]
        for (category, words) in synonyms { for word in words { hints[fold(word)] = category } }
        return hints
    }()

    /// Solo cuenta si va suelta: "en casa" es la categoría, pero "en Casa Pepe" es un sitio.
    private static func range(of category: String, in keys: [String]) -> Range<Int>? {
        let target = fold(category).split(separator: " ").map { stem(String($0)) }
        guard !target.isEmpty, keys.count >= target.count else { return nil }
        for start in 0...(keys.count - target.count) {
            let end = start + target.count
            // "La compra" es el súper, no la categoría Compras.
            guard keys[start..<end].map(stem) == target, hints[keys[start]] == nil || hints[keys[start]] == category else { continue }
            if (start == 0 || fillers.contains(keys[start - 1])) && (end == keys.count || fillers.contains(keys[end])) {
                return start..<end
            }
        }
        return nil
    }

    // MARK: - Importe

    private static func amount(in keys: [String]) -> (cents: Int, range: Range<Int>)? {
        var fallback: (cents: Int, range: Range<Int>)?
        var index = 0
        while index < keys.count {
            guard let number = number(in: keys, at: index) else { index += 1; continue }
            let isDigits = keys[index].first?.isNumber == true
            var end = number.end
            var cents = number.cents
            func word(_ position: Int) -> String { position < keys.count ? keys[position] : "" }

            if centWords.contains(word(end)) { return (cents / 100, index..<end + 1) }
            var hasUnit = euroWords.contains(word(end))
            if hasUnit { end += 1 }
            // "12 con 50", "12 euros y 50 céntimos", "12 coma 5"
            let link = word(end)
            if link == "con" || link == "coma" || (link == "y" && hasUnit),
               let extra = Self.number(in: keys, at: end + 1), extra.cents < 10_000, extra.cents % 100 == 0 {
                let value = extra.cents / 100
                cents += link == "coma" && value < 10 && keys[end + 1] != "0\(value)" ? value * 10 : value
                end = extra.end
                if centWords.contains(word(end)) || (!hasUnit && euroWords.contains(word(end))) { end += 1; hasUnit = true }
                if link != "y" { hasUnit = true }
            }
            if hasUnit { return (cents, index..<end) }
            // Sin "euros", "un" o "una" son artículos: "un café, 1,50".
            let isArticle = ["un", "una"].contains(keys[index]) && end == index + 1
            if !isArticle, fallback == nil || (isDigits && keys[fallback!.range.lowerBound].first?.isNumber != true) {
                fallback = (cents, index..<end)
            }
            index = end
        }
        return fallback
    }

    /// Un número en cifras o en palabras, en céntimos.
    private static func number(in keys: [String], at start: Int) -> (cents: Int, end: Int)? {
        guard start < keys.count else { return nil }
        if keys[start].first?.isNumber == true {
            guard keys[start].allSatisfy({ $0.isNumber || $0 == "," || $0 == "." }), let cents = Money.parse(keys[start]) else { return nil }
            return (cents, start + 1)
        }
        var total = 0, end = start
        while end < keys.count {
            if let value = numberWords[keys[end]] {
                total += value
            } else if keys[end] == "mil" {
                total = max(total, 1) * 1000
            } else if keys[end] == "y", end > start, total % 100 >= 30, total % 10 == 0,
                      end + 1 < keys.count, let unit = numberWords[keys[end + 1]], unit < 10 {
                // "treinta y cinco"
            } else { break }
            end += 1
        }
        return end > start && total < 100_000 ? (total * 100, end) : nil
    }

    private static let numberWords: [String: Int] = [
        "un": 1, "uno": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9,
        "diez": 10, "once": 11, "doce": 12, "trece": 13, "catorce": 14, "quince": 15, "dieciseis": 16, "diecisiete": 17,
        "dieciocho": 18, "diecinueve": 19, "veinte": 20, "veintiun": 21, "veintiuno": 21, "veintidos": 22, "veintitres": 23,
        "veinticuatro": 24, "veinticinco": 25, "veintiseis": 26, "veintisiete": 27, "veintiocho": 28, "veintinueve": 29,
        "treinta": 30, "cuarenta": 40, "cincuenta": 50, "sesenta": 60, "setenta": 70, "ochenta": 80, "noventa": 90,
        "cien": 100, "ciento": 100, "doscientos": 200, "trescientos": 300, "cuatrocientos": 400, "quinientos": 500,
        "seiscientos": 600, "setecientos": 700, "ochocientos": 800, "novecientos": 900,
    ]
    private static let euroWords: Set = ["€", "euro", "euros", "eur"]
    private static let centWords: Set = ["centimo", "centimos"]
    private static let fillers: Set = ["de", "del", "en", "por", "para", "a", "al", "el", "la", "los", "las", "un", "una", "y", "con",
                                       "gasto", "anade", "apunta", "he", "gastado", "pagado", "categoria"]

    private static func fold(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Money.locale)
    }

    private static func stem(_ word: String) -> String {
        if word.hasSuffix("ones") { return String(word.dropLast(2)) }
        return word.hasSuffix("s") ? String(word.dropLast()) : word
    }
}
