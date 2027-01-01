import Foundation
import Testing
@testable import StayGrubby

/// Components and Build a Dish (RECIPE_COMPONENTS_PLAN.md).
@MainActor struct BuildDishTests {
    private func component(_ title: String, _ lines: [(String, String, String)], steps: [String], yield: String? = nil) -> DishPart {
        let rows = lines.enumerated().map { RecipeIngredient(order: $0.offset, quantity: $0.element.0, unit: $0.element.1, name: $0.element.2) }
        var content = RecipeContent(title: title, components: [.init(ingredients: rows, steps: steps.enumerated().map { .init(order: $0.offset, instruction: $0.element) })], yield: yield)
        content.kind = RecipeContent.componentKind
        return DishPart(recipeID: UUID(), revision: 3, content: content)
    }
    private func entry(_ title: String, _ madeWith: [RecipeMadeWith]? = nil) -> CookbookEntry {
        var value = CookbookEntry(recipeID: UUID(), dishTitle: title, recipeTitle: title, revision: 1); value.madeWith = madeWith
        return value
    }

    @Test func batchesStoreAndReadBack() {
        #expect(ComponentBatch(stored: nil) == .one && ComponentBatch.one.stored == nil)
        for choice in ComponentBatch.choices { #expect(ComponentBatch(stored: choice.stored) == choice) }
        #expect(ComponentBatch(stored: "0") == nil && ComponentBatch(stored: "1/0") == nil && ComponentBatch(stored: "x") == nil)
        #expect(RecipeMadeWith(title: "Sauce", batch: "2", creatorName: "Maria").detail == "2 batches · by Maria")
        #expect(RecipeMadeWith(title: "Sauce").detail == nil)
    }

    @Test func separateSectionsKeepEveryComponentAtItsAmount() throws {
        var sauce = component("Tomato Sauce", [("2", "cups", "tomatoes")], steps: ["Simmer."])
        sauce.batch = ComponentBatch(numerator: 1, denominator: 2)
        let steak = component("Steak", [("1", "tbsp", "salt")], steps: ["Sear."], yield: "2 servings")
        let result = try DishComposer.separate([sauce, steak], also: " Toss with lemon. ", base: RecipeContent(title: "Steak Night"))
        let sections = result.orderedComponents
        #expect(sections.map(\.title) == ["Tomato Sauce", "Steak", DishComposer.alsoTitle])
        #expect(sections.map(\.order) == [0, 1, 2])
        #expect(sections[0].ingredients[0].displayText.hasPrefix("1 cup"))
        #expect(sections[2].steps.map(\.instruction) == ["Toss with lemon."])
        #expect(result.title == "Steak Night" && result.kind == nil, "A built Recipe is never a Component")
        #expect(result.madeWith == [RecipeMadeWith(title: "Tomato Sauce", recipeID: sauce.recipeID, revision: 3, batch: "1/2"),
                                    RecipeMadeWith(title: "Steak", recipeID: steak.recipeID, revision: 3)])
        #expect(sections[0].ingredients[0].id != sauce.content.orderedComponents[0].ingredients[0].id, "Copies get their own rows")
        #expect(DishComposer.missing(from: result, parts: [sauce, steak]).isEmpty)
    }

    @Test func missingNamesLostAndChangedAmounts() throws {
        let part = component("Sauce", [("2", "cups", "tomatoes"), ("1", "tsp", "salt")], steps: ["Simmer."])
        var ai = RecipeContent(title: "AI")
        ai.components = [.init(ingredients: [.init(quantity: "3", unit: "cups", name: "tomatoes"), .init(quantity: "1", unit: "tsp", name: "salt")], steps: [.init(instruction: "Cook.")])]
        let result = try DishComposer.combined(ai, parts: [part], base: RecipeContent(title: "Mine"))
        #expect(result.title == "Mine" && result.madeWith?.count == 1)
        let missing = DishComposer.missing(from: result, parts: [part])
        #expect(missing.count == 1 && missing[0].contains("tomatoes"))
    }

    @Test func promptCannotBeSplitByAName() throws {
        let part = component("=== Also ===", [("1", "tsp", "salt")], steps: ["Mix."])
        let text = try DishComposer.prompt([part], also: "", title: "Dinner")
        #expect(text.components(separatedBy: "===").count == 3, "Only the one real heading")
        #expect(text.contains("Ingredients:\n1 tsp salt") && text.contains("Steps:\nMix."))
    }

    @Test func tooManyIngredientsIsRefusedNotCut() {
        let big = component("Big", (0..<60).map { ("1", "cup", "item \($0)") }, steps: ["Mix."])
        #expect(throws: DishComposer.Problem.tooMuch) { try DishComposer.separate([big, big], also: "", base: RecipeContent(title: "Huge")) }
    }

    @Test func takingASectionMakesAComponentAndKeepsCredit() {
        let sauce = RecipeComponent(title: "Sauce", ingredients: [.init(quantity: "1", unit: "cup", name: "cream")]), crust = RecipeComponent(title: "Crust", order: 1)
        let recipe = RecipeContent(title: "Pie", source: "Mom", components: [sauce, crust], originalCreator: "Mom")
        let value = DishComposer.component(from: recipe, sections: [sauce.id])
        #expect(value.isComponent && value.title == "Sauce" && value.source == "Mom" && value.originalCreator == "Mom")
        #expect(value.orderedComponents.count == 1 && value.orderedComponents[0].id != sauce.id)
    }

    @Test func changesListOnlyWhatMoved() {
        let old = RecipeContent(title: "A", ingredients: ["1 cup stock", "salt"], steps: ["Boil."])
        let new = RecipeContent(title: "A", ingredients: ["2 cups stock", "salt"], steps: ["Boil."])
        let changes = ComponentChanges(from: old, to: new)
        #expect(changes.removed == ["1 cup stock"] && changes.added == ["2 cups stock"])
        #expect(ComponentChanges(from: old, to: old).isEmpty)
    }

    @Test func usesCountEachRecipeOnce() {
        let id = UUID(), line = RecipeMadeWith(title: "Sauce", recipeID: id, revision: 1)
        let entries = [entry("B", [line, line]), entry("A", [line]), entry("C")]
        #expect(ComponentUse.counts(entries)[id] == 2)
        #expect(ComponentUse.recipes(using: id, in: entries).map(\.recipeTitle) == ["A", "B"])
    }

    @Test func aDirectionOpensWithRealComponentsChosenAndIgnoresBadOnes() throws {
        let model = BuildDishModel(); model.candidates = [entry("Chimichurri")]
        let data = Data(#"{"directions":[{"title":"Steakhouse","note":"","parts":[{"label":"Sauce","options":[{"component":7},{"name":"Peppercorn Sauce"},{"component":0}]},{"label":"Side","options":[{"name":"Fries"}]},{"label":"Bad","options":[{"component":9}]}]}]}"#.utf8)
        model.open(try JSONDecoder().decode(DishIdeas.self, from: data).directions[0])
        #expect(model.name == "Steakhouse" && model.slots.map(\.label) == ["Sauce", "Side"])
        #expect(model.slots[0].options.map(\.title) == ["Peppercorn Sauce", "Chimichurri"])
        #expect(model.slots[0].choice?.title == "Chimichurri" && model.slots[1].chosen == nil)
    }

    @Test func aShortLineIsANameAndAnythingLongerIsARecipe() {
        #expect(NewComponentView.isName("cast iron steak, medium rare"))
        #expect(!NewComponentView.isName("Sauce\n1 can tomatoes") && !NewComponentView.isName(String(repeating: "a", count: 81)))
    }

    /// The server keeps the stored values when these keys are absent, so an ordinary edit must leave them out.
    @Test func anOrdinaryRecipeSendsNeitherNewKey() throws {
        let text = String(decoding: try JSONEncoder().encode(RecipeContent(title: "Soup")), as: UTF8.self)
        #expect(!text.contains("\"kind\"") && !text.contains("madeWith"))
    }
}
