import Foundation

/// The one place pasted list formatting is removed from Recipe text (TestFlight feedback, December 8, 2026).
///
/// Removes only leading list markers: bullets (• ◦ ▪ ‣ ⁃ ● ○ ■ □ ▢ ☐ ✓ ✔ ➤ ►, and - * – — · followed by a
/// space), numbered prefixes (`1.` `2)` `(3)`, and `Step 4:` on method lines) and checkboxes. Content,
/// quantities, order and paragraph boundaries stay as written. A hyphen or dash only counts as a marker
/// when a space follows it, so `-18°C`, `1-2`, `1/2`, `1.5` and `7 spice` are never touched; a number only
/// counts as a list number with `.` or `)` and a space after it.
///
/// Used by every entry path (Paste Ingredients, inline multi-line paste, Paste Recipe AI review, Continue
/// Manually, explicit Save) and by the reader, so Recipes saved before this cleanup display without
/// markers. Saved text changes only when the owner explicitly saves the Recipe.
nonisolated enum RecipeTextNormalizer {
    /// Glyph bullets may touch the text (`•2 eggs`); ASCII-like markers need a following space.
    private static let glyphBullet = #"[•◦▪▫‣⁃∙●○■□▢☐☑✓✔✗➤➢►▸▹◆◇❖→⇒]"#
    private static let spacedBullet = #"[-*–—·+>]"#
    private static let bullet = "^(?:\(glyphBullet)\\s*|\(spacedBullet)\\s+|\\[[ xX✓]?\\]\\s+)"
    private static let number = #"^(?:\(\d{1,3}\)|\d{1,3}[.)])\s+"#
    private static let step = #"^step\s*\d{1,3}\s*(?:[:.)\-–—]\s*|\s+)"#

    enum Kind { case ingredient, step }

    /// One list item with its leading markers removed. Never returns an empty string for non-empty input
    /// made only of markers: such a line is returned trimmed so nothing written disappears silently.
    static func item(_ raw: String, kind: Kind) -> String {
        let original = raw.trimmingCharacters(in: .whitespaces)
        var text = original
        // Nested forms ("- • 1. text") are removed one layer at a time, bounded.
        for _ in 0..<4 {
            var next = text.replacingOccurrences(of: bullet, with: "", options: .regularExpression)
            next = next.replacingOccurrences(of: number, with: "", options: .regularExpression)
            if kind == .step { next = next.replacingOccurrences(of: step, with: "", options: [.regularExpression, .caseInsensitive]) }
            next = next.trimmingCharacters(in: .whitespaces)
            if next == text { break }
            text = next
        }
        return text.isEmpty ? original : text
    }

    /// Multi-line text: each line is cleaned and blank lines (paragraph boundaries) are kept.
    static func text(_ raw: String, kind: Kind) -> String {
        raw.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces).isEmpty ? "" : item($0, kind: kind) }
            .joined(separator: "\n")
    }

    /// Whether a line starts with list formatting this normalizer removes.
    static func hasMarker(_ raw: String, kind: Kind) -> Bool { item(raw, kind: kind) != raw.trimmingCharacters(in: .whitespaces) }

    /// An ingredient row whose text still carries a list marker (older pastes and AI drafts). A freeform
    /// row is parsed again by the accepted single-line parser once its marker is gone; a structured row
    /// only loses the marker from its name.
    static func ingredient(_ row: RecipeIngredient) -> RecipeIngredient {
        let freeform = row.quantity.isEmpty && row.unit.isEmpty
        guard hasMarker(freeform ? row.name : row.quantity, kind: .ingredient) || (!freeform && hasMarker(row.name, kind: .ingredient) && !row.name.hasPrefix("(")) else { return row }
        var copy = row
        if freeform {
            let clean = item(row.name, kind: .ingredient)
            let parsed = IngredientParser.parse(RecipeCreatorValidation.ingredientLine(clean))
            if parsed.confidence == .high || parsed.confidence == .freeform {
                copy = parsed.ingredient(id: row.id, order: row.order)
                copy.preparation = [parsed.preparation, row.preparation].filter { !$0.isEmpty }.joined(separator: ", ")
                copy.note = [parsed.note, row.note].filter { !$0.isEmpty }.joined(separator: "; ")
            } else { copy.name = clean }
        } else {
            copy.quantity = item(row.quantity, kind: .ingredient)
            if hasMarker(row.name, kind: .ingredient) && !row.name.hasPrefix("(") { copy.name = item(row.name, kind: .ingredient) }
        }
        return copy
    }

    /// The whole Recipe: ingredient names and method text. Section titles, tips and metadata are unchanged.
    static func content(_ value: RecipeContent) -> RecipeContent {
        var copy = value
        let parts = value.orderedComponents.map { part in
            var part = part
            part.ingredients = part.ingredients.map(ingredient)
            part.steps = part.steps.map { step in var step = step; step.instruction = text(step.instruction, kind: .step); return step }
            return part
        }
        guard parts != value.orderedComponents else { return value }
        copy.components = parts
        return copy
    }
}
