import Foundation

/// What a Recipe makes, read from its saved yield text (TestFlight feedback, December 8, 2026).
///
/// Every Recipe can be scaled: a stated yield ("Serves 4", "4–6 servings", "Makes 24 cookies", "1 loaf")
/// gives the starting count; a missing or unreadable yield starts from `assumedServings`, which is shown as
/// a starting point the reader can change and is never saved or presented as the Recipe's own yield.
/// Read-only: the saved yield text is never rewritten.
nonisolated struct RecipeYield: Equatable, Sendable {
    /// Conventional starting point when a Recipe does not say how many it serves.
    static let assumedServings = 4
    static let range = 1...400

    /// The stated amount, or nil when the Recipe does not state one.
    let amount: IngredientQuantity?
    /// What is counted: "servings" for people/portions, otherwise the Recipe's own word ("cookies", "loaf").
    let noun: String
    /// A pan, tin or tray size ("9 × 9-inch tray"). Its numbers are dimensions, never a count: the Recipe
    /// makes one batch of that size, and scaling counts batches ("2 batches (9 × 9-inch tray)").
    var vessel: String? = nil

    var isStated: Bool { amount != nil }
    var countsServings: Bool { noun == "servings" }
    /// The selector's starting value: the stated (lower) amount as a whole number, else the assumption.
    var base: Int {
        guard let amount else { return Self.assumedServings }
        let value = Double(amount.lower.numerator) / Double(amount.lower.denominator)
        return min(max(Int(value.rounded()), Self.range.lowerBound), Self.range.upperBound)
    }
    /// A selector bound wide enough to triple a large batch, never below 1...100.
    var bounds: ClosedRange<Int> { 1...min(Self.range.upperBound, max(100, base * 4)) }

    static func parse(_ yield: String?) -> RecipeYield {
        let unstated = RecipeYield(amount: nil, noun: "servings")
        guard let yield else { return unstated }
        var text = yield.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty, text.count <= 100 else { return unstated }
        text = text.replacingOccurrences(of: #"^(?:yields?|makes|serves|servings|portions|feeds|for)\s*:?\s*"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"^(?:about|approximately|approx\.?|around|roughly|~|≈)\s*"#, with: "", options: .regularExpression)
        // "9 × 9-inch tray", "23cm tin", "9x13 pan": the leading numbers are dimensions, not nine servings.
        if Self.isVessel(text), let one = IngredientQuantity.parse("1") {
            let written = yield.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"^(?:(?:yields?|makes|serves|for)\s*:?\s*)?(?:one\s+|a\s+|1\s+)?"#, with: "", options: [.regularExpression, .caseInsensitive])
            return RecipeYield(amount: one, noun: "batch", vessel: written)
        }
        text = RecipeCreatorValidation.ingredientLine(text)
        guard let match = IngredientParser.capture("^(" + IngredientParser.amountPattern + #")(?:\s+(.*))?$"#, text, insensitive: true),
              let amount = IngredientQuantity.parse(match[0]), amount.lower.numerator > 0 else { return unstated }
        var noun = match.count > 1 ? match[1].trimmingCharacters(in: .whitespaces) : ""
        // A trailing note in brackets ("Serves 4 (9-inch pan)") describes the batch, not what is counted.
        noun = noun.replacingOccurrences(of: #"\s*\([^()]*\)\s*$"#, with: "", options: .regularExpression)
        noun = noun.replacingOccurrences(of: #"^(?:servings?|people|persons?|portions?|serves|plates?)\b.*$"#, with: "", options: .regularExpression)
        // "Serves 4" and "4" count servings; anything else keeps the Recipe's own word.
        return RecipeYield(amount: amount, noun: noun.isEmpty ? "servings" : noun)
    }

    /// Leading pan/tray dimensions: "9-inch", "9 inch", "23cm", "9x13", "9 × 9", "8 by 8".
    static let dimension = #"^(?:one\s+|a\s+|1\s+)?\d+(?:[.,]\d+)?\s*(?:(?:-|\s)?(?:inch(?:es)?|in\b\.?|cm\b|mm\b|centimet(?:er|re)s?\b)|["”]|(?:x|×|by)\s*\d)"#
    /// A length unit or a vessel word must be present, so "4 x 250 g burgers" still counts four burgers.
    static let lengthUnit = #"\d\s*(?:-|\s)?(?:inch(?:es)?|in\b|cm\b|mm\b|centimet)|\d\s*["”]"#
    static let vesselWord = #"\b(?:pans?|tins?|trays?|dish|skillet|sheets?|ramekins?|mou?lds?|springform|casserole|pie|tart|cake|bundt|loaf)\b"#
    static func isVessel(_ text: String) -> Bool {
        text.range(of: dimension, options: .regularExpression) != nil
            && (text.range(of: lengthUnit, options: .regularExpression) != nil || text.range(of: vesselWord, options: .regularExpression) != nil)
    }

    /// The yield line for a chosen count: "6 servings", "1 serving", "48 cookies", "2 batches (9 × 9-inch tray)".
    func label(_ count: Int) -> String {
        if let vessel { return "\(count == 1 ? "1 batch" : "\(count) batches") (\(vessel))" }
        if countsServings { return count == 1 ? "1 serving" : "\(count) servings" }
        return "\(count) \(count == 1 ? noun : RecipeYield.plural(noun))"
    }

    /// Simple English plural for a yield noun. Already-plural and multi-word nouns are left as written.
    static func plural(_ noun: String) -> String {
        guard !noun.contains(" "), noun.range(of: #"^[a-z]{2,}$"#, options: .regularExpression) != nil,
              !noun.hasSuffix("s") else { return noun }
        if noun.hasSuffix("f") { return String(noun.dropLast()) + "ves" }
        if noun.hasSuffix("y"), let before = noun.dropLast().last, !"aeiou".contains(before) { return String(noun.dropLast()) + "ies" }
        if noun.hasSuffix("ch") || noun.hasSuffix("sh") || noun.hasSuffix("x") { return noun + "es" }
        return noun + "s"
    }
}
