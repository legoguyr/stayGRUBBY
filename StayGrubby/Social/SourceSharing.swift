import Foundation
import SwiftData

/// A Dish and its Recipe are one Dish, so a Source set on one fills the other when that one has none
/// (owner-approved design, January 1, 2027). Neither ever replaces a Source that is already there.
@MainActor enum SourceSharing {
    /// The part of a Recipe that holds its Source, kept while the Recipe is still being formatted.
    nonisolated struct Carried: Codable, Equatable, Sendable {
        var source: String?
        var externalURL: String?
        var sourceDetails: RecipeSourceDetails?
        /// Nothing changes when the Recipe already names a Source.
        @MainActor func fill(_ content: inout RecipeContent) {
            guard RecipeSource.draft(content) == nil else { return }
            content.source = source; content.externalURL = externalURL; content.sourceDetails = sourceDetails
        }
    }
    static func carried(_ source: DishSourceDraft?) -> Carried? {
        guard let source else { return nil }
        var content = RecipeContent(); RecipeSource.apply(source, to: &content)
        return Carried(source: content.source, externalURL: content.externalURL, sourceDetails: content.sourceDetails)
    }
    /// Your Recipe was saved: its Dish takes the Source if it has none. A Sous Chef stays on the Recipe only.
    static func fillDish(_ id: UUID?, from content: RecipeContent, context: ModelContext) throws {
        guard let id, var source = RecipeSource.draft(content), !source.isSousChef,
              let dish = try context.fetch(FetchDescriptor<Dish>(predicate: #Predicate { $0.id == id })).first, dish.source == nil else { return }
        if source.type == .onlineRecipe, source.onlineWebsite.isEmpty { source.onlineWebsite = RecipeSource.host(source.onlineURL) ?? "" }
        let baseline = try SyncJournal.begin(context)
        do {
            DishSourceStore.apply(source, to: dish, context: context)
            try SyncJournal.stage(baseline, kind: "editDish", context: context)
            try context.save(); SyncJournal.didCommit(context)
        } catch { context.rollback(); throw error }
    }
    /// The Dish was edited: your Recipe of it takes the Source if it has none, as a normal new revision.
    /// Best effort. The Dish is already saved, and the Recipe's own editor can always set it.
    static func fillRecipe(of dishID: UUID, source: DishSourceDraft?, request: @escaping SocialRequest) async {
        guard let carried = carried(source) else { return }
        do {
            var lookup = SocialPayload(); lookup.dishID = dishID
            let response = try JSONDecoder().decode(DishRecipeResponse.self, from: await request("recipes", "dish", lookup))
            guard let recipe = response.recipe, recipe.isOwner, RecipeSource.draft(recipe.content) == nil else { return }
            var payload = SocialPayload(); payload.recipeID = recipe.id; payload.expectedRevision = recipe.revision; payload.visibility = recipe.visibility
            var content = recipe.content; carried.fill(&content); payload.recipe = content
            _ = try await request("recipes", "save", payload)
            PostRecipeRecovery.recipeChanged()
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
        } catch {}
    }
}
