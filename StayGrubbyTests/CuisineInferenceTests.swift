import Foundation
import Testing
@testable import StayGrubby

@MainActor struct CuisineInferenceTests {
    @Test(arguments: [
        ("Pasta alla Norma", "italian"), ("Spaghetti Carbonara", "italian"), ("Cacio e Pepe", "italian"),
        ("Margherita Pizza", "italian"), ("Mushroom Risotto", "italian"), ("Chicken Tikka Masala", "indian"),
        ("Thai Green Curry", "thai"), ("Pad Thai", "thai"), ("Beef Pho", "vietnamese"), ("Banh Mi", "vietnamese"),
        ("Fish Tacos", "mexican"), ("Chicken Enchiladas", "mexican"), ("Shakshuka", "israeli"),
        ("Hummus Bowl", "middle-eastern"), ("Bibimbap", "korean"), ("Korean Fried Chicken", "korean"),
        ("Tonkotsu Ramen", "japanese"), ("Pork Dumplings", "chinese"), ("Kung Pao Chicken", "chinese"),
        ("Coq au Vin", "french"), ("French Toast", "french"), ("French Dip", "american"), ("Japanese Curry", "japanese"), ("Kimchi Fried Rice", "korean"), ("Fried Rice", "chinese"), ("Curry", "indian"), ("Smash Burger", "american"),
        ("Shrimp and Grits", "southern-soul-food"), ("Chicken Gumbo", "cajun-creole"), ("Paella", "spanish"),
        ("Moussaka", "greek"), ("Lamb Tagine", "moroccan"), ("Jollof Rice", "west-african"), ("Chicken Adobo", "filipino"),
        ("Nasi Goreng", "indonesian"), ("Laksa", "malaysian"), ("Doro Wat", "ethiopian"), ("Jerk Chicken", "caribbean"),
        ("Étouffée", "cajun-creole"), ("Za'atar Chicken", "middle-eastern"), ("katsu curry", "japanese"),
        ("Ghormeh Sabzi", "persian"), ("Pierogi", "eastern-european"), ("Wiener Schnitzel", "german"),
        ("Shepherd's Pie", "british-irish"), ("Feijoada", "brazilian"), ("Pastel de Nata", "portuguese"), ("Arepas", "latin-american")
    ])
    func suggestsObviousCuisines(_ name: String, _ id: String) {
        #expect(CuisineInference.suggestion(for: name)?.id == id)
    }

    @Test(arguments: ["Dish 0", "Apple Cake", "Lemon Chicken Thighs", "Roast Lamb", "Soup", "", "   ", "Mom's Special"])
    func staysQuietWithoutEvidence(_ name: String) {
        #expect(CuisineInference.suggestion(for: name) == nil)
    }

    @Test(arguments: [
        ("Korean Tacos", ["korean"]), ("Korean BBQ Tacos", ["korean"]), ("Birria Ramen", ["mexican", "japanese"]),
        ("Thai Green Curry", ["thai"]), ("Japanese Curry", ["japanese"]), ("Kimchi Fried Rice", ["korean"]),
        ("Sushi Burrito", ["japanese"]), ("Butter Chicken Pizza", ["italian", "indian"]),
        // December 17, 2026: a word in the name is a hint, and shared dishes count under each tradition.
        ("Braised Short Ribs", ["jewish", "french"]), ("Brisket", ["american", "jewish"]), ("Tuna Tostadas", ["mexican"]),
        ("Fish Tacos", ["mexican"]), ("Poke Bowl", ["hawaiian"]), ("Latkes", ["jewish", "eastern-european"]),
        ("Matzo Ball Soup", ["jewish"]), ("Chicken Fajitas", ["mexican", "tex-mex"]), ("Lomo Saltado", ["peruvian"])
    ])
    func fusionNamesCountUnderEveryNamedCuisine(_ name: String, _ ids: [String]) {
        #expect(Set(CuisineInference.suggestions(for: name).map(\.id)) == Set(ids))
    }

    @Test func weakWordsAreLexiconPhrases() {
        #expect(CuisineInference.weakPhrases.allSatisfy { CuisineInference.lexicon[$0] != nil })
    }

    @Test func suggestionsAreCatalogCuisinesAndPhrasesAreUnique() {
        let ids = Set(CuisineCatalog.predefined.map(\.id))
        #expect(CuisineInference.entries.allSatisfy { ids.contains($0.1) })
        let pairs = CuisineInference.entries.map { "\($0.0)|\($0.1)" }
        #expect(Set(pairs).count == pairs.count)                     // A phrase may list several cuisines, once each.
        let phrases = CuisineInference.entries.map(\.0)
        #expect(phrases.allSatisfy { CuisineCatalog.key($0).lowercased() == $0 })
    }

    @Test func filterUsesUserCuisineFirstAndInfersOnlyWhenUnset() throws {
        let f = try CookingReRankingWorkflowTests().fixture(0)
        defer { withExtendedLifetime(f) {} }
        func cook(_ name: String) throws -> CookingAttempt {
            var draft = CookingDraft(); draft.dishName = name
            var session = RankingEngine(itemID: UUID(), orderedIDs: f.list.orderedItems.map(\.id), reaction: .fine)
            while session.nextOpponent != nil { session.answer(.newItem) }
            return try CookingStore.create(draft: draft, session: session, context: f.context)
        }
        let norma = try cook("Pasta alla Norma"), tacos = try cook("Fish Tacos"), plain = try cook("Dish 9")
        let fusion = try cook("Korean Tacos")
        let overridden = try cook("Lasagna")
        var draft = CookingDraft(attempt: overridden); draft.cuisine = CuisineCatalog.resolve("Greek")
        try CookingStore.edit(overridden, draft: draft, context: f.context)
        let before = try CookingGraphExport.snapshot(context: f.context)
        let all = [norma, tacos, plain, overridden, fusion]
        let italian = CookingDiscovery.entries(in: f.list, attempts: all, filters: .init(cuisineIDs: ["italian"]))
        #expect(italian.map(\.id) == [norma.id])                // User's Greek wins over the inferred Italian.
        #expect(CookingDiscovery.entries(in: f.list, attempts: all, filters: .init(cuisineIDs: ["greek"])).map(\.id) == [overridden.id])
        #expect(norma.dish?.cuisine == nil)                    // Inference is never written.
        #expect(try CookingGraphExport.snapshot(context: f.context) == before)
        #expect(CookingDiscovery.entries(in: f.list, attempts: all).count == 5)
        #expect(Set(CookingDiscovery.entries(in: f.list, attempts: all, filters: .init(cuisineIDs: ["mexican"])).map(\.id)) == [tacos.id])   // "Tacos" alone does not make Korean Tacos Mexican.
        #expect(CookingDiscovery.entries(in: f.list, attempts: all, filters: .init(cuisineIDs: ["korean"])).map(\.id) == [fusion.id])
    }
}
