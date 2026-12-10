import Foundation
import SwiftData
import Testing
@testable import StayGrubby

/// Combine Dishes with Recipes (DISH_ORGANIZATION_PLAN §4a): each Recipe moves to the kept Dish and stays with its
/// own cooks; Undo sends each Recipe back; a failed Recipe move leaves everything as it was.
@MainActor struct CombineDishesServiceTests {
    /// A minimal `recipes` server: `dish` lists each Dish's Recipes, `set_dish` moves one (optionally failing).
    final class FakeRecipes {
        var home: [UUID: UUID] = [:]   // recipe → dish
        var failMoveTo: UUID?
        var moves: [(UUID, UUID)] = []
        func recipe(_ id: UUID) -> Recipe {
            var r = Recipe(id: id, isOwner: true, content: .init(title: "R"), visibility: "private", revision: 1, createdAt: 1, updatedAt: 1, saved: false)
            r.dishID = home[id]; return r
        }
        var request: SocialRequest {
            { [unowned self] endpoint, action, payload in
                #expect(endpoint == "recipes")
                switch action {
                case "dish":
                    let all = self.home.filter { $0.value == payload.dishID }.keys.sorted { $0.uuidString < $1.uuidString }.map(self.recipe)
                    return try JSONEncoder().encode(DishRecipeResponse(recipe: all.first, recipes: all))
                case "set_dish":
                    let id = try #require(payload.recipeID), dish = try #require(payload.recipeDishID)
                    if dish == self.failMoveTo { throw URLError(.notConnectedToInternet) }
                    self.home[id] = dish; self.moves.append((id, dish))
                    return try JSONEncoder().encode(self.recipe(id))
                default: throw URLError(.badURL)
                }
            }
        }
    }

    @Test func recipesMoveWithTheirCooksAndUndoSendsThemBack() async throws {
        let f = try CookingReRankingWorkflowTests().fixture(2)
        defer { withExtendedLifetime(f) {} }
        let dishes = try f.cooks.map { try #require($0.dish) }
        dishes[0].name = "Mushroom Risotto"; dishes[1].name = "Butternut Squash Risotto"
        try f.context.save()
        let server = FakeRecipes()
        let mushroom = UUID(), butternut = UUID()
        server.home = [mushroom: dishes[0].id, butternut: dishes[1].id]
        let order = f.list.orderedItems.map(\.id)

        let done = try await CombineDishesService.combine(dishes, named: "Risotto", keep: nil, request: server.request, context: f.context)

        // The best-ranked cook's Dish is kept; both Recipes now live on it, each tied to its own cook.
        let kept = try #require(f.cooks[0].dish)
        #expect(kept.name == "Risotto" && kept.attempts.count == 2 && f.cooks[1].dish?.id == kept.id)
        #expect(server.home[mushroom] == kept.id && server.home[butternut] == kept.id)
        #expect(f.cooks[0].recipeID == mushroom && f.cooks[1].recipeID == butternut)
        #expect(Set(f.cooks.compactMap(\.recipeID)) == [mushroom, butternut])
        #expect(f.list.orderedItems.map(\.id) == order)

        #expect(try await CombineDishesService.undo(done, request: server.request, context: f.context))
        #expect(f.cooks[0].dish?.id != f.cooks[1].dish?.id)
        #expect(server.home[mushroom] == f.cooks.first { $0.dish?.name == "Mushroom Risotto" }?.dish?.id)
        #expect(server.home[butternut] == f.cooks.first { $0.dish?.name == "Butternut Squash Risotto" }?.dish?.id)
        #expect(f.cooks.allSatisfy { $0.recipeID == nil })
        #expect(f.list.orderedItems.map(\.id) == order)
    }

    @Test func aFailedRecipeMoveLeavesEverythingAsItWas() async throws {
        let f = try CookingReRankingWorkflowTests().fixture(3)
        defer { withExtendedLifetime(f) {} }
        let dishes = try f.cooks.map { try #require($0.dish) }
        dishes[0].name = "Risotto"; dishes[1].name = "Pea Risotto"; dishes[2].name = "Squash Risotto"
        try f.context.save()
        let server = FakeRecipes()
        let pea = UUID(), squash = UUID()
        server.home = [pea: dishes[1].id, squash: dishes[2].id]
        // The first Recipe moves, the second fails: the first must go back and nothing is combined.
        let kept = dishes[0].id
        var calls = 0
        let base = server.request
        let flaky: SocialRequest = { endpoint, action, payload in
            if action == "set_dish", payload.recipeDishID == kept { calls += 1; if calls == 2 { throw URLError(.timedOut) } }
            return try await base(endpoint, action, payload)
        }
        await #expect(throws: CombineDishesService.Failure.self) {
            try await CombineDishesService.combine(dishes, named: "Risotto", keep: kept, request: flaky, context: f.context)
        }
        #expect(server.home[pea] == dishes[1].id && server.home[squash] == dishes[2].id)
        #expect(Set(f.cooks.compactMap { $0.dish?.id }).count == 3)
        #expect(f.cooks.allSatisfy { $0.recipeID == nil && $0.versionTitle == nil })
    }
}
