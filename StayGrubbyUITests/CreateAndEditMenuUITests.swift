import XCTest

/// Owner steer, December 10, 2026: Grub Rank's + asks New Dish or New Cook (New Cook → search your Dishes →
/// Cook Again for the one chosen), and a Dish page's ⋯ offers Edit Dish and Edit Recipe on both tabs.
final class CreateAndEditMenuUITests: StayGrubbyUITestCase {
    @MainActor private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--recipes-review",
                               "--discovery-fixture", "--bible-review", "--test-reduce-motion", "--test-light"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        return app
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    @MainActor func testPlusAsksNewDishOrNewCookAndNewCookPicksADish() throws {
        let app = launch()
        let plus = app.buttons["create-menu"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10), app.debugDescription)
        plus.tap()
        XCTAssertTrue(app.buttons["new-dish"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["new-cook"].exists)
        XCTAssertFalse(app.buttons["new-recipe"].exists, "Recipes are added in Food Bible")
        shot("Grub Rank + menu", app)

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

    @MainActor func testDishPageEditOffersEditDishAndEditRecipeOnBothTabs() throws {
        let app = launch()
        app.tabBars.buttons["Food Bible"].tap()
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Braised Short Ribs'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10)); entry.tap()
        let tabs = app.segmentedControls["dish-tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))

        // Recipe tab: ⋯ leads with Edit Dish, then Edit Recipe.
        XCTAssertTrue(tabs.buttons["Recipe"].isSelected)
        let recipeMenu = app.buttons["recipe-actions"]
        XCTAssertTrue(recipeMenu.waitForExistence(timeout: 10)); recipeMenu.tap()
        XCTAssertTrue(app.buttons["recipe-edit-dish"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["recipe-edit"].exists)
        shot("Recipe tab ⋯ · Edit Dish and Edit Recipe", app)
        app.buttons["recipe-edit-dish"].tap()
        XCTAssertTrue(app.navigationBars["Edit Dish"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].firstMatch.tap()

        // Dish tab: the same two edits.
        XCTAssertTrue(tabs.waitForExistence(timeout: 10)); tabs.buttons["Dish"].tap()
        let dishMenu = app.buttons["cook-more-actions"]
        XCTAssertTrue(dishMenu.waitForExistence(timeout: 10)); dishMenu.tap()
        XCTAssertTrue(app.buttons["detail-edit-cook"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["detail-edit-cook"].label, "Edit Dish")
        XCTAssertTrue(app.buttons["dish-edit-recipe"].exists, app.debugDescription)
        shot("Dish tab ⋯ · Edit Dish and Edit Recipe", app)
        app.buttons["dish-edit-recipe"].tap()
        XCTAssertTrue(app.navigationBars["Edit Recipe"].waitForExistence(timeout: 10), app.debugDescription)
    }
}
