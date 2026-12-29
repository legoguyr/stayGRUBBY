import XCTest

/// The app opens on The Pass and its tab bar has an app-wide + (owner decision, December 28, 2026) offering New
/// Dish, New Cook (search your Dishes → Cook Again for the one chosen), New Recipe and Combine Dishes; a Dish page's ⋯ offers Edit Dish and Edit Recipe on both tabs.
final class CreateAndEditMenuUITests: StayGrubbyUITestCase {
    @MainActor private func launch(onGrubRank: Bool = true, _ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--recipes-review",
                               "--discovery-fixture", "--bible-review", "--test-reduce-motion", "--test-light"] + extra
        app.launchWithReviewOptions(onGrubRank: onGrubRank)
        if onGrubRank { XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15)) }
        return app
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @MainActor func testPlusAsksNewDishOrNewCookAndNewCookPicksADish() throws {
        let app = launch()
        let plus = app.createButton
        XCTAssertTrue(plus.waitForExistence(timeout: 10), app.debugDescription)
        plus.tap()
        XCTAssertTrue(app.buttons["new-dish"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["new-cook"].exists)
        XCTAssertTrue(app.buttons["new-recipe"].exists && app.buttons["combine-dishes"].exists)
        shot("Create choices", app)

        // New Dish → the Rank a Dish form.
        app.buttons["new-dish"].tap()
        XCTAssertTrue(app.textFields["dish-name"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(plus.waitForExistence(timeout: 10))

        // New Cook → the Dish picker → Cook Again for the chosen Dish.
        plus.tap()
        XCTAssertTrue(app.buttons["new-cook"].waitForExistence(timeout: 5)); app.buttons["new-cook"].tap()
        XCTAssertTrue(app.navigationBars["New Cook"].waitForExistence(timeout: 10))
        let search = app.textFields["parent-dish-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let dish = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'choose-dish-'")).firstMatch
        XCTAssertTrue(dish.waitForExistence(timeout: 5)); shot("New Cook · choose a Dish", app)
        dish.tap()
        let started = app.buttons["cook-again-recipe"].waitForExistence(timeout: 10)
            || app.staticTexts["inherited-dish-name"].waitForExistence(timeout: 5)
        XCTAssertTrue(started, "New Cook should open Cook Again for the chosen Dish: \(app.debugDescription)")
        shot("New Cook · Cook Again", app)
    }

    /// Every launch opens The Pass, and + works there before Grub Rank has ever been on screen, without leaving the tab.
    @MainActor func testOpensOnThePassAndPlusWorksOnEveryTab() throws {
        let app = launch(onGrubRank: false)
        let pass = app.tabBars.buttons["The Pass"]
        XCTAssertTrue(pass.waitForExistence(timeout: 15)); XCTAssertTrue(pass.isSelected, app.debugDescription)
        XCTAssertFalse(app.rankingHeader.exists)
        XCTAssertEqual(app.tabBars.buttons.count, 4)
        // + stands apart, to the right of every page.
        let plus = app.createButton.frame, kitchen = app.tabBars.buttons["My Kitchen"].frame
        XCTAssertGreaterThanOrEqual(plus.minX, kitchen.maxX, "+ \(plus), My Kitchen \(kitchen)")
        XCTAssertLessThanOrEqual(plus.maxX, app.frame.maxX)
        shot("Opens on The Pass", app)

        app.revealCreation(); app.buttons["new-dish"].tap()
        XCTAssertTrue(app.textFields["dish-name"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.textFields["dish-name"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(pass.isSelected, "+ never becomes the open tab")

        app.tabBars.buttons["My Kitchen"].tap()
        XCTAssertTrue(app.buttons["settings-open"].waitForExistence(timeout: 10))
        app.tapNewRecipe()
        XCTAssertTrue(app.buttons["bible-manual"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["bible-manual"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["My Kitchen"].isSelected)

        // + also works on a page pushed inside a tab, and closing it returns to that page.
        app.buttons["settings-open"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        app.revealCreation(); shot("Create over a pushed page", app)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["new-dish"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Settings"].exists)

        // A second launch still opens The Pass, whatever tab was open last.
        app.terminate(); app.launchWithReviewOptions(onGrubRank: false)
        XCTAssertTrue(pass.waitForExistence(timeout: 15)); XCTAssertTrue(pass.isSelected)
    }

    @MainActor func testCreateChoicesScrollAtLargeType() throws {
        let app = launch(["--test-large-type"])
        app.revealCreation()
        let last = app.buttons["combine-dishes"]
        XCTAssertTrue(last.waitForExistence(timeout: 5)); shot("Create choices at large type", app)
        for _ in 0..<4 where !last.isHittable { app.swipeUp() }
        XCTAssertTrue(last.isHittable, app.debugDescription)
        last.tap()
        XCTAssertTrue(app.buttons["combine-next"].waitForExistence(timeout: 10))
    }

    @MainActor func testDishPageEditOffersEditDishAndEditRecipeOnBothTabs() throws {
        let app = launch()
        app.openRecipes()
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Braised Short Ribs'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10)); entry.tap()
        let tabs = app.segmentedControls["dish-tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))

        // Recipe tab: ⋯ leads with Edit Dish, then Edit Recipe.
        XCTAssertTrue(tabs.buttons["Recipe"].isSelected)
        let recipeMenu = app.buttons["recipe-actions"]
        XCTAssertTrue(recipeMenu.waitForExistence(timeout: 10)); recipeMenu.tap()
        XCTAssertTrue(app.menuItem("recipe-edit-dish").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.menuItem("recipe-edit").exists)
        shot("Recipe tab ⋯ · Edit Dish and Edit Recipe", app)
        app.menuItem("recipe-edit-dish").tap()
        XCTAssertTrue(app.navigationBars["Edit Dish"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].firstMatch.tap()

        // Dish tab: the same two edits.
        XCTAssertTrue(tabs.waitForExistence(timeout: 10)); tabs.buttons["Dish"].tap()
        let dishMenu = app.buttons["cook-more-actions"]
        XCTAssertTrue(dishMenu.waitForExistence(timeout: 10)); dishMenu.tap()
        XCTAssertTrue(app.menuItem("detail-edit-cook").waitForExistence(timeout: 5))
        XCTAssertEqual(app.menuItem("detail-edit-cook").label, "Edit Dish")
        XCTAssertTrue(app.menuItem("dish-edit-recipe").exists, app.debugDescription)
        shot("Dish tab ⋯ · Edit Dish and Edit Recipe", app)
        app.menuItem("dish-edit-recipe").tap()
        XCTAssertTrue(app.navigationBars["Edit Recipe"].waitForExistence(timeout: 10), app.debugDescription)
    }
}
