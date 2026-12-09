import Foundation
import Testing
@testable import StayGrubby

/// Universal serving adjustment (TestFlight feedback, December 8, 2026): one deterministic, offline engine for
/// every Recipe, whatever its source or age. Saved content and revisions are never changed.
struct RecipeScalingTests {
    // MARK: Yield model
    @Test func statedYieldsGiveTheStartingCount() {
        for text in ["4", "Serves 4", "4 servings", "Makes 4 servings", "servings: 4", "4 portions", "Serves 4-6", "4–6 servings",
                     "About 4", "Makes 4", "Feeds four", "Serves 4 to 6", "Yield: 4 servings"] {
            let yield = RecipeYield.parse(text)
            #expect(yield.isStated, "\(text)"); #expect(yield.base == 4, "\(text)"); #expect(yield.countsServings, "\(text)")
        }
        let cookies = RecipeYield.parse("Makes 24 cookies")
        #expect(cookies.base == 24 && cookies.noun == "cookies" && cookies.label(48) == "48 cookies")
        let loaf = RecipeYield.parse("1 loaf")
        #expect(loaf.base == 1 && loaf.label(2) == "2 loaves" && loaf.label(1) == "1 loaf")
        #expect(RecipeYield.parse("200 servings").base == 200 && RecipeYield.parse("200 servings").bounds.upperBound == 400)
    }
    /// A pan size is one batch, never a count from its dimensions (December 9, 2026).
    @Test func panDimensionsAreABatchNotServings() {
        for (text, vessel) in [("9 × 9-inch tray", "9 × 9-inch tray"), ("Makes one 9x13 pan", "9x13 pan"), ("23cm round tin", "23cm round tin"),
                               ("9-inch pie", "9-inch pie"), ("8 by 8 baking dish", "8 by 8 baking dish"), ("1 9x5-inch loaf", "9x5-inch loaf")] {
            let yield = RecipeYield.parse(text)
            #expect(yield.isStated && yield.base == 1 && !yield.countsServings, "\(text)")
            #expect(yield.vessel == vessel, "\(text)")
            #expect(yield.label(1) == "1 batch (\(vessel))" && yield.label(2) == "2 batches (\(vessel))", "\(text)")
        }
        // Numbers that are counts stay counts.
        for (text, base, noun) in [("Makes 12 2-inch squares", 12, "2-inch squares"), ("Makes 2 9-inch pies", 2, "9-inch pies"),
                                   ("4 x 250 g burgers", 4, "x 250 g burgers"), ("Serves 4 (9-inch pan)", 4, "servings")] {
            let yield = RecipeYield.parse(text)
            #expect(yield.vessel == nil && yield.base == base, "\(text)")
            if noun == "servings" { #expect(yield.countsServings, "\(text)") }
        }
        // Doubling a tray doubles the ingredients and counts trays, not servings.
        let content = RecipeContent(title: "Brownies", components: [.init(ingredients: [.init(quantity: "200", unit: "g", name: "chocolate")])], yield: "9 × 9-inch tray")
        let doubled = RecipeScaling.content(content, from: 1, to: 2, yield: RecipeYield.parse(content.yield))
        #expect(doubled.yield == "2 batches (9 × 9-inch tray)")
        #expect(doubled.orderedComponents[0].ingredients[0].quantity == "400")
    }

    @Test func missingYieldIsAStartingPointNeverAStatedYield() {
        for text in [nil, "", "a crowd", "Varies"] as [String?] {
            let yield = RecipeYield.parse(text)
            #expect(!yield.isStated); #expect(yield.base == RecipeYield.assumedServings)
        }
        // Scaling an unstated Recipe never writes a yield onto the displayed Recipe.
        let content = RecipeContent(title: "Stew", components: [.init(ingredients: [.init(quantity: "2", unit: "cup", name: "stock")])])
        let shown = RecipeScaling.content(content, from: 4, to: 8, yield: RecipeYield.parse(nil))
        #expect(shown.yield == nil); #expect(shown.orderedComponents[0].ingredients[0].quantity == "4")
    }

    // MARK: Engine
    @Test func exactKitchenAmountsStayExact() {
        for (input, expected) in [("2", "3"), ("1/2", "3/4"), ("1 1/2", "2 1/4"), ("1-2", "1 1/2-3"), ("½", "3/4")] {
            for unit in ["", "cup", "clove"] {
                let row = RecipeIngredient(quantity: input, unit: unit, name: "ingredient")
                let scaled = RecipeScaling.ingredient(row, from: 4, to: 6)
                #expect(scaled.quantity == expected, "\(input) \(unit)"); #expect(scaled.unit == unit); #expect(scaled.id == row.id)
            }
        }
        #expect(RecipeScaling.ingredient(.init(quantity: "1/4", unit: "cup", name: "oil"), from: 4, to: 6).quantity == "3/8")
        #expect(RecipeScaling.ingredient(.init(quantity: "1/2", unit: "tsp", name: "salt"), from: 3, to: 2).quantity == "1/3")
    }
    @Test func awkwardAmountsAreRoundedAndMarked() {
        // 1/2 cup × 5/6 = 5/12 cup: shown as about ⅜ cup, never "5/12".
        #expect(RecipeScaling.ingredient(.init(quantity: "1/2", unit: "cup", name: "milk"), from: 6, to: 5).quantity == "≈ ⅜")
        // Counts round to quarters; pinches to whole pinches; grams from 10 up to whole grams.
        #expect(RecipeScaling.ingredient(.init(quantity: "1", name: "egg"), from: 3, to: 2).quantity == "≈ ¾")
        #expect(RecipeScaling.ingredient(.init(quantity: "1", unit: "pinch", name: "saffron"), from: 4, to: 2).quantity == "≈ 1")
        #expect(RecipeScaling.ingredient(.init(quantity: "100", unit: "g", name: "pasta"), from: 3, to: 2).quantity == "≈ 67")
        // Decimals stay decimals.
        #expect(RecipeScaling.ingredient(.init(quantity: "1.5", unit: "kg", name: "beef"), from: 4, to: 6).quantity == "2.25")
        #expect(RecipeScaling.ingredient(.init(quantity: "0.5", unit: "L", name: "water"), from: 3, to: 2).quantity == "≈ 0.33")
        // "About" wording is kept and not doubled.
        #expect(RecipeScaling.ingredient(.init(quantity: "about 2", unit: "cup", name: "rice"), from: 2, to: 4).quantity == "about 4")
        #expect(RecipeScaling.ingredient(.init(quantity: "1-2", name: "chiles"), from: 4, to: 8).quantity == "2-4")
    }
    @Test func ambiguousAmountsNeverScale() {
        for quantity in ["", "to taste", "a little", "as needed", "1 (400 g)", "999999999999", "a pinch"] {
            let row = RecipeIngredient(quantity: quantity, name: "salt")
            #expect(RecipeScaling.ingredient(row, from: 4, to: 8) == row, "\(quantity)")
        }
        for row in [RecipeIngredient(quantity: "2", name: "kale", note: "per person"),
                    RecipeIngredient(quantity: "1", unit: "tsp", name: "salt", note: "to taste"),
                    RecipeIngredient(name: "Salt and pepper, to taste"), RecipeIngredient(name: "Oil, as needed"),
                    RecipeIngredient(name: "A pinch of chilli flakes")] {
            #expect(RecipeScaling.ingredient(row, from: 4, to: 8) == row)
        }
        #expect(RecipeScaling.scaled(.parse("1")!, from: 0, to: 4) == nil)
        #expect(RecipeScaling.scaled(.parse("1")!, from: 4, to: 401) == nil)
    }
    @Test func olderFreeTextLinesScaleAndKeepTheirWords() {
        let rows: [(String, String, String, String)] = [
            ("2 large eggs, beaten", "4", "", "large eggs, beaten"),
            ("1 1/2 cups plain flour", "3", "cup", "plain flour"),
            ("1 (14 oz) can chopped tomatoes", "2", "", "(14 oz) can chopped tomatoes"),
            ("½ teaspoon ground cumin", "1", "tsp", "ground cumin"),
            ("2-3 cloves garlic", "4-6", "clove", "garlic"),
            ("1 onion, finely chopped", "2", "", "onions, finely chopped"),
            ("1 bay leaf", "2", "", "bay leaves")
        ]
        for (line, quantity, unit, name) in rows {
            let scaled = RecipeScaling.ingredient(RecipeIngredient(name: line), from: 2, to: 4)
            #expect(scaled.quantity == quantity, "\(line)"); #expect(scaled.unit == unit, "\(line)"); #expect(scaled.name == name, "\(line)")
        }
        // Numbered names, sizes and percentages are not amounts.
        for line in ["7 spice blend", "00 flour", "2% milk", "Juice of 1 lemon"] {
            let row = RecipeIngredient(name: line)
            #expect(RecipeScaling.ingredient(row, from: 2, to: 4) == row, "\(line)")
        }
        // Scaling down crosses back to the singular for plainly countable words.
        #expect(RecipeScaling.ingredient(.init(quantity: "2", name: "lemons"), from: 4, to: 2).name == "lemon")
        #expect(RecipeScaling.ingredient(.init(quantity: "2", name: "Medjool"), from: 4, to: 2).name == "Medjool")
    }
    @Test func methodTimesAndTemperaturesNeverChange() {
        let content = RecipeContent(title: "Bake", components: [.init(ingredients: [.init(quantity: "200", unit: "g", name: "flour")],
                                    steps: [.init(instruction: "Bake at 180°C for 25 minutes with 2 trays.")])], yield: "Serves 4", prepMinutes: 10, cookMinutes: 25)
        let shown = RecipeScaling.content(content, servings: 8)
        #expect(shown.orderedComponents[0].steps[0].instruction == "Bake at 180°C for 25 minutes with 2 trays.")
        #expect(shown.prepMinutes == 10 && shown.cookMinutes == 25)
        #expect(shown.orderedComponents[0].ingredients[0].quantity == "400"); #expect(shown.yield == "8 servings")
    }
    @Test func projectionNeverChangesTheSavedRecipe() {
        let original = RecipeContent(title: "Soup", components: [.init(ingredients: [.init(quantity: "1/2", unit: "L", name: "water")])], yield: "Serves 4")
        let saved = original
        let projection = RecipeScaling.content(original, servings: 2)
        #expect(projection.orderedComponents[0].ingredients[0].quantity == "1/4")
        #expect(original == saved)
        #expect(original.yield == "Serves 4"); #expect(original.orderedComponents[0].ingredients[0].quantity == "1/2")
        // Back to the original size shows the Recipe exactly as written.
        #expect(RecipeScaling.content(original, servings: 4) == original)
        #expect(RecipeScaling.content(original, servings: nil) == original)
    }
    @Test func legacyFlatRecipesAndAIDraftsUseTheSameEngine() throws {
        // A Recipe saved before sections existed (flat strings, no yield).
        let legacy = RecipeContent(title: "Old Cake", ingredients: ["• 2 cups flour", "3 eggs", "Pinch of salt"], steps: ["1. Mix.", "2. Bake 30 min at 350°F."])
        let shown = RecipeScaling.content(legacy, from: 4, to: 8, yield: RecipeYield.parse(legacy.yield))
        let rows = shown.orderedComponents[0].ingredients
        #expect(rows.map(\.quantity) == ["4", "6", ""]); #expect(rows[0].unit == "cup" && rows[0].name == "flour")
        #expect(rows[2].name == "Pinch of salt")
        #expect(shown.orderedComponents[0].steps.map(\.instruction) == ["Mix.", "Bake 30 min at 350°F."])
        #expect(legacy.ingredients[0] == "• 2 cups flour")
        // An AI draft is reviewed into structured rows; the same projection scales it.
        let extraction = RecipeExtraction(title: "Dal", yield: "Serves 2", components: [.init(ingredients: ["• 1 cup red lentils", "- 2 tbsp ghee", "Salt, to taste"],
                                                                                               steps: ["1. Rinse the lentils.", "Step 2: Simmer for 20 minutes."])])
        let draft = try RecipeImportValidation.review(extraction, raw: "Dal: lentils, ghee, salt. Rinse and simmer.", dishTitle: "Dal", provider: "Mock").draft
        #expect(draft.orderedComponents[0].ingredients.map(\.name) == ["red lentils", "ghee", "Salt"])
        #expect(draft.orderedComponents[0].steps.map(\.instruction) == ["Rinse the lentils.", "Simmer for 20 minutes."])
        let doubled = RecipeScaling.content(draft, servings: 4).orderedComponents[0].ingredients
        #expect(doubled.map(\.quantity) == ["2", "4", ""])
    }
}
