import XCTest

/// Combine Dishes (DISH_ORGANIZATION_PLAN §4, December 10, 2026): two Dishes logged separately become cooks of one
/// Dish under a new name, each cook keeps its old Dish name and its rank, and Undo puts them back.
final class CombineDishesUITests: StayGrubbyUITestCase {
    @MainActor private func rankDish(_ title: String, prefer: String?, _ app: XCUIApplication) {
        app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText(title)
        if app.buttons["cook-keyboard-done"].exists { app.buttons["cook-keyboard-done"].tap() }
        app.buttons["Continue"].tap(); app.buttons["Liked it"].tap()
        if let prefer {
            let choice = app.buttons["Prefer \(prefer)"]
            XCTAssertTrue(choice.waitForExistence(timeout: 10)); choice.tap()
        }
        XCTAssertTrue(app.buttons["ranking-result-close"].waitForExistence(timeout: 15)); app.buttons["ranking-result-close"].tap()
    }
    @MainActor private func row(_ text: String, _ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-' AND label CONTAINS %@", text)).firstMatch
    }

    @MainActor func testCombineTwoDishesUnderANewNameThenUndo() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--test-light", "--test-reduce-motion"]
        app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        rankDish("Mushroom Risotto", prefer: nil, app)
        rankDish("Pea Risotto", prefer: "Mushroom Risotto", app)

        // + → Combine Dishes: tick both, then type a new name.
        let menu = app.buttons["create-menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        let combine = app.buttons["combine-dishes"]
        for _ in 0..<3 where !combine.exists { menu.tap(); _ = combine.waitForExistence(timeout: 3) }
        combine.tap()
        for dish in ["Mushroom Risotto", "Pea Risotto"] {
            let pick = app.buttons["variation-dish-\(dish)"]
            XCTAssertTrue(pick.waitForExistence(timeout: 8)); pick.tap()
        }
        app.buttons["combine-next"].tap()
        let new = app.buttons["combine-name-new"]
        XCTAssertTrue(new.waitForExistence(timeout: 8)); new.tap()
        let field = app.textFields["combine-new-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText("Risotto")
        XCTAssertEqual(app.staticTexts["combine-preview"].label, "2 cooks · each keeps its score and rank")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Combine Dishes naming step"; shot.lifetime = .keepAlways; add(shot)
        app.buttons["combine-confirm"].tap()

        // One Dish, two cooks named after their old Dishes, in the same order; Undo is offered.
        XCTAssertTrue(app.buttons["toast-undo"].waitForExistence(timeout: 10))
        // Dishes view: the combined Dish is one row at its best cook; All Cooks keeps both cooks' ranks.
        XCTAssertTrue(row("Rank 1, Risotto — Mushroom Risotto", app).waitForExistence(timeout: 8))
        XCTAssertFalse(row("Pea Risotto", app).exists, "Dishes lists the combined Dish once")
        app.showAllVersions()
        let mushroom = row("Rank 1, Risotto — Mushroom Risotto", app), pea = row("Rank 2, Risotto — Pea Risotto", app)
        XCTAssertTrue(mushroom.waitForExistence(timeout: 8) && pea.exists, "Both cooks keep their rank under the combined Dish")
        let combined = XCTAttachment(screenshot: app.screenshot()); combined.name = "Combined with Undo"; combined.lifetime = .keepAlways; add(combined)

        app.buttons["toast-undo"].tap()
        XCTAssertTrue(row("Rank 1, Mushroom Risotto", app).waitForExistence(timeout: 10))
        XCTAssertTrue(row("Rank 2, Pea Risotto", app).exists)
        XCTAssertFalse(row("Risotto — ", app).exists, "Undo clears the Cook Names the combine set")
    }
}
