import Foundation
import SwiftUI

nonisolated enum RecipeImportFailure: String, Error {
    case unavailable, configuration, session, tooLong, invalid, timeout, rateLimited, quota, network
    static func server(status: Int, data: Data) -> Self {
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String:Any]
        let code = object?["code"] as? String
        if status == 401 || status == 403 { return .session }
        if code == "not_configured" { return .configuration }
        if code == "provider_quota" { return .quota }
        switch status { case 413: return .tooLong; case 429: return .rateLimited; case 504: return .timeout; case 422: return .invalid; default: return .unavailable }
    }
    var message: String {
        switch self {
        case .tooLong: "This recipe is too long to format automatically. Use up to 12,000 characters (32 KB), or continue manually."
        case .configuration: "Recipe formatting isn’t configured yet. Your recipe text is still here."
        case .session: "Please sign in again to format this recipe. Your recipe text is still here."
        case .network: "We couldn’t reach recipe formatting. Check your connection and try again. Your text is still here."
        case .invalid: "We couldn’t confidently format this recipe. Try again or continue manually. Your text is still here."
        case .rateLimited, .quota: "Cloud AI is taking a quick cooldown. Try again a little later, or add your recipe manually. Your text is safe."
        default: "Recipe formatting is temporarily unavailable. Your recipe text is still here. Try again or continue manually."
        }
    }
}
nonisolated struct RecipeImportResult: Equatable {
    var draft: RecipeDraft
    var warnings: [String]
    var provider: String
}
nonisolated enum RecipeImportValidation {
    static let maximumCharacters = 12_000
    static func input(_ raw: String) throws {
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw RecipeImportFailure.invalid }
        guard raw.count <= maximumCharacters, raw.utf8.count <= 32_000 else { throw RecipeImportFailure.tooLong }
    }
    static func normalized(_ value: String) -> String { value.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ") }
    static func decode(_ data: Data) throws -> RecipeExtraction {
        guard data.count <= 96_000, let object = try? JSONSerialization.jsonObject(with: data) as? [String:Any],
              Set(object.keys).isSubset(of: ["title","yield","source","components","metadata","editorialVersion","description"]),
              let parts = object["components"] as? [[String:Any]], parts.allSatisfy({ Set($0.keys).isSubset(of: ["title","ingredients","steps","after"]) }) else { throw RecipeImportFailure.invalid }
        do { return try JSONDecoder().decode(RecipeExtraction.self, from: data) } catch { throw RecipeImportFailure.invalid }
    }
    /// Structural review only; prose and editorial judgements belong to Gemini/user.
    static func review(_ value: RecipeExtraction, raw: String, dishTitle: String, provider: String) throws -> RecipeImportResult {
        try input(raw)
        guard value.editorialVersion.map({ (1...4).contains($0) }) ?? true,
              let value = RecipeCreatorValidation.construct(value) else { throw RecipeImportFailure.invalid }
        func excerpt(_ text: String, limit: Int, kind: String = "") throws -> String {
            let clean = IngredientParser.trim(text)
            guard !clean.isEmpty, clean.count <= limit,
                  clean.range(of: #"[\x00-\x08\x0B\x0C\x0E-\x1F]"#, options: .regularExpression) == nil else { throw RecipeImportFailure.invalid }
            return clean
        }
        func optional(_ text: String?, limit: Int, kind: String = "") throws -> String? {
            guard let text, !IngredientParser.trim(text).isEmpty else { return nil }; return try excerpt(text, limit: limit)
        }
        guard (1...20).contains(value.components.count) else { throw RecipeImportFailure.invalid }
        var count = 0
        let parts = try value.components.enumerated().map { i, part in
            guard part.ingredients.count <= 100, part.steps.count <= 100, !part.ingredients.isEmpty || !part.steps.isEmpty else { throw RecipeImportFailure.invalid }
            let ingredients = try part.ingredients.enumerated().map { n, text in
                // List markers ("- 2 tbsp") are formatting, not a negative amount; "-2" is still rejected.
                let line = RecipeTextNormalizer.item(try excerpt(text, limit: 500), kind: .ingredient)
                guard !RecipeCreatorValidation.invalidQuantity(line) else { throw RecipeImportFailure.invalid }
                return IngredientParser.parse(RecipeCreatorValidation.ingredientLine(line)).ingredient(id: UUID(), order: n)
            }
            let steps = try part.steps.enumerated().map { n, text in RecipeStep(order: n, instruction: RecipeTextNormalizer.text(try excerpt(text, limit: 2000, kind: "step"), kind: .step)) }
            count += ingredients.count + steps.count
            return RecipeComponent(title: try optional(part.title, limit: 120, kind: "title"), order: i, ingredients: ingredients, steps: steps)
        }
        guard count > 0, count <= 200, parts.flatMap(\.ingredients).count <= 100, parts.flatMap(\.steps).count <= 100 else { throw RecipeImportFailure.invalid }
        let metadata = value.metadata
        let origins: [String:String]? = metadata.map { m in ["yield":m.yield.origin.rawValue,"prepMinutes":m.prepMinutes.origin.rawValue,"cookMinutes":m.cookMinutes.origin.rawValue,"totalMinutes":m.totalMinutes.origin.rawValue,"cuisine":m.cuisine.origin.rawValue] }
        let assessment = metadata.map { RecipeAllergenAssessment.derive(parts.flatMap(\.ingredients).map(\.displayText), hints: $0.allergenHints) }
        var draft = RecipeContent(title: try optional(value.title, limit: 120) ?? (dishTitle.isEmpty ? "Recipe Draft" : dishTitle), description: value.description, cuisine: metadata?.cuisine.value, source: try optional(value.source, limit: 500), components: parts, yield: try metadata?.yield.value ?? optional(value.yield, limit: 100), prepMinutes: metadata?.prepMinutes.value, cookMinutes: metadata?.cookMinutes.value, elapsedMinutes: metadata?.totalMinutes.value, metadataOrigins: origins, allergens: assessment).preparedForSave()
        // Diet as written, suggested from ingredient evidence (never Kosher/Halal); editable before Save.
        let diet = RecipeDietInference.derive(parts.flatMap(\.ingredients).map(\.displayText))
        draft.dietTags = diet
        guard (try? JSONEncoder().encode(draft).count).map({ $0 <= 40_000 }) == true, draft.isValidDraft else { throw RecipeImportFailure.invalid }
        var warnings = ["Review the ingredients, section assignments and method against your original text before saving. AI drafts can miss or change information; review quantities, methods and allergens before Save."]
        if metadata != nil { warnings.append("Servings, times and cuisine may include suggestions or estimates. Review and edit before saving. Allergen information requires checking ingredient labels.") }
        if parts.flatMap(\.ingredients).contains(where: { $0.quantity.isEmpty }) { warnings.append("Some ingredients have no definite quantity. The original wording is preserved.") }
        if parts.flatMap(\.steps).isEmpty { warnings.append("No method was identified. Add the instructions you want to keep.") }
        if !diet.isEmpty { warnings.append("Diet was suggested from the ingredients as written. Check it in Details & source; product labels can change it.") }
        return RecipeImportResult(draft: draft, warnings: warnings, provider: provider)
    }
    static func manual(_ raw: String, dishTitle: String) -> RecipeImportResult {
        // Keep the ENTIRE original in editable method text; never pretend this is parsed output.
        // List markers are removed line by line; every line and paragraph break is kept.
        let raw = RecipeTextNormalizer.text(raw, kind: .step)
        return RecipeImportResult(draft: RecipeContent(title: dishTitle, components: [.init(steps: stride(from: 0, to: raw.count, by: 2000).enumerated().map { index, start in .init(order: index, instruction: String(raw.dropFirst(start).prefix(2000))) })]), warnings: ["Original text is in the method. Move ingredients into their sections using Paste Ingredients, and review before saving."], provider: "Manual")
    }
}

@MainActor protocol RecipeIntelligenceProvider {
    var identity: String { get }
    var isAvailable: Bool { get }
    func extract(_ raw: String) async throws -> RecipeExtraction
}
@MainActor struct GeminiRecipeIntelligenceProvider: RecipeIntelligenceProvider {
    let request: RecipeImportRequest?
    let identity = "Gemini"
    var isAvailable: Bool { request != nil }
    func extract(_ raw: String) async throws -> RecipeExtraction {
        guard let request else { throw RecipeImportFailure.unavailable }
        let data = try await request(raw)
        #if DEBUG
        RecipeIntelligenceDiagnostics.shared.stage = "decoding"
        #endif
        return try RecipeImportValidation.decode(data)
    }
}
@MainActor enum RecipeIntelligenceService {
    static let instructions = RecipeCreatorContract.providerInstructions
    static func format(_ raw: String, dishTitle: String, provider: any RecipeIntelligenceProvider) async throws -> RecipeImportResult {
        try RecipeImportValidation.input(raw)
        #if DEBUG
        RecipeIntelligenceDiagnostics.shared.provider = "None"
        RecipeIntelligenceDiagnostics.shared.result = "formatting"
        RecipeIntelligenceDiagnostics.shared.httpStatus = nil
        RecipeIntelligenceDiagnostics.shared.providerStatus = nil
        #endif
        guard provider.isAvailable else {
            #if DEBUG
            RecipeIntelligenceDiagnostics.shared.result = "unavailable"
            #endif
            throw RecipeImportFailure.unavailable
        }
        do {
            try Task.checkCancellation()
            #if DEBUG
            RecipeIntelligenceDiagnostics.shared.provider = provider.identity
            RecipeIntelligenceDiagnostics.shared.stage = "routing"
            RecipeIntelligenceDiagnostics.shared.timestamp = Date()
            #endif
            do {
                let extraction = try await provider.extract(raw)
                try Task.checkCancellation()
                #if DEBUG
                RecipeIntelligenceDiagnostics.shared.stage = "validation"
                #endif
                let result = try RecipeImportValidation.review(extraction, raw: raw, dishTitle: dishTitle, provider: provider.identity)
                #if DEBUG
                RecipeIntelligenceDiagnostics.shared.stage = "complete"
                RecipeIntelligenceDiagnostics.shared.result = "success"
                #endif
                return result
            } catch is CancellationError { throw CancellationError() }
            catch {
                try Task.checkCancellation()
                let failure = (error as? RecipeImportFailure) ?? RecipeImportFailure.network
                #if DEBUG
                if RecipeIntelligenceDiagnostics.shared.result == "Not attempted" || ["validation", "decoding"].contains(RecipeIntelligenceDiagnostics.shared.stage) { RecipeIntelligenceDiagnostics.shared.result = failure.rawValue }
                #endif
                throw failure
            }
        }
    }
}
typealias RecipeImportRequest = @MainActor @Sendable (String) async throws -> Data
private struct RecipeImportRequestKey: EnvironmentKey { static let defaultValue: RecipeImportRequest? = nil }
extension EnvironmentValues {
    var recipeImportRequest: RecipeImportRequest? { get { self[RecipeImportRequestKey.self] } set { self[RecipeImportRequestKey.self] = newValue } }
}
