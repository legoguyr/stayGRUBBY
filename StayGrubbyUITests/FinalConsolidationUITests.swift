import XCTest

/// Final pre-release UI consolidation (December 10, 2026): Dish | Recipe only, every cook on the Dish tab with
/// its own rank and score, Recipe-scoped statistics, recorded Recipe revisions on cooks and in Recipe History,
/// statistics that never clip, and The Pass's two side-by-side post actions.
final class FinalConsolidationUITests: StayGrubbyUITestCase {
    @MainActor private func launch(_ extra: [String] = ["--test-light"]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--recipes-review",
                               "--discovery-fixture", "--bible-review", "--test-reduce-motion"] + extra
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        return app
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor private func reach(_ element: XCUIElement, _ app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 4)
        for _ in 0..<10 where !(element.exists && element.isHittable) { app.swipeUp(); _ = element.waitForExistence(timeout: 1) }
        XCTAssertTrue(element.exists, "Could not reach \(element)")
    }
    @MainActor private func openBraisedShortRibs(_ app: XCUIApplication) {
        app.openRecipes()
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Braised Short Ribs'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10)); entry.tap()
        XCTAssertTrue(app.segmentedControls["dish-tabs"].waitForExistence(timeout: 10))
    }
    /// Every statistic is fully inside the window (no clipped "Remak…" labels).
    @MainActor private func assertStatsFit(_ ids: [String], _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let width = app.windows.firstMatch.frame.maxX
        for id in ids {
            let stat = app.descendants(matching: .any)[id]
            guard stat.exists else { continue }
            XCTAssertLessThanOrEqual(stat.frame.maxX, width + 0.5, "\(id) runs past the screen: \(stat.frame)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(stat.frame.minX, -0.5, file: file, line: line)
        }
    }

    @MainActor func testDishAndRecipeTabsWithEveryCookAndScopedRecipeStatistics() throws {
        let app = launch()
        openBraisedShortRibs(app)
        let tabs = app.segmentedControls["dish-tabs"]
        XCTAssertEqual(tabs.buttons.count, 2, "Dish | Recipe only")
        XCTAssertFalse(tabs.buttons["Cooks"].exists)

        // Recipe tab: statistics for this Recipe only — your cooks made from it, never the whole Dish.
        XCTAssertTrue(tabs.buttons["Recipe"].isSelected)
        let recipeCooks = app.descendants(matching: .any)["recipe-stat-cooks"]
        XCTAssertTrue(recipeCooks.waitForExistence(timeout: 10), app.debugDescription)
        let recipeLabel = recipeCooks.label
        XCTAssertTrue(recipeLabel.hasSuffix("from this Recipe"), recipeLabel)
        XCTAssertTrue(app.descendants(matching: .any)["recipe-stat-average"].exists)
        assertStatsFit(["recipe-stat-cooks", "sous-remakes", "recipe-stat-average"], app)
        shot("Recipe tab · Recipe-scoped statistics", app)

        // Dish tab: the shown cook, the Dish's statistics, then every cook with its own rank and score.
        tabs.buttons["Dish"].tap()
        let dishCooks = app.descendants(matching: .any)["dish-stat-cooks"]
        XCTAssertTrue(dishCooks.waitForExistence(timeout: 5)); XCTAssertTrue(dishCooks.label.hasSuffix("of this Dish"), dishCooks.label)
        XCTAssertNotEqual(dishCooks.label, recipeLabel, "Dish and Recipe counts keep their own scope")
        let shownName = app.staticTexts["detail-cook-name"].firstMatch.label
        assertStatsFit(["dish-stat-cooks", "sous-remakes", "dish-stat-average"], app)
        shot("Dish tab · statistics", app)
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'version-row-'"))
        reach(rows.firstMatch, app)
        XCTAssertGreaterThanOrEqual(rows.count, 2, "All Cooks on the Dish tab")
        // The cook made from the Recipe says which revision it used (recorded evidence only).
        let fromRecipe = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'version-row-' AND label CONTAINS 'Recipe rev. 1'")).firstMatch
        XCTAssertTrue(fromRecipe.exists, "The recorded revision is shown on its cook")
        shot("Dish tab · All Cooks with the Recipe revision", app)
        // Another cook opens its own page: its own name, score and rank, never merged with the shown cook.
        let other = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'version-row-' AND NOT (label CONTAINS %@)", shownName)).firstMatch
        reach(other, app); other.tap()
        XCTAssertTrue(app.descendants(matching: .any)["dish-cook-score"].waitForExistence(timeout: 8))
        XCTAssertNotEqual(app.staticTexts["detail-cook-name"].firstMatch.label, shownName)
    }

    @MainActor func testRecipeHistoryShowsTheRevisionYouCooked() throws {
        let app = launch()
        openBraisedShortRibs(app)
        let link = app.buttons["recipe-history-link"]
        reach(link, app); link.tap()
        // The marker is part of the revision's row (a button), so it is read from the row's label.
        let row = app.buttons["recipe-version-1"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        let cooked = NSPredicate(format: "label CONTAINS 'You cooked this revision'")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: cooked, object: row)], timeout: 8), .completed, row.label)
        shot("Recipe History · revision you cooked", app)
    }

    @MainActor func testStatisticsNeverClipAtLargeTextOrInDark() throws {
        for extra in [["--test-large-type", "--test-light"], ["--test-dark"]] {
            let app = launch(extra)
            openBraisedShortRibs(app)
            XCTAssertTrue(app.descendants(matching: .any)["recipe-stat-cooks"].waitForExistence(timeout: 10))
            assertStatsFit(["recipe-stat-cooks", "sous-remakes", "recipe-stat-average"], app)
            app.segmentedControls["dish-tabs"].buttons["Dish"].tap()
            let stat = app.descendants(matching: .any)["dish-stat-average"]
            reach(stat, app)
            assertStatsFit(["dish-stat-cooks", "sous-remakes", "dish-stat-average"], app)
            shot("Dish statistics \(extra.joined(separator: " "))", app)
            app.terminate()
        }
    }

    @MainActor func testPassPostActionsAreTwoCompactButtonsSideBySide() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--social-review-feed",
                               "--recipes-review", "--recipes-review-feed", "--test-light", "--test-reduce-motion"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        app.tabBars.buttons["The Pass"].tap()
        let id = "20000000-0000-0000-0000-000000000001"
        let open = app.buttons["post-open-\(id)"]
        XCTAssertTrue(open.waitForExistence(timeout: 8)); open.tap()
        let make = app.buttons["recreate-\(id)"], recipe = app.buttons["post-recipe"]
        reach(make, app); XCTAssertTrue(recipe.exists)
        XCTAssertEqual(make.frame.midY, recipe.frame.midY, accuracy: 2, "Make My Version | View Recipe side by side")
        XCTAssertGreaterThanOrEqual(make.frame.height, 44)
        XCTAssertFalse(app.staticTexts["Cook it your way and rank it in your Grub Rank"].exists, "No explanatory paragraph")
        shot("Post page · Make My Version | View Recipe", app)
        // Straight to the ranking form for this Dish, with no page in between (owner request, December 29, 2026).
        // The credit is recorded by the claim the form opens with, and shows on the post.
        make.tap()
        let name = app.textFields["dish-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10)); XCTAssertEqual(name.value as? String, "Harissa Chicken with Roasted Peppers")
    }
}
