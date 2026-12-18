import XCTest

/// Stage F: creation and linking around one Dish identity (FOOD_ARCHITECTURE §7).
final class StageFAddRecipeUITests: StayGrubbyUITestCase {
    @MainActor private func launch(_ extra: [String] = [], fixtures: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--test-reduce-motion"]
            + (fixtures ? ["--discovery-fixture", "--bible-review", "--stage4-review"] : []) + extra
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        return app
    }
    @MainActor private func reach(_ element: XCUIElement, _ app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), app.debugDescription)
        for _ in 0..<10 where !element.isHittable { app.swipeUp() }
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor private func saveManualRecipe(_ title: String, _ app: XCUIApplication, replacing: Bool = false) {
        let field = app.textFields["recipe-edit-title"]; XCTAssertTrue(field.waitForExistence(timeout: 8))
        if replacing, let current = field.value as? String, !current.isEmpty {
            field.tap(); field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        } else { field.tap() }
        field.typeText(title); app.buttons["recipe-keyboard-done"].tap(); app.buttons["recipe-save"].tap()
    }

    @MainActor func testNewDishRecipeOffersRankNowAndRankedDishGetsItsRecipe() throws {
        let app = launch(["--test-light"])
        app.openRecipes(); XCTAssertTrue(app.buttons["create-menu"].waitForExistence(timeout: 8))
        // One compact screen: New Dish + Recipe (Paste / Add Manually) or Add to a Ranked Dish.
        app.tapNewRecipe()
        XCTAssertTrue(app.buttons["bible-manual"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["bible-import"].exists && app.buttons["bible-ranked-dish"].exists)
        shot("F Food Bible add choices light", app)
        app.buttons["bible-manual"].tap(); saveManualRecipe("Stage F Soup", app)
        XCTAssertTrue(app.buttons["rank-prompt-rank"].waitForExistence(timeout: 10)); shot("F Rank now prompt light", app)
        app.buttons["rank-prompt-rank"].tap()
        XCTAssertTrue(app.navigationBars["Rank My Version"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["inherited-dish-name"].label, "Stage F Soup")
        app.buttons["Cancel"].tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Stage F Soup'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))

        // Add to a Ranked Dish: only ranked Dishes without a Recipe are offered.
        app.tapNewRecipe(); XCTAssertTrue(app.buttons["bible-ranked-dish"].waitForExistence(timeout: 8))
        app.buttons["bible-ranked-dish"].tap()
        let dish = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'choose-dish-'")).firstMatch
        XCTAssertTrue(dish.waitForExistence(timeout: 8)); let dishName = dish.identifier.replacingOccurrences(of: "choose-dish-", with: ""); dish.tap()
        XCTAssertTrue(app.staticTexts["add-recipe-dish"].waitForExistence(timeout: 8)); XCTAssertEqual(app.staticTexts["add-recipe-dish"].label, dishName)
        app.buttons["dish-recipe-manual"].tap(); saveManualRecipe("Family method", app)
        XCTAssertFalse(app.buttons["rank-prompt-rank"].waitForExistence(timeout: 3), "An existing Dish is already ranked")
        let ranked = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS %@", dishName)).firstMatch
        XCTAssertTrue(ranked.waitForExistence(timeout: 10), "Food Bible shows the ranked Dish with its new Recipe")
    }

    @MainActor func testDishUsesExistingFoodBibleRecipeAsOneDish() throws {
        let app = launch(["--test-dark"])
        // An uncooked Food Bible Recipe…
        app.openRecipes(); app.tapNewRecipe()
        XCTAssertTrue(app.buttons["bible-manual"].waitForExistence(timeout: 8)); app.buttons["bible-manual"].tap()
        saveManualRecipe("Grandma Stew Method", app); app.skipRankPrompt()
        // …becomes a ranked Dish's Recipe from Dish Detail.
        app.tabBars.buttons["Grub Rank"].tap(); app.segmentedControls["grub-rank-sections"].buttons["Dishes"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        var opened = false
        for index in 0..<min(rows.count, 6) {
            rows.element(boundBy: index).tap(); XCTAssertTrue(app.buttons["cook-more-actions"].waitForExistence(timeout: 10))
            let add = app.buttons["dish-add-recipe"], view = app.segmentedControls["dish-tabs"].buttons["Recipe"]
            for _ in 0..<8 where !(add.exists || view.exists) { app.swipeUp() }
            if add.exists { opened = true; break }
            app.navigationBars.buttons.firstMatch.tap()
        }
        XCTAssertTrue(opened, "A ranked Dish without a Recipe exists in the fixture")
        reach(app.buttons["dish-add-recipe"], app); app.buttons["dish-add-recipe"].tap()
        XCTAssertTrue(app.buttons["dish-recipe-existing"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["dish-recipe-manual"].exists && app.buttons["dish-recipe-import"].exists)
        app.buttons["dish-recipe-existing"].tap()
        let search = app.textFields["existing-recipe-search"]; XCTAssertTrue(search.waitForExistence(timeout: 8))
        search.tap(); search.typeText("Grandma"); XCTAssertTrue(app.buttons["existing-recipe-search-clear"].exists)
        let choice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'existing-recipe-' AND label CONTAINS 'Grandma Stew'")).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 8)); shot("F Use a Food Bible Recipe dark", app); choice.tap()
        let confirm = app.buttons.matching(identifier: "existing-recipe-confirm").firstMatch; XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        XCTAssertTrue(app.segmentedControls["dish-tabs"].buttons["Recipe"].waitForExistence(timeout: 10))
        app.segmentedControls["dish-tabs"].buttons["Recipe"].tap()
        XCTAssertTrue(app.waitForRecipeReader(timeout: 10)); XCTAssertEqual(app.recipeReaderTitle, "Grandma Stew Method")
        XCTAssertFalse(app.descendants(matching: .any)["recipe-not-cooked"].exists)
        // The empty Recipe-only Dish is gone: Food Bible lists the Recipe once, under the ranked Dish.
        app.openRecipes()
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Grandma Stew'"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 10)); XCTAssertEqual(cards.count, 1)
    }

    /// The ranking result is just the Dish and Share (owner, December 17, 2026): no Add a Recipe? prompt or
    /// status rows. A Recipe is added in Rank a Dish's box or from the Dish page.
    @MainActor func testRankingResultIsJustTheDishAndShare() throws {
        let app = launch(["--test-light"], fixtures: false)
        app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Prompt Pasta\n")
        app.buttons["Continue"].tap(); XCTAssertTrue(app.buttons["Liked it"].waitForExistence(timeout: 8)); app.buttons["Liked it"].tap()
        XCTAssertTrue(app.buttons["ranking-result-close"].waitForExistence(timeout: 10)); shot("F Ranking result light", app)
        // A new owner's scores are still locked, so Share shows in its locked form.
        XCTAssertTrue(app.buttons["result-share-dish"].exists || app.descendants(matching: .any)["dish-sharing-locked"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["recipe-prompt"].exists)
        app.buttons["ranking-result-close"].tap()
    }

    /// Rank a Dish → Recipe box (December 16, 2026): one optional box under Name; Continue goes straight to
    /// ranking. Declining the one-time AI notice keeps the text for the owner to finish after the result.
    @MainActor func testRankADishRecipeBoxKeepsTextAndGoesStraightToRanking() throws {
        let app = launch(["--test-light"], fixtures: false)
        app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Box Shakshuka\n")
        let box = app.textViews["cook-recipe-text"]; reach(box, app)
        box.tap(); box.typeText("4 eggs\n1 can tomatoes\nSimmer the tomatoes, crack in the eggs, cover until set.")
        shot("F Recipe box light", app)
        app.buttons["cook-keyboard-done"].tap(); app.buttons["Continue"].tap()
        if app.buttons["recipe-intake-decline"].waitForExistence(timeout: 5) { app.buttons["recipe-intake-decline"].tap() }
        XCTAssertTrue(app.buttons["Liked it"].waitForExistence(timeout: 8)); app.buttons["Liked it"].tap()
        // Declined AI: the text is kept; a toast says where to finish it, and the Dish page has the card.
        XCTAssertTrue(app.descendants(matching: .any)["result-toast-recipe"].waitForExistence(timeout: 10), app.debugDescription)
        shot("F Recipe box result light", app)
        XCTAssertFalse(app.descendants(matching: .any)["recipe-prompt"].exists, "No Add a Recipe? prompt")
        app.buttons["ranking-result-close"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        let fix = app.buttons["recipe-intake-fix"]; reach(fix, app)
        fix.tap(); XCTAssertTrue(app.textFields["recipe-edit-title"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Original pasted recipe"].exists, "The original text is kept in the editor")
        app.buttons["recipe-editor-cancel"].tap()
        if app.buttons["Discard"].waitForExistence(timeout: 3) { app.buttons["Discard"].tap() }
    }

    /// "Write it myself" (owner, December 18, 2026): AI stays the first option; manual text never asks for AI consent.
    @MainActor func testRecipeBoxWriteItMyselfSkipsAI() throws {
        let app = launch(["--test-light"], fixtures: false)
        app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Hand Written Soup\n")
        let manual = app.buttons["recipe-intake-manual"]; reach(manual, app)
        XCTAssertEqual(manual.label, "Write it myself instead"); manual.tap()
        XCTAssertEqual(manual.label, "Format it with AI instead")
        let box = app.textViews["cook-recipe-text"]; box.tap(); box.typeText("2 carrots\nSimmer in stock until soft.")
        app.buttons["cook-keyboard-done"].tap(); app.buttons["Continue"].tap()
        XCTAssertFalse(app.buttons["recipe-intake-consent"].waitForExistence(timeout: 2), "Manual text never asks to send it to AI")
        XCTAssertTrue(app.buttons["Liked it"].waitForExistence(timeout: 8)); app.buttons["Liked it"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["result-toast-recipe"].waitForExistence(timeout: 10), app.debugDescription)
    }
    /// A failed format asks Retry or Cancel (owner, December 18, 2026); Retry tries again now, Cancel keeps the text.
    // iOS 26 lists each alert button twice, so alert buttons are tapped by identifier with firstMatch.
    @MainActor func testRecipeBoxFormatFailureOffersRetryOrCancel() throws {
        let app = launch(["--test-light", "--recipe-import-review", "--recipe-import-failure"], fixtures: false)
        app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Retry Toast\n")
        let box = app.textViews["cook-recipe-text"]; reach(box, app)
        box.tap(); box.typeText("Challah, eggs, cream. Dunk and fry in butter.")
        app.buttons["cook-keyboard-done"].tap(); app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["recipe-intake-consent"].waitForExistence(timeout: 5)); app.buttons["recipe-intake-consent"].tap()
        XCTAssertTrue(app.buttons["Liked it"].waitForExistence(timeout: 8)); app.buttons["Liked it"].tap()
        let alert = app.alerts["Recipe didn’t format"]
        XCTAssertTrue(alert.waitForExistence(timeout: 15), app.debugDescription); shot("F Format failed pop-up light", app)
        alert.buttons.matching(identifier: "recipe-format-retry").firstMatch.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 15), "Retry tries again now and asks again if it still fails")
        alert.buttons.matching(identifier: "recipe-format-cancel").firstMatch.tap()
        XCTAssertFalse(alert.waitForExistence(timeout: 3), "Cancel never loops back")
        XCTAssertTrue(app.buttons["ranking-result-close"].exists); app.buttons["ranking-result-close"].tap()
    }

    /// Leaving Rank a Dish with something entered asks first; an untouched form just closes (December 18, 2026).
    @MainActor func testRankADishCancelAsksBeforeDiscarding() throws {
        let app = launch(["--test-light"], fixtures: false)
        app.revealCreation(); app.buttons["new-dish"].tap()
        XCTAssertTrue(app.textFields["dish-name"].waitForExistence(timeout: 8))
        app.buttons["cook-cancel"].tap(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 8))
        XCTAssertFalse(app.alerts.firstMatch.exists, "Nothing entered: no warning")
        app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Half Typed\n")
        app.buttons["cook-cancel"].tap()
        let alert = app.alerts["Discard this Dish?"]; XCTAssertTrue(alert.waitForExistence(timeout: 5)); shot("F Discard this Dish light", app)
        alert.buttons["Keep Editing"].firstMatch.tap(); XCTAssertEqual(name.value as? String, "Half Typed")
        app.buttons["cook-cancel"].tap(); XCTAssertTrue(alert.waitForExistence(timeout: 5)); alert.buttons.matching(identifier: "cook-discard").firstMatch.tap()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 8))
    }

    /// New Recipe: Create with AI first, Create Manually beside it on the same line (December 18, 2026).
    @MainActor func testNewRecipeChoicesShareOneLineAIFirst() throws {
        let app = launch(["--test-light"])
        app.openRecipes(); app.tapNewRecipe()
        let ai = app.buttons["bible-import"], manual = app.buttons["bible-manual"]
        XCTAssertTrue(ai.waitForExistence(timeout: 8) && manual.exists)
        XCTAssertEqual(ai.frame.midY, manual.frame.midY, accuracy: 2); XCTAssertLessThan(ai.frame.minX, manual.frame.minX)
        shot("F New Recipe choices light", app)
        app.buttons["add-recipe-done"].tap()
    }
    @MainActor func testCookAgainStartOffersTheDishRecipeOrWithout() throws {
        let app = launch(["--test-light"])
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        var withRecipe = false, withoutRecipe = false
        for index in 0..<min(rows.count, 6) where !(withRecipe && withoutRecipe) {
            rows.element(boundBy: index).tap(); XCTAssertTrue(app.buttons["cook-more-actions"].waitForExistence(timeout: 10))
            let view = app.segmentedControls["dish-tabs"].buttons["Recipe"], add = app.buttons["dish-add-recipe"]
            for _ in 0..<8 where !(add.exists || view.exists) { app.swipeUp() }
            let hasRecipe = view.exists
            if (hasRecipe && !withRecipe) || (!hasRecipe && !withoutRecipe) {
                reach(app.buttons["detail-new-version"], app); app.buttons["detail-new-version"].tap()
                if hasRecipe {
                    // Cook Again on a Dish with a Recipe: choose the Recipe (exact revision) or not.
                    XCTAssertTrue(app.buttons["cook-again-recipe"].waitForExistence(timeout: 10)); XCTAssertTrue(app.buttons["cook-again-without"].exists)
                    shot("F Cook Again start light", app)
                    app.buttons["cook-again-recipe"].tap()
                    XCTAssertTrue(app.navigationBars["Rank My Version"].waitForExistence(timeout: 10))
                    XCTAssertTrue(app.staticTexts["inherited-dish-name"].exists, "The cook stays on this Dish")
                    withRecipe = true
                } else {
                    XCTAssertTrue(app.navigationBars["Cook Again"].waitForExistence(timeout: 10))
                    XCTAssertFalse(app.buttons["cook-again-recipe"].exists)
                    withoutRecipe = true
                }
                // Entry order (December 13, 2026): Dish name, Cook Name, Description, Private Notes, then the rest.
                let order = [app.staticTexts["inherited-dish-name"], app.textFields["version-title"],
                             app.textViews["cook-dish-description"].exists ? app.textViews["cook-dish-description"] : app.textFields["cook-dish-description"],
                             app.textViews["cook-dish-private-notes"].exists ? app.textViews["cook-dish-private-notes"] : app.textFields["cook-dish-private-notes"]]
                XCTAssertTrue(order.allSatisfy(\.exists), "Name and notes fields lead the cook form")
                for (above, below) in zip(order, order.dropFirst()) { XCTAssertLessThan(above.frame.minY, below.frame.minY) }
                app.buttons["Cancel"].tap()
            }
            app.navigationBars.buttons.firstMatch.tap()
        }
        XCTAssertTrue(withRecipe && withoutRecipe, "Fixture has Dishes with and without a Recipe")
    }

    @MainActor func testRecipeDietAsWrittenAndFoodBibleDietFilter() throws {
        let app = launch(["--test-dark"])
        app.openRecipes(); app.tapNewRecipe()
        XCTAssertTrue(app.buttons["bible-manual"].waitForExistence(timeout: 8)); app.buttons["bible-manual"].tap()
        let field = app.textFields["recipe-edit-title"]; XCTAssertTrue(field.waitForExistence(timeout: 8)); field.tap(); field.typeText("Vegan Chili")
        app.buttons["recipe-keyboard-done"].tap()
        let details = app.buttons["Details & source"]
        for _ in 0..<12 where !details.isHittable { app.swipeUp() }
        details.tap()
        let diet = app.buttons["recipe-diet"]; reach(diet, app); diet.tap()
        XCTAssertTrue(app.buttons["filter-dietary-vegan"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["filter-dietary-halal"].exists, "Certification is never a Recipe property")
        app.buttons["filter-dietary-vegan"].tap(); app.buttons["dietary-done"].tap()
        XCTAssertTrue(diet.label.contains("Vegan"))
        app.buttons["recipe-save"].tap(); app.skipRankPrompt()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Vegan Chili'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10)); card.tap()
        let info = app.staticTexts["recipe-diet-information"]; reach(info, app)
        XCTAssertTrue(info.label.contains("Vegan")); shot("F Recipe Diet as written dark", app)
        app.navigationBars.buttons.firstMatch.tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 8)); let total = rows.count
        app.openBibleFilterGroup("diet"); XCTAssertTrue(app.buttons["filter-dietary-vegan"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["filter-dietary-kosher"].exists)
        app.buttons["filter-dietary-vegan"].tap(); app.buttons["filters-done"].tap()
        XCTAssertTrue(rows.matching(NSPredicate(format: "label CONTAINS 'Vegan Chili'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertLessThan(rows.count, total)
        app.buttons["bible-clear-filters"].tap(); XCTAssertEqual(rows.count, total)
    }
}
