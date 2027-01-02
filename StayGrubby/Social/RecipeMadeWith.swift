import Foundation
import SwiftUI

// Recipe Components and Build a Dish (owner-approved January 1, 2027; RECIPE_COMPONENTS_PLAN.md).
// A Component is an ordinary Recipe marked `kind = "component"`: never a Dish, never ranked. A Recipe built
// from Components keeps its own full copy plus a short Made with list. `RecipeComponent` is an older code name
// for a section inside one Recipe; the app never calls a section a Component.

/// One line of a Recipe's Made with list. The server writes the credit name and turns a Component that can no
/// longer be found into a plain title.
nonisolated struct RecipeMadeWith: Codable, Equatable, Hashable, Identifiable, Sendable {
    var title: String
    var recipeID: UUID? = nil
    var revision: Int? = nil
    /// "1/2", "2"; nil is one batch.
    var batch: String? = nil
    var creatorName: String? = nil
    var id: String { recipeID?.uuidString ?? title }
    /// "½ batch · by Maria", or nil when there is nothing to add.
    var detail: String? {
        let parts = [batch.flatMap { ComponentBatch(stored: $0) }.map(\.label), creatorName.map { "by \($0)" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// How much of a Component a Dish uses.
nonisolated struct ComponentBatch: Hashable, Sendable {
    let numerator: Int
    let denominator: Int
    static let one = ComponentBatch(numerator: 1, denominator: 1)
    static let choices = [ComponentBatch(numerator: 1, denominator: 4), .init(numerator: 1, denominator: 2), one,
                          .init(numerator: 3, denominator: 2), .init(numerator: 2, denominator: 1), .init(numerator: 3, denominator: 1)]
    init(numerator: Int, denominator: Int) { self.numerator = numerator; self.denominator = denominator }
    init?(stored: String?) {
        guard let stored else { self = .one; return }
        let values = stored.split(separator: "/", omittingEmptySubsequences: false).map { Int($0) }
        guard (1...2).contains(values.count), let top = values[0], top > 0 else { return nil }
        guard values.count == 2 else { self.init(numerator: top, denominator: 1); return }
        guard let bottom = values[1], bottom > 0 else { return nil }
        self.init(numerator: top, denominator: bottom)
    }
    /// What the server stores; nil for one batch.
    var stored: String? { self == .one ? nil : denominator == 1 ? "\(numerator)" : "\(numerator)/\(denominator)" }
    var label: String {
        let amount = IngredientNumber(numerator, denominator)?.display ?? "\(numerator)/\(denominator)"
        return "\(amount) \(numerator > denominator ? "batches" : "batch")"
    }
}

/// A Component chosen for a Dish, pinned to the revision that was read.
nonisolated struct DishPart: Identifiable, Sendable {
    var id = UUID()
    var recipeID: UUID
    var revision: Int
    var content: RecipeContent
    var creatorName: String? = nil
    var batch = ComponentBatch.one
    var title: String { content.title }

    init(recipeID: UUID, revision: Int, content: RecipeContent, creatorName: String? = nil, batch: ComponentBatch = .one) {
        self.recipeID = recipeID; self.revision = revision; self.content = content; self.creatorName = creatorName; self.batch = batch
    }
    init(_ recipe: Recipe, batch: ComponentBatch = .one) {
        self.init(recipeID: recipe.id, revision: recipe.revision, content: recipe.content,
                  creatorName: recipe.isOwner ? nil : recipe.creator?.displayName, batch: batch)
    }
    var madeWith: RecipeMadeWith { .init(title: title, recipeID: recipeID, revision: revision, batch: batch.stored, creatorName: creatorName) }
    /// The Component at its chosen amount, from the app's one scaling engine. These lines become the saved
    /// Recipe, so the reader's "≈" mark is left off.
    var sections: [RecipeComponent] {
        RecipeScaling.content(content, from: batch.denominator, to: batch.numerator).orderedComponents.map { section in
            var section = section
            section.ingredients = section.ingredients.map { row in
                var row = row
                if row.quantity.hasPrefix("≈ ") { row.quantity.removeFirst(2) }
                return row
            }
            return section
        }
    }
}

/// Turns chosen Components into one Recipe draft. The app scales and checks every amount; the AI only orders
/// and merges the work, and `separate` needs no AI at all.
nonisolated enum DishComposer {
    enum Problem: Error, Equatable {
        case tooMuch, tooLong
        var message: String {
            switch self {
            case .tooMuch: "That’s more than one Recipe can hold (100 ingredients and 100 steps). Use fewer Components."
            case .tooLong: "That’s too much text to put together at once. Keep them as separate sections, or use fewer Components."
            }
        }
    }
    static let alsoTitle = "To finish"

    /// One section per Component, in the chosen order.
    static func separate(_ parts: [DishPart], also: String, base: RecipeContent) throws -> RecipeContent {
        var sections: [RecipeComponent] = []
        let extra = also.trimmingCharacters(in: .whitespacesAndNewlines)
        // One Recipe holds 20 sections; past that each Component becomes a single section.
        let split = parts.reduce(0) { $0 + $1.sections.count } + (extra.isEmpty ? 0 : 1) <= 20
        for part in parts {
            let own = part.sections
            if split {
                for section in own {
                    let name = section.title.flatMap { $0.isEmpty ? nil : $0 }
                    sections.append(copy([section], title: own.count > 1 ? [part.title, name].compactMap { $0 }.joined(separator: " · ") : part.title))
                }
            } else { sections.append(copy(own, title: part.title)) }
        }
        if !extra.isEmpty { sections.append(.init(title: alsoTitle, steps: [.init(instruction: String(extra.prefix(2000)))])) }
        var draft = base
        draft.components = sections.enumerated().map { index, section in var section = section; section.order = index; return section }
        if base.yield == nil, let first = parts.first {
            let yield = RecipeYield.parse(first.content.yield), count = yield.base * first.batch.numerator
            if yield.countsServings, yield.isStated, count % first.batch.denominator == 0 { draft.yield = yield.label(count / first.batch.denominator) }
        }
        draft.metadataOrigins = nil
        return try finished(draft, parts: parts)
    }

    /// The text sent to be put together: the Dish's name, each Component under its own name, then the cook's notes.
    static func prompt(_ parts: [DishPart], also: String, title: String) throws -> String {
        func clean(_ text: String) -> String { text.replacingOccurrences(of: "===", with: "") }
        var blocks = [clean(title)]
        for part in parts {
            blocks.append("=== \(clean(part.title)) ===\nIngredients:\n" + part.sections.flatMap(\.ingredients).map { clean($0.displayText) }.joined(separator: "\n")
                + "\nSteps:\n" + part.sections.flatMap(\.steps).map { clean($0.instruction) }.joined(separator: "\n"))
        }
        let extra = also.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty { blocks.append("=== Also ===\n" + clean(extra)) }
        let text = blocks.joined(separator: "\n\n")
        guard text.unicodeScalars.count <= RecipeImportValidation.maximumCharacters, text.utf8.count <= 32_000 else { throw Problem.tooLong }
        return text
    }

    /// The AI's order and wording on top of `base`. A rebuilt Recipe keeps its own name, photo, description and details.
    static func combined(_ ai: RecipeContent, parts: [DishPart], base: RecipeContent) throws -> RecipeContent {
        var draft = base
        draft.components = ai.components
        draft.description = base.description ?? ai.description
        draft.cuisine = base.cuisine ?? ai.cuisine
        draft.yield = ai.yield; draft.prepMinutes = ai.prepMinutes; draft.cookMinutes = ai.cookMinutes
        draft.elapsedMinutes = ai.elapsedMinutes; draft.metadataOrigins = ai.metadataOrigins
        return try finished(draft, parts: parts)
    }

    /// Component ingredient lines the draft is missing or changed. Empty means every amount came through.
    static func missing(from draft: RecipeContent, parts: [DishPart]) -> [String] {
        var found: [String: Int] = [:]
        for row in draft.orderedComponents.flatMap(\.ingredients) { found[key(row.displayText), default: 0] += 1 }
        return parts.flatMap(\.sections).flatMap(\.ingredients).map(\.displayText).filter { line in
            let key = key(line)
            guard let count = found[key], count > 0 else { return true }
            found[key] = count - 1
            return false
        }
    }
    /// A new Component holding copies of chosen sections of a Recipe; its source and original creator stay credited.
    static func component(from recipe: RecipeContent, sections: Set<UUID>) -> RecipeContent {
        let chosen = recipe.orderedComponents.filter { sections.contains($0.id) }
        let parts = chosen.enumerated().map { index, part in
            var part = copy([part], title: part.title ?? ""); part.order = index
            if part.title?.isEmpty == true { part.title = nil }
            return part
        }
        let lines = parts.flatMap(\.ingredients).map(\.displayText), diet = RecipeDietInference.derive(lines).map(\.rawValue).sorted()
        var content = RecipeContent(title: parts.count == 1 ? parts[0].title ?? "" : "", cuisine: recipe.cuisine, source: recipe.source,
                                    externalURL: recipe.externalURL, components: parts, originalCreator: recipe.originalCreator)
        content.sourceDetails = recipe.sourceDetails
        content.kind = RecipeContent.componentKind
        content.allergens = RecipeAllergenAssessment.derive(lines)
        content.dietary = diet.isEmpty ? nil : diet
        return content
    }
    /// Both sides read by the same parser an AI draft goes through, so only a real change differs.
    private static func key(_ line: String) -> String {
        let text = RecipeCreatorValidation.ingredientLine(RecipeTextNormalizer.item(line, kind: .ingredient))
        return RecipeImportValidation.normalized(IngredientParser.parse(text).ingredient().displayText)
    }
    private static func copy(_ sections: [RecipeComponent], title: String) -> RecipeComponent {
        // New row identities: the same Component can be in a Dish and in the library at once.
        .init(title: String(title.prefix(120)),
              ingredients: sections.flatMap(\.ingredients).enumerated().map { index, row in var row = row; row.id = UUID(); row.order = index; return row },
              steps: sections.flatMap(\.steps).enumerated().map { index, step in .init(order: index, instruction: step.instruction) })
    }
    private static func finished(_ draft: RecipeContent, parts: [DishPart]) throws -> RecipeContent {
        var draft = draft
        let sections = draft.orderedComponents, lines = sections.flatMap(\.ingredients).map(\.displayText)
        guard lines.count <= 100, sections.reduce(0, { $0 + $1.steps.count }) <= 100 else { throw Problem.tooMuch }
        draft.kind = nil
        draft.madeWith = parts.map(\.madeWith)
        draft.allergens = RecipeAllergenAssessment.derive(lines)
        let diet = RecipeDietInference.derive(lines).map(\.rawValue).sorted()
        draft.dietary = diet.isEmpty ? nil : diet
        return draft
    }
}

/// What changed between two versions of a Component, line by line.
nonisolated struct ComponentChanges: Equatable, Sendable {
    var removed: [String] = []
    var added: [String] = []
    var isEmpty: Bool { removed.isEmpty && added.isEmpty }
    init(from old: RecipeContent, to new: RecipeContent) {
        func lines(_ content: RecipeContent) -> [String] {
            content.orderedComponents.flatMap { $0.ingredients.map(\.displayText) } + content.orderedComponents.flatMap { $0.steps.map(\.instruction) }
        }
        let before = lines(old), after = lines(new)
        removed = before.filter { !after.contains($0) }
        added = after.filter { !before.contains($0) }
    }
}

// MARK: Describe It

/// What the AI may choose from: a name, whose it is, how often it is used and its main ingredients. Never an ID
/// or a person's name.
nonisolated struct ComponentCandidate: Encodable, Equatable, Sendable {
    let title: String
    let mine: Bool
    let uses: Int
    let ingredients: String
    init(_ entry: CookbookEntry) {
        func clean(_ text: String, _ limit: Int) -> String {
            var scalars = String.UnicodeScalarView()
            for scalar in text.unicodeScalars.prefix(limit) { scalars.append(CharacterSet.controlCharacters.contains(scalar) ? " " : scalar) }
            return String(scalars).trimmingCharacters(in: .whitespaces)
        }
        title = clean(entry.recipeTitle, 200); mine = entry.mine == true; uses = max(0, entry.uses ?? 0)
        ingredients = clean((entry.keyIngredients ?? []).joined(separator: ", "), 400)
    }
}
/// A few ways the Dish could go. `component` is a position in the candidates that were sent.
nonisolated struct DishIdeas: Decodable, Equatable, Sendable {
    struct Option: Decodable, Equatable, Sendable { var component: Int?; var name: String? }
    struct Part: Decodable, Equatable, Sendable { var label: String; var options: [Option] }
    struct Direction: Decodable, Equatable, Sendable { var title: String; var note: String; var parts: [Part] }
    var directions: [Direction]
}

nonisolated enum ComponentAsk: Sendable {
    /// Writes one building block from its name.
    case name(String)
    /// Puts chosen Components together in cooking order.
    case combine(String)
    /// Suggests directions from a description and the Components the database found.
    case ideas(String, [ComponentCandidate])
}
typealias ComponentAIRequest = @MainActor @Sendable (ComponentAsk) async throws -> Data
private struct ComponentAIRequestKey: EnvironmentKey { static let defaultValue: ComponentAIRequest? = nil }
extension EnvironmentValues {
    var componentAIRequest: ComponentAIRequest? { get { self[ComponentAIRequestKey.self] } set { self[ComponentAIRequestKey.self] = newValue } }
}

// MARK: Reading Components

@MainActor enum ComponentLibrary {
    static let describeLimit = 500
    /// Your own Components and the ones you can open, best first. `match` keeps only those sharing a word.
    static func find(_ query: String, match: Bool, request: SocialRequest) async throws -> [CookbookEntry] {
        var payload = SocialPayload(); payload.query = String(query.prefix(describeLimit)); payload.match = match
        return try JSONDecoder().decode(CookbookPage.self, from: await request("recipes", "components", payload)).entries.filter { !$0.recipeTitle.isEmpty }
    }
    static func current(_ id: UUID, request: SocialRequest) async throws -> Recipe {
        try await RecipeService.recipe("get", id: id, request: request)
    }
    /// The Component as it was at `revision`.
    static func version(_ id: UUID, revision: Int, request: SocialRequest) async throws -> RecipeContent {
        var payload = SocialPayload(); payload.recipeID = id; payload.expectedRevision = revision
        return try JSONDecoder().decode(RecipeRevisionContent.self, from: await request("recipes", "component_version", payload)).content
    }
    static func ideas(_ description: String, request: SocialRequest, ai: ComponentAIRequest) async throws -> (ideas: DishIdeas, candidates: [CookbookEntry]) {
        let candidates = Array(try await find(description, match: false, request: request).prefix(60))
        try Task.checkCancellation()
        let data = try await ai(.ideas(description, candidates.map(ComponentCandidate.init)))
        guard let ideas = try? JSONDecoder().decode(DishIdeas.self, from: data), !ideas.directions.isEmpty else { throw RecipeImportFailure.invalid }
        return (ideas, candidates)
    }
}
