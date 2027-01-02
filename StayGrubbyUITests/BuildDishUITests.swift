import XCTest

/// Recipe Box → Components, then Build a Dish (RECIPE_COMPONENTS_PLAN.md).
final class BuildDishUITests: StayGrubbyUITestCase {
    @MainActor private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--recipes-review", "--recipe-import-review",
                               "--bible-v2-empty", "--score-unlock-fixture", "1", "--test-reduce-motion", "--test-light"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 20))
        return app
    }
    @MainActor private func tap(_ element: XCUIElement, _ app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), app.debugDescription, line: line)
        for _ in 0..<8 where !element.isHittable { app.swipeUp() }
        element.tap()
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor private func starting(_ prefix: String, _ text: String, _ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", prefix, text)).firstMatch
    }
    /// New Component from a name, drafted and saved.
    @MainActor private func makeComponent(_ name: String, _ app: XCUIApplication) {
        let text = app.textViews["component-text"]
        if !text.waitForExistence(timeout: 3) { tap(app.buttons["recipe-disclosure-continue"], app) }
        XCTAssertTrue(text.waitForExistence(timeout: 8)); text.tap(); text.typeText(name)
        app.swipeUp(); tap(app.buttons["component-create"], app)
        let title = app.textFields["recipe-edit-title"]; XCTAssertTrue(title.waitForExistence(timeout: 10)); XCTAssertEqual(title.value as? String, name)
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.buttons["recipe-save"].waitForNonExistence(timeout: 10))
    }

    @MainActor func testMakeComponentsThenBuildADishShowsMadeWith() {
        let app = launch()
        app.openRecipeBox("Components"); shot("Components empty", app)
        tap(app.buttons["component-new"], app); makeComponent("Tomato Sauce", app)
        let sauce = starting("bible-entry-", "Tomato Sauce", app)
        XCTAssertTrue(sauce.waitForExistence(timeout: 10)); XCTAssertTrue(sauce.label.contains("Not in a Dish yet"), sauce.label)
        app.segmentedControls["recipe-box-sections"].buttons["Recipes"].tap()
        XCTAssertFalse(starting("bible-entry-", "Tomato Sauce", app).exists, "A Component is never listed as a Recipe")
        app.segmentedControls["recipe-box-sections"].buttons["Components"].tap()

        tap(app.buttons["component-build"], app); tap(app.buttons["build-pick"], app)
        tap(starting("component-pick-", "Tomato Sauce", app), app)
        tap(app.buttons["component-picker-new"], app); makeComponent("Steak", app)
        shot("Pick Components", app)
        let next = app.buttons["build-continue"]
        expectation(for: NSPredicate(format: "label == 'Continue with 2'"), evaluatedWith: next); waitForExpectations(timeout: 10)
        next.tap()
        let name = app.textFields["build-name"].exists ? app.textFields["build-name"] : app.textViews["build-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Steak Night"); shot("Arrange", app)
        app.swipeUp(); tap(app.buttons["build-separate"], app)
        XCTAssertTrue(app.textFields["recipe-edit-title"].waitForExistence(timeout: 10)); app.buttons["recipe-save"].tap()
        app.skipRankPrompt()

        app.segmentedControls["recipe-box-sections"].buttons["Recipes"].tap()
        tap(starting("bible-entry-", "Steak Night", app), app)
        tap(app.buttons["made-with-Tomato Sauce"], app)
        XCTAssertTrue(app.buttons["made-with-swap"].waitForExistence(timeout: 10), app.debugDescription); shot("Made With", app)
    }

    @MainActor func testDescribeItOffersDirectionsWithOptions() {
        let app = launch()
        app.openRecipeBox("Components")
        tap(app.buttons["component-new"], app); makeComponent("Peppercorn Sauce", app)
        tap(app.buttons["component-build"], app); tap(app.buttons["build-describe"], app)
        let text = app.textViews["build-description"]
        if !text.waitForExistence(timeout: 3) { tap(app.buttons["recipe-disclosure-continue"], app) }
        XCTAssertTrue(text.waitForExistence(timeout: 8)); text.tap(); text.typeText("Steak dinner")
        app.swipeUp(); tap(app.buttons["build-ideas"], app)
        tap(app.buttons["build-idea-0"], app)
        XCTAssertTrue(app.buttons["build-option-Peppercorn Sauce"].waitForExistence(timeout: 8)); XCTAssertTrue(app.buttons["build-option-Chimichurri"].exists); shot("Options", app)
        tap(app.buttons["build-options-continue"], app)
        XCTAssertTrue(app.buttons["build-amount-0"].waitForExistence(timeout: 10), app.debugDescription)
    }
}
