import Foundation

/// The one deterministic serving-scaling engine for every Recipe: written, pasted, AI-drafted, saved, shared,
/// historical revisions and Cook snapshots (TestFlight feedback, December 8, 2026).
///
/// A reader-only projection: no provider call, no network, no write. Saved quantities, the saved yield and
/// Recipe revisions are never changed; scaled values exist only on screen until the owner edits and saves.
///
/// - Exact rational arithmetic (`IngredientNumber`), then rounding to amounts a cook can measure: eighths and
///   thirds for cups and spoons, quarters for counts ("1½ eggs"), whole pinches, whole grams from 10 up. A
///   rounded amount is marked "≈" so no false precision is shown.
/// - Ranges scale at both ends; decimals stay decimals; fractions stay fractions; units and descriptions stay.
/// - "to taste", "as needed", "per person" and similar amounts never scale. Method steps, times and
///   temperatures are never read.
/// - Older free-text ingredient lines ("2 large eggs, beaten") are read with the accepted parser; the words
///   after the amount are kept exactly as written.
nonisolated enum RecipeScaling {
    private static let fixed = #"(?i)\b(to taste|as needed|as required|if needed|per[- ]person|per[- ]serving|per[- ]portion|each serving)\b"#
    private static let approximatePrefixes = ["approximately ", "approx. ", "about ", "around ", "roughly ", "≈ ", "≈", "~"]

    /// Exact proportional quantity, or nil outside the supported bounds.
    static func scaled(_ quantity: IngredientQuantity, from base: Int, to target: Int) -> IngredientQuantity? {
        guard RecipeYield.range.contains(base), RecipeYield.range.contains(target) else { return nil }
        func scale(_ number: IngredientNumber) -> IngredientNumber? {
            let (n, overflowN) = number.numerator.multipliedReportingOverflow(by: target)
            let (d, overflowD) = number.denominator.multipliedReportingOverflow(by: base)
            guard !overflowN, !overflowD else { return nil }
            return IngredientNumber(n, d)
        }
        guard let low = scale(quantity.lower) else { return nil }
        if let upper = quantity.upper {
            guard let high = scale(upper) else { return nil }
            return .init(lower: low, upper: high)
        }
        return .init(lower: low)
    }

    /// The written quantity and any "about" wording in front of it.
    static func quantity(_ text: String) -> (prefix: String, value: IngredientQuantity)? {
        if let value = IngredientQuantity.parse(text) { return ("", value) }
        for prefix in approximatePrefixes where text.lowercased().hasPrefix(prefix) {
            if let value = IngredientQuantity.parse(String(text.dropFirst(prefix.count))) { return (String(text.prefix(prefix.count)), value) }
        }
        return nil
    }

    /// An older free-text line read as amount, unit and the remaining words exactly as written. Rows that
    /// already have a quantity or unit, and lines the accepted parser cannot read confidently, are unchanged.
    static func structured(_ row: RecipeIngredient) -> RecipeIngredient {
        guard row.quantity.isEmpty, row.unit.isEmpty else { return row }
        let line = RecipeCreatorValidation.ingredientLine(IngredientParser.trim(row.name))
        let parsed = IngredientParser.parse(line)
        guard parsed.confidence == .high, let amount = parsed.quantity,
              let match = IngredientParser.capture("^(" + IngredientParser.amountPattern + #")\s*(?:("# + IngredientUnit.pattern + #")\.?(?=\s)\s+(?:of\s+)?)?(\S.*)$"#, line, insensitive: true),
              IngredientQuantity.parse(match[0]) == amount else { return row }
        var copy = row
        copy.quantity = amount.canonical
        copy.unit = IngredientUnit.canonical(match[1]) ?? ""
        copy.name = match[2]
        return copy
    }

    static func ingredient(_ row: RecipeIngredient, from base: Int, to target: Int) -> RecipeIngredient {
        guard base != target,
              ![row.quantity, row.unit, row.name, row.preparation, row.note].contains(where: { $0.range(of: fixed, options: .regularExpression) != nil })
        else { return row }
        var copy = structured(row)
        guard let (prefix, written) = quantity(copy.quantity), written.lower.numerator > 0,
              let exact = scaled(written, from: base, to: target) else { return row }
        let decimal = copy.quantity.contains(".")
        let grid = KitchenGrid(unit: copy.unit, decimal: decimal)
        let low = grid.round(exact.lower), high = exact.upper.map(grid.round)
        let rounded = IngredientQuantity(lower: low, upper: high.flatMap { $0 == low ? nil : $0 })
        let approximate = low != exact.lower || high != exact.upper
        let text = decimal ? grid.decimal(rounded) : (approximate ? rounded.display : rounded.canonical)
        copy.quantity = (prefix.isEmpty ? (approximate ? "≈ " : "") : prefix) + text
        if copy.unit.isEmpty { copy.name = CountNoun.adjust(copy.name, from: written, to: rounded) }
        return copy
    }

    /// The Recipe as displayed for `target` servings starting from `base`. List markers left by older pastes
    /// are removed and older free-text lines are read into amount and words at every size, so the layout does
    /// not change as the reader adjusts servings.
    static func content(_ content: RecipeContent, from base: Int, to target: Int, yield: RecipeYield? = nil) -> RecipeContent {
        var copy = RecipeTextNormalizer.content(content)
        let scales = target != base && RecipeYield.range.contains(target)
        let parts = copy.orderedComponents.map { part in
            var part = part
            part.ingredients = part.ingredients.map { row in
                let shown = structured(row)
                return scales ? ingredient(shown, from: base, to: target) : shown
            }
            return part
        }
        if parts != copy.orderedComponents { copy.components = parts }
        if scales, let yield, yield.isStated { copy.yield = yield.label(target) }
        return copy
    }

    /// Convenience for the saved yield: nil `servings` shows the Recipe as written.
    static func content(_ content: RecipeContent, servings: Int?) -> RecipeContent {
        let yield = RecipeYield.parse(content.yield)
        return self.content(content, from: yield.base, to: servings ?? yield.base, yield: yield)
    }
}

/// Measurable amounts per unit. Exact quantities that already sit on the grid are kept exactly.
nonisolated struct KitchenGrid {
    let unit: String
    let decimal: Bool
    private var canonical: String { IngredientUnit.canonical(unit) ?? unit.lowercased() }
    private static let measures: Set<String> = ["cup", "tbsp", "tsp", "oz", "lb", "fl oz", "kg", "L"]
    private static let counts: Set<String> = ["clove", "bunch", "can", "package", "stick", "slice", "piece", "head", "sprig", ""]

    func round(_ value: IngredientNumber) -> IngredientNumber {
        let exact = Double(value.numerator) / Double(value.denominator)
        let denominators: [Int]
        switch canonical {
        case "pinch", "dash": return IngredientNumber(max(1, Int(exact.rounded())))!
        case "g" where exact >= 10, "mL" where exact >= 10: return IngredientNumber(Int(exact.rounded()))!
        case "g", "mL": denominators = decimal ? [10] : [2]
        case _ where decimal: denominators = [100]
        case _ where Self.measures.contains(canonical): denominators = [8, 3]
        case _ where Self.counts.contains(canonical): denominators = [4]
        default: denominators = [8, 3]
        }
        if denominators.contains(where: { $0 % value.denominator == 0 }) { return value }
        var best = value, distance = Double.infinity
        for denominator in denominators {
            let numerator = max(1, Int((exact * Double(denominator)).rounded()))
            let candidate = Double(numerator) / Double(denominator)
            if abs(candidate - exact) < distance - 1e-9, let number = IngredientNumber(numerator, denominator) { best = number; distance = abs(candidate - exact) }
        }
        return best
    }

    /// "2.25", "0.5": written decimals stay decimals, trailing zeros removed.
    func decimal(_ quantity: IngredientQuantity) -> String {
        func text(_ n: IngredientNumber) -> String {
            var value = Decimal(n.numerator) / Decimal(n.denominator), rounded = Decimal()
            NSDecimalRound(&rounded, &value, 2, .plain)
            return NSDecimalNumber(decimal: rounded).stringValue
        }
        return text(quantity.lower) + (quantity.upper.map { "-" + text($0) } ?? "")
    }
}

/// Singular/plural for counted ingredients without a unit ("1 egg" → "2 eggs", "2 lemons" → "1 lemon").
/// Only the final word changes, only across 1, and only for words that are plainly countable.
nonisolated enum CountNoun {
    private static let uncountable: Set<String> = ["salt", "water", "butter", "oil", "flour", "sugar", "garlic", "rice", "milk", "cream",
                                                    "yeast", "honey", "cheese", "ice", "stock", "broth", "vinegar", "juice", "zest", "parsley", "cilantro", "basil"]
    private static let irregular = ["leaf": "leaves", "loaf": "loaves", "tomato": "tomatoes", "potato": "potatoes", "mango": "mangoes",
                                    "peach": "peaches", "radish": "radishes", "chilli": "chillies", "chili": "chilies"]
    private static let singulars: [String: String] = {
        var map = Dictionary(uniqueKeysWithValues: irregular.map { ($1, $0) })
        for word in ["egg", "onion", "carrot", "lemon", "lime", "orange", "shallot", "apple", "banana", "pepper", "chile", "cucumber",
                     "zucchini", "tortilla", "bun", "roll", "fillet", "breast", "thigh", "avocado", "scallion", "eggplant", "pear",
                     "yolk", "white", "sheet", "date", "fig", "stalk", "rib", "drumstick", "wing", "sausage", "prawn", "scallop",
                     "cookie", "biscuit", "cracker", "bagel", "muffin", "pita", "chop", "steak"] {
            map[word + "s"] = word
        }
        return map
    }()

    static func adjust(_ name: String, from written: IngredientQuantity, to scaled: IngredientQuantity) -> String {
        func one(_ q: IngredientQuantity) -> Bool { q.upper == nil && q.lower.numerator <= q.lower.denominator }
        let wasOne = one(written), isOne = one(scaled)
        // The counted noun is the last word before any comma or parenthesis ("onion, chopped").
        let head = name.firstIndex(where: { $0 == "," || $0 == "(" }) ?? name.endIndex
        guard wasOne != isOne, let range = name[..<head].range(of: #"[A-Za-z]+(?=\s*$)"#, options: .regularExpression) else { return name }
        let word = String(name[range]), lower = word.lowercased()
        // Only a plain lowercase word, so names such as "Medjool" are untouched.
        guard word == lower, lower.count >= 3, !uncountable.contains(lower) else { return name }
        var replacement: String?
        if isOne { replacement = singulars[lower] }
        else if !lower.hasSuffix("s") {
            if let value = irregular[lower] { replacement = value }
            else if lower.hasSuffix("ch") || lower.hasSuffix("sh") || lower.hasSuffix("x") { replacement = lower + "es" }
            else if lower.hasSuffix("y"), let before = lower.dropLast().last, !"aeiou".contains(before) { replacement = String(lower.dropLast()) + "ies" }
            else { replacement = lower + "s" }
        }
        guard let replacement else { return name }
        return name.replacingCharacters(in: range, with: replacement)
    }
}
