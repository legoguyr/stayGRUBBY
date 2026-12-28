import XCTest

final class Stage4RecipeUITests: StayGrubbyUITestCase {
    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--discovery-fixture", "--bible-review", "--stage4-review", "--recipe-photo-review", "--test-reduce-motion"] + extra
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        app.openRecipes()
        XCTAssertTrue(app.buttons["create-menu"].waitForExistence(timeout: 8)); return app
    }
    @MainActor private func recipe(_ title: String, _ app: XCUIApplication) {
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 8), app.debugDescription); entry.press(forDuration: 0.2)
        XCTAssertTrue(app.waitForRecipeReader(timeout: 8))
    }
    @MainActor private func action(_ id: String, _ app: XCUIApplication) {
        let menu = app.buttons["recipe-actions"]; XCTAssertTrue(menu.waitForExistence(timeout: 5)); menu.tap()
        XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), app.debugDescription); app.buttons[id].press(forDuration: 0.2)
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor func testFiltersComposeResetAndDirectionalSorting() throws {
        let app = launch(["--test-light"])
        app.openBibleFilterGroup("course")
        XCTAssertTrue(app.buttons["bible-filter-option-soup"].waitForExistence(timeout: 5)); app.buttons["bible-filter-option-soup"].tap(); app.buttons["filters-done"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-'"))
        XCTAssertEqual(rows.count, 1); XCTAssertTrue(rows.firstMatch.label.contains("Lemon Soup"))
        app.openBibleFilterGroup("contains"); app.buttons["bible-contains-milk"].tap(); app.buttons["filters-done"].tap()
        XCTAssertTrue(app.staticTexts["No matching Recipes"].waitForExistence(timeout: 5))
        app.buttons["bible-clear-filters"].tap(); XCTAssertEqual(rows.count, 2)
        let search = app.textFields["bible-search"]; search.tap(); search.typeText("lemon\n")
        XCTAssertEqual(rows.count, 1); app.buttons["bible-search-clear"].tap()
        for label in ["A–Z", "Z–A", "Newest Added", "Oldest Added"] {
            app.buttons["bible-sort"].press(forDuration: 0.2)
            XCTAssertTrue(app.buttons[label].waitForExistence(timeout: 5)); app.buttons[label].tap()
            XCTAssertTrue(app.buttons["bible-sort"].label.contains(label))
        }
        shot("Stage 4 Food Bible browse light", app)
    }
    @MainActor func testUnitsServingsAndCompactActionsLeaveCanonicalRecipeIntact() throws {
        let app = launch(["--test-dark"]); recipe("Braised Short Ribs", app)
        XCTAssertFalse(app.buttons["recipe-units"].exists)
        XCTAssertFalse(app.buttons["Metric"].exists)
        let servings = app.steppers["recipe-servings"]
        for _ in 0..<6 { if servings.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(servings.buttons["recipe-servings-Increment"].exists, app.debugDescription); servings.buttons["recipe-servings-Increment"].tap()
        XCTAssertEqual(servings.value as? String, "5")
        shot("V1 written quantities and serving scaling dark", app)
        // Reset returns to the Recipe as written (universal scaling, December 8, 2026).
        XCTAssertTrue(app.buttons["recipe-servings-reset"].exists, app.debugDescription); app.buttons["recipe-servings-reset"].tap()
        XCTAssertEqual(servings.value as? String, "4"); XCTAssertFalse(app.buttons["recipe-servings-reset"].exists)
        action("recipe-history", app)
        XCTAssertTrue(app.navigationBars["Recipe History"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["recipe-version-1"].exists)
        app.buttons["Done"].tap(); action("recipe-edit", app)
        let yield = app.textFields["recipe-yield"]
        XCTAssertTrue(yield.waitForExistence(timeout: 5)); XCTAssertEqual(yield.value as? String, "4 servings")
    }
    @MainActor func testRecipeIsOneDishWithoutLinkActionsAndKeepsOwnedPhoto() throws {
        let app = launch(["--test-light"]); recipe("Braised Short Ribs", app)
        let hero = app.descendants(matching: .any).matching(identifier: "recipe-hero").firstMatch
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Recipe photo'"), object: hero)], timeout: 8), .completed)
        // Dish and Recipe are one Dish: there is no separate Link/Unlink relationship to manage.
        app.revealRecipeActions()
        XCTAssertTrue(app.buttons["recipe-edit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recipe-link"].exists); XCTAssertFalse(app.buttons["recipe-detach"].exists)
        shot("Recipe actions without Dish linking", app)
    }
    @MainActor func testAccessibleRecipeMenuAndFilters() throws {
        let app = launch(["--test-light", "--test-large-type"])
        app.openBibleFilterGroup("course"); XCTAssertTrue(app.buttons["bible-filter-option-soup"].waitForExistence(timeout: 5))
        app.buttons["bible-filter-option-soup"].tap(); app.buttons["filters-done"].tap()
        recipe("Lemon Soup", app); action("recipe-edit", app)
        XCTAssertTrue(app.textFields["recipe-edit-title"].waitForExistence(timeout: 5))
        shot("Stage 4 accessible Recipe editor", app)
    }
    @MainActor func testExactCookPhotoFallbackAndSharedSourceControls() throws {
        let app = launch(["--test-dark"]); recipe("Braised Short Ribs", app)
        action("recipe-edit", app)
        XCTAssertTrue(app.buttons["recipe-photo-remove"].waitForExistence(timeout: 5)); app.buttons["recipe-photo-remove"].tap(); app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.waitForRecipeReader(timeout: 8))
        let hero = app.descendants(matching: .any).matching(identifier: "recipe-hero").firstMatch
        func photo(_ value: String) {
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: hero)], timeout: 8), .completed)
        }
        photo("Dish family photo") // Without its own photo, the Recipe shows its Dish's photo.
        action("recipe-edit", app)
        XCTAssertTrue(app.buttons["recipe-photo-fixture"].waitForExistence(timeout: 5)); app.buttons["recipe-photo-fixture"].tap()
        let details = app.buttons["Details & source"]
        for _ in 0..<12 { if details.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(details.isHittable); details.tap()
        let course = app.buttons["recipe-course"]
        XCTAssertTrue(course.waitForExistence(timeout: 5)); XCTAssertEqual(course.label, "Course")
        let cuisine = app.buttons["recipe-cuisine"]
        for _ in 0..<4 { if cuisine.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(cuisine.isHittable); cuisine.tap()
        XCTAssertTrue(app.buttons["cuisine-clear"].waitForExistence(timeout: 5)); app.buttons["cuisine-clear"].tap()
        let source = app.buttons["recipe-source"]
        for _ in 0..<4 { if source.isHittable { break }; app.swipeUp() }
        // The same Source choices as a cook; a Recipe saved before them keeps its wording.
        XCTAssertTrue(source.isHittable); XCTAssertTrue(source.label.contains("The Home Cookbook"), source.label); source.tap()
        let cookbook = app.buttons["source-choice-cookbook"]
        XCTAssertTrue(cookbook.waitForExistence(timeout: 5)); cookbook.tap()
        let title = app.textFields["source-cookbook-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Zahav"); app.buttons["source-done"].tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5)); XCTAssertTrue(source.label.contains("Cookbook · Zahav"), source.label)
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.waitForRecipeReader(timeout: 8)); photo("Recipe photo")
        shot("Stage 4 exact cook fallback and independent Recipe replacement", app)
    }

    @MainActor func testOwnerCorrectionsReaderAndRankMyVersion() throws {
        let app = launch(["--test-dark", "--test-large-type"]); recipe("Braised Short Ribs", app)
        let attribution = app.staticTexts["recipe-attribution"], make = app.buttons["recipe-make"]
        XCTAssertEqual(attribution.label, "Created by Fixture Author"); XCTAssertLessThan(attribution.frame.minY, make.frame.minY)
        XCTAssertTrue(make.label.contains("Rank My Version"))
        let allergens = app.descendants(matching:.any).matching(identifier:"recipe-allergen-information").firstMatch
        // The heading's step count shares its identifier, so match the heading text itself.
        let method = app.staticTexts.matching(NSPredicate(format: "identifier == 'recipe-method-heading' AND label == 'Method'")).firstMatch
        XCTAssertTrue(method.exists); XCTAssertGreaterThan(allergens.frame.minY, method.frame.minY)
        XCTAssertFalse(app.staticTexts["Servings and times may include estimates. Adjust for your kitchen."].exists)
        for _ in 0..<6 { if make.isHittable && make.frame.maxY < app.tabBars.firstMatch.frame.minY { break }; app.swipeUp() }
        make.tap(); XCTAssertTrue(app.navigationBars["Rank My Version"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts["inherited-dish-name"].waitForExistence(timeout:5)); XCTAssertEqual(app.staticTexts["inherited-dish-name"].label,"Braised Short Ribs with Polenta")
        app.buttons["Cancel"].tap(); XCTAssertTrue(app.waitForRecipeReader(timeout: 8))
        app.revealRecipeActions(); XCTAssertFalse(app.buttons["recipe-link"].exists)
    }

}
