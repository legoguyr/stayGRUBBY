import Foundation
import Testing
@testable import StayGrubby

/// Pasted list formatting (TestFlight feedback, December 8, 2026): one cleanup for every Recipe entry path.
struct RecipeTextNormalizerTests {
    @Test func listMarkersAreRemoved() {
        for (input, expected) in [("• 2 cups flour", "2 cups flour"), ("•2 eggs", "2 eggs"), ("- 1 onion", "1 onion"), ("* Salt", "Salt"),
                                  ("– 3 cloves garlic", "3 cloves garlic"), ("▢ 1 tbsp oil", "1 tbsp oil"), ("☐ Basil", "Basil"),
                                  ("1. 2 cups flour", "2 cups flour"), ("2) Butter", "Butter"), ("(3) Sugar", "Sugar"),
                                  ("  ◦ ½ lemon", "½ lemon"), ("- • Nested", "Nested"), ("[ ] Thyme", "Thyme"), ("✓ Pepper", "Pepper")] {
            #expect(RecipeTextNormalizer.item(input, kind: .ingredient) == expected, "\(input)")
        }
        for (input, expected) in [("1. Preheat the oven.", "Preheat the oven."), ("Step 2: Stir.", "Stir."), ("STEP 3 - Rest.", "Rest."),
                                  ("Step 4 Serve.", "Serve."), ("• Whisk.", "Whisk.")] {
            #expect(RecipeTextNormalizer.item(input, kind: .step) == expected, "\(input)")
        }
    }
    @Test func meaningfulTextIsNeverStripped() {
        for text in ["-18°C freezer", "1-2 cups stock", "1/2 cup milk", "1.5 kg beef", "7 spice", "00 flour", "2% milk", "½ lemon",
                     "1 (14 oz) can tomatoes", "Salt — to taste", "Stepping stones cake", "3 eggs", "1 1/2 cups"] {
            #expect(RecipeTextNormalizer.item(text, kind: .ingredient) == text, "\(text)")
            #expect(RecipeTextNormalizer.item(text, kind: .step) == text, "\(text)")
        }
        #expect(RecipeTextNormalizer.item("•", kind: .ingredient) == "•")
    }
    @Test func paragraphsAndOrderAreKept() {
        let text = "• Heat the oil.\n\n• Add the onion.\n2. Season, then serve."
        #expect(RecipeTextNormalizer.text(text, kind: .step) == "Heat the oil.\n\nAdd the onion.\nSeason, then serve.")
    }
    @Test func everyEntryPathUsesTheSameCleanup() {
        // Paste Ingredients.
        #expect(BulkIngredients.lines("• 2 cups flour\n▢ 1 tsp salt\n\n3. Butter").map(\.text) == ["2 cups flour", "1 tsp salt", "Butter"])
        // Inline multi-line paste in the editor.
        var content = RecipeContent(title: "T", components: [.init(ingredients: [RecipeIngredient()])])
        var draft = IngredientEntryDraft(); let first = content.components![0].ingredients[0]
        draft.begin(first); draft.set("• 2 eggs\n- 1 cup milk", for: first)
        _ = draft.submit(first.id, in: &content, advance: false)
        let rows = content.components![0].ingredients
        #expect(rows.map(\.quantity) == ["2", "1"]); #expect(rows.map(\.name) == ["eggs", "milk"])
        // Continue Manually keeps every line, without markers.
        let manual = RecipeImportValidation.manual("• 2 eggs\n\n1. Whisk.", dishTitle: "Eggs").draft
        #expect(manual.orderedComponents[0].steps[0].instruction == "2 eggs\n\nWhisk.")
    }
    @Test func explicitSaveCleansOlderContentWithoutDroppingAnything() {
        let older = RecipeContent(title: "Pie", components: [.init(ingredients: [.init(name: "• 2 cups flour"), .init(name: "• Salt, to taste"),
                                                                                 .init(quantity: "1", unit: "cup", name: "sugar")],
                                                                   steps: [.init(instruction: "1. Mix everything.")])])
        let saved = older.preparedForSave()
        let rows = saved.orderedComponents[0].ingredients
        #expect(rows.count == 3); #expect(rows[0].quantity == "2" && rows[0].unit == "cup" && rows[0].name == "flour")
        #expect(rows[1].name == "Salt" && rows[1].note == "to taste"); #expect(rows[2] == older.orderedComponents[0].ingredients[2].with(order: 2))
        #expect(rows.map(\.id) == older.orderedComponents[0].ingredients.map(\.id))
        #expect(saved.orderedComponents[0].steps[0].instruction == "Mix everything.")
        // Clean content passes through unchanged.
        let clean = RecipeContent(title: "Pie", components: [.init(ingredients: [.init(quantity: "1", unit: "cup", name: "sugar")])])
        #expect(RecipeTextNormalizer.content(clean) == clean)
    }
}

private extension RecipeIngredient {
    func with(order: Int) -> RecipeIngredient { var copy = self; copy.order = order; return copy }
}
