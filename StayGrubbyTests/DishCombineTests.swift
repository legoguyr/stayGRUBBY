import Foundation
import SwiftData
import Testing
@testable import StayGrubby

/// Combine Dishes (DISH_ORGANIZATION_PLAN §4): several Dishes become one, losslessly and ranking-neutrally,
/// and Undo puts them back.
@MainActor struct DishCombineTests {
    private func evidence(_ graph: CookingGraph) -> [String] {
        graph.items.map { "\($0.id)|\($0.strength)|\($0.uncertainty)" }.sorted()
    }

    @Test func combiningThreeDishesKeepsEveryCookScoreAndRank() throws {
        let f = try CookingReRankingWorkflowTests().fixture(4)
        defer { withExtendedLifetime(f) {} }
        let dishes = try f.cooks.prefix(3).map { try #require($0.dish) }
        dishes[0].name = "Mushroom Risotto"; dishes[1].name = "Butternut Squash Risotto"; dishes[2].name = "Pea Risotto"
        dishes[0].collections = ["Risottos"]; dishes[1].collections = ["Date Night", "risottos"]
        dishes[1].privateNotes = "Roast the squash first."; dishes[2].publicDescription = "Spring green."
        f.cooks[2].versionTitle = "With mint"
        try f.context.save()
        let order = f.list.orderedItems.map(\.id), cookIDs = f.cooks.map(\.id), items = f.cooks.map(\.rankedItemID)
        let before = try CookingGraphExport.snapshot(context: f.context)

        let undo = try DishIdentityStore.combine(dishes, into: dishes[0], named: "Risotto", context: f.context)

        let after = try CookingGraphExport.snapshot(context: f.context)
        let risotto = dishes[0]
        #expect(risotto.name == "Risotto" && risotto.attempts.count == 3)
        #expect(Set(risotto.attempts.map(\.sequenceNumber)).count == 3)
        #expect(after.dishes.count == before.dishes.count - 2)
        // Ranking is untouched: same items, strengths, comparisons, order, cook IDs and ranked items.
        #expect(evidence(after) == evidence(before) && after.comparisons == before.comparisons)
        #expect(f.list.orderedItems.map(\.id) == order)
        #expect(f.cooks.map(\.id) == cookIDs && f.cooks.map(\.rankedItemID) == items)
        // D2: unnamed cooks keep their old Dish name; a named cook keeps its own name.
        #expect(f.cooks[0].versionTitle == "Mushroom Risotto" && f.cooks[1].versionTitle == "Butternut Squash Risotto")
        #expect(f.cooks[2].versionTitle == "With mint")
        #expect(f.cooks[1].rankedItem?.name == f.cooks[1].displayName)
        // Folders are unioned (case-insensitively), Dish text is kept.
        #expect(risotto.collections == ["Risottos", "Date Night"])
        #expect(risotto.privateNotes == "Roast the squash first." && risotto.publicDescription == "Spring green.")
        // The untouched fourth Dish is unaffected.
        #expect(f.cooks[3].dish?.attempts.count == 1 && f.cooks[3].versionTitle == nil)
        #expect(undo.assignedNames.count == 2)
    }

    @Test func undoRestoresTheDishesAndCookNames() throws {
        let f = try CookingReRankingWorkflowTests().fixture(3)
        defer { withExtendedLifetime(f) {} }
        let dishes = try f.cooks.map { try #require($0.dish) }
        dishes[0].name = "Mushroom Risotto"; dishes[1].name = "Pea Risotto"; dishes[2].name = "Risotto"
        dishes[1].collections = ["Spring"]; dishes[1].privateNotes = "Fresh peas."
        try f.context.save()
        let order = f.list.orderedItems.map(\.id)
        let before = try CookingGraphExport.snapshot(context: f.context)

        // Choosing an existing name keeps that Dish: its own unnamed cook gets no Cook Name.
        let undo = try DishIdentityStore.combine(dishes, into: dishes[2], named: "Risotto", context: f.context)
        #expect(f.cooks[2].versionTitle == nil && f.cooks[0].versionTitle == "Mushroom Risotto")

        let recreated = try DishIdentityStore.undoCombine(undo, context: f.context)
        let after = try CookingGraphExport.snapshot(context: f.context)
        #expect(recreated.map(\.name) == ["Mushroom Risotto", "Pea Risotto"])
        #expect(f.cooks.map { $0.dish?.name } == ["Mushroom Risotto", "Pea Risotto", "Risotto"])
        #expect(f.cooks.allSatisfy { $0.versionTitle == nil && $0.dish?.attempts.count == 1 })
        #expect(recreated[1].collections == ["Spring"] && recreated[1].privateNotes == "Fresh peas.")
        #expect(dishes[2].collections.isEmpty && dishes[2].privateNotes == nil)
        #expect(after.dishes.count == before.dishes.count)
        #expect(evidence(after) == evidence(before) && f.list.orderedItems.map(\.id) == order)
        #expect(f.cooks.allSatisfy { $0.rankedItem?.name == $0.displayName })
    }

    @Test func refusesInvalidRequestsAndFolderOverflow() throws {
        let f = try CookingReRankingWorkflowTests().fixture(2)
        defer { withExtendedLifetime(f) {} }
        let a = try #require(f.cooks[0].dish), b = try #require(f.cooks[1].dish)
        #expect(throws: DishIdentityStore.CombineError.invalid) { try DishIdentityStore.combine([a], into: a, named: "X", context: f.context) }
        #expect(throws: DishIdentityStore.CombineError.invalid) { try DishIdentityStore.combine([a, b], into: a, named: "  ", context: f.context) }
        a.collections = (1...12).map { "A\($0)" }; b.collections = (1...12).map { "B\($0)" }
        #expect(throws: DishIdentityStore.CombineError.tooManyFolders(24)) {
            try DishIdentityStore.combine([a, b], into: a, named: "X", context: f.context)
        }
        #expect(a.attempts.count == 1 && b.attempts.count == 1 && a.name != "X")
    }
}
