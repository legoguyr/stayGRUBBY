import XCTest

final class DishSourceUITests: StayGrubbyUITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testOptionalSourceEntrySwitchAndRemoval() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))

        func tapWhenVisible(_ element: XCUIElement) {
            if element.identifier == "dish-source-type" { app.openCookingDetails(); element.press(forDuration: 0.2); return }
            if element.identifier == "save-cook-metadata" || element.label == "Continue" { app.closeCookingDetails() }
            for _ in 0..<6 {
                let isRootField = ["dish-source-type", "dish-name"].contains(element.identifier)
                if isRootField ? app.cookingFieldIsVisible(element) : (element.exists && element.isHittable) { element.press(forDuration: 0.2); return }
                if isRootField { app.scrollCookingFormToward(element) } else { app.swipeUp() }
            }
            XCTFail("Could not reach \(element)")
        }
        func fill(_ field: XCUIElement, _ value: String) {
            tapWhenVisible(field)
            field.typeText(value)
            let done = app.buttons["cook-keyboard-done"]
            if done.exists { done.press(forDuration: 0.2) }
            else if app.keyboards.buttons["return"].exists { app.keyboards.buttons["return"].tap() }
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        }
        func source(_ sentence: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label == %@", "food-source", sentence)).firstMatch
        }
        func chooseSource(_ name: String) {
            // Source lives in the Details sheet ("This Dish"); open it before resolving the row.
            app.openCookingDetails()
            let source = app.buttons["dish-source-type"]
            XCTAssertTrue(source.waitForExistence(timeout: 5), app.debugDescription); source.press(forDuration: 0.2)
            let destination = app.navigationBars["Source"]
            if !destination.waitForExistence(timeout: 3), app.cookingFieldIsVisible(source) {
                source.press(forDuration: 0.2)
            }
            XCTAssertTrue(destination.waitForExistence(timeout: 5), app.debugDescription)
            let option = app.buttons[name]
            XCTAssertTrue(option.waitForExistence(timeout: 5), "Missing source option \(name): \(app.debugDescription)")
            option.tap()
            if name == "My Own" { tapWhenVisible(app.buttons["source-done"]) }
        }
        app.revealCreation()
        tapWhenVisible(app.buttons["new-dish"])
        fill(app.textFields["dish-name"], "Pasta")
        chooseSource("Cookbook")
        fill(app.textFields["source-cookbook-title"], "Zahav")
        XCTAssertFalse(app.textFields["Author(s)"].exists)
        XCTAssertFalse(app.textFields["Recipe / dish name"].exists)
        XCTAssertFalse(app.textFields["Page (optional)"].exists)
        tapWhenVisible(app.buttons["source-done"])
        tapWhenVisible(app.buttons["Continue"])
        tapWhenVisible(app.buttons["Liked it"])
        XCTAssertTrue(app.buttons["ranking-result-close"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Save Cook"].exists)
        tapWhenVisible(app.buttons["ranking-result-close"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", Pasta, score ")).firstMatch
        func openRow() {
            for _ in 0..<3 {
                tapWhenVisible(row)
                if app.navigationBars["Dish Details"].waitForExistence(timeout: 5) { return }
            }
            XCTFail("Could not open the saved Pasta cook: \(app.debugDescription)")
        }
        openRow()
        XCTAssertTrue(source("From Zahav").waitForExistence(timeout: 15))


        app.cookAction("detail-edit-cook").press(forDuration: 0.2)
        chooseSource("Restaurant")
        fill(app.textFields["source-restaurant-name"], "Carbone")
        XCTAssertFalse(app.textFields["Original dish name"].exists)
        tapWhenVisible(app.buttons["source-done"])
        tapWhenVisible(app.buttons["save-cook-metadata"])
        XCTAssertTrue(source("Inspired by Carbone").waitForExistence(timeout: 15))
        XCTAssertFalse(source("From Zahav").exists)

        app.cookAction("detail-edit-cook").press(forDuration: 0.2)
        chooseSource("Remove Source")
        tapWhenVisible(app.buttons["save-cook-metadata"])
        XCTAssertTrue(app.buttons["cook-more-actions"].waitForExistence(timeout: 15))
        XCTAssertFalse(source("Inspired by Carbone").exists)
        app.terminate(); app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        openRow()
        XCTAssertFalse(source("Inspired by Carbone").exists)
        app.cookAction("detail-edit-cook").press(forDuration: 0.2)
        chooseSource("My Own")
        XCTAssertFalse(app.textFields["source-online-url"].exists)
        tapWhenVisible(app.buttons["save-cook-metadata"])
        XCTAssertTrue(source("My own Dish").waitForExistence(timeout: 15))
        app.cookAction("detail-edit-cook").press(forDuration: 0.2)
        chooseSource("Online")
        XCTAssertTrue(app.buttons["source-choice-myOwn"].exists)
        XCTAssertTrue(app.buttons["source-choice-cookbook"].exists)
        XCTAssertTrue(app.buttons["source-choice-restaurant"].exists)
        XCTAssertTrue(app.buttons["source-choice-friendFamily"].exists)
        XCTAssertTrue(app.buttons["source-choice-other"].exists)
        XCTAssertFalse(app.buttons["Online Recipe"].exists)
        XCTAssertFalse(app.buttons["Social Media"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Simplified Source choices"; attachment.lifetime = .keepAlways; add(attachment)
        let url = "https://example.com/pasta?x=1#steps"
        fill(app.textFields["source-online-url"], url)
        tapWhenVisible(app.buttons["source-done"])
        tapWhenVisible(app.buttons["save-cook-metadata"])
        let savedURL = source("From example.com")
        for _ in 0..<5 { if savedURL.exists { break }; app.swipeUp() }
        XCTAssertTrue(savedURL.exists)
        app.terminate(); app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        openRow()
        for _ in 0..<5 { if savedURL.exists { break }; app.swipeUp() }
        XCTAssertTrue(savedURL.exists)
    }
}
