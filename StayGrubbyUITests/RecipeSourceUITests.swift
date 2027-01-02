import XCTest

/// Recipe sources (owner-approved design, January 1, 2027): the line under the name, the Source window and a book's page.
final class RecipeSourceUITests: StayGrubbyUITestCase {
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor func testCookbookSourceShowsUnderTheNameFillsTheDishAndOpensItsBook() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--discovery-fixture", "--bible-review", "--stage4-review", "--recipe-photo-review", "--test-reduce-motion", "--test-dark"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        app.openRecipes()
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Braised Short Ribs'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 8)); entry.press(forDuration: 0.2)
        XCTAssertTrue(app.waitForRecipeReader(timeout: 8))
        func line(_ text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'food-source' AND label == %@", text)).firstMatch
        }
        XCTAssertTrue(line("From The Home Cookbook").waitForExistence(timeout: 5), app.debugDescription)

        let menu = app.buttons["recipe-actions"]; XCTAssertTrue(menu.waitForExistence(timeout: 5)); menu.tap()
        XCTAssertTrue(app.buttons["recipe-edit"].waitForExistence(timeout: 5)); app.buttons["recipe-edit"].press(forDuration: 0.2)
        let details = app.buttons["Details & source"]
        XCTAssertTrue(details.waitForExistence(timeout: 8))
        for _ in 0..<12 { if details.isHittable { break }; app.swipeUp() }
        details.tap()
        let source = app.buttons["recipe-source"]
        for _ in 0..<6 { if source.isHittable { break }; app.swipeUp() }
        source.tap()
        let cookbook = app.buttons["source-choice-cookbook"]
        XCTAssertTrue(cookbook.waitForExistence(timeout: 5))
        for kind in ["myOwn", "online", "restaurant", "friendFamily", "sousChef", "other"] { XCTAssertTrue(app.buttons["source-choice-\(kind)"].exists, kind) }
        // Cancel keeps what was there.
        cookbook.tap(); app.buttons["source-cancel"].tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5)); XCTAssertTrue(source.label.contains("The Home Cookbook"), source.label); source.tap()
        XCTAssertTrue(cookbook.waitForExistence(timeout: 5)); cookbook.tap()
        // The fixture's Dish came from Zahav, so the book is offered.
        XCTAssertTrue(app.buttons["source-book-Zahav"].waitForExistence(timeout: 5), app.debugDescription)
        func type(_ id: String, _ text: String) {
            let field = app.textFields[id]; XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText(text)
        }
        type("source-cookbook-title", "Sunday in Sicily"); type("source-cookbook-author", "Sample Author"); type("source-cookbook-page", "112")
        shot("Source window", app)
        app.buttons["source-done"].tap()
        XCTAssertTrue(source.waitForExistence(timeout: 5)); XCTAssertTrue(source.label.contains("Cookbook · Sunday in Sicily"), source.label)
        app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.waitForRecipeReader(timeout: 8))
        let saved = line("From Sunday in Sicily, Sample Author · page 112")
        XCTAssertTrue(saved.waitForExistence(timeout: 8), app.debugDescription)
        for _ in 0..<3 { if saved.isHittable { break }; app.swipeUp() }
        shot("Source line under the Recipe name", app)
        saved.tap()
        XCTAssertTrue(app.staticTexts["book-title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["book-detail"].label, "Sample Author · 1 Recipe")
        XCTAssertTrue(app.buttons["book-row-Braised Short Ribs with Polenta"].waitForExistence(timeout: 5), app.debugDescription)
        shot("Recipes from this book", app)
    }
}
