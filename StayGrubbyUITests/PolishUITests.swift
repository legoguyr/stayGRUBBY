import XCTest

final class PolishUITests: StayGrubbyUITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    @MainActor private func tap(_ element: XCUIElement, app: XCUIApplication) {
        if element.identifier == "cook-contains" { app.openCookingDetails(); element.press(forDuration: 0.2); return }
        if element.identifier == "save-cook-metadata" || element.label == "Continue" || element.label == "Cancel" { app.closeCookingDetails() }
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        for _ in 0..<12 {
            // XCTest can report a scrolled-off form row as hittable even when
            // its point is covered by the pinned Save/Continue action. Reveal
            // the actual row before tapping; never accidentally save the editor.
            let footer = app.buttons["save-cook-metadata"].exists ? app.buttons["save-cook-metadata"] : app.buttons["Continue"]
            let isFooter = element.identifier == "save-cook-metadata" || element.label == "Continue"
            let coveredByFooter = footer.exists && !isFooter && element.frame.maxY > footer.frame.minY
            if element.isHittable && !coveredByFooter { element.tap(); return }
            app.swipeUp()
        }
        XCTFail("Could not reach \(element)")
    }
    @MainActor private func transition(_ element: XCUIElement, to next: XCUIElement, app: XCUIApplication) {
        tap(element, app: app)
        if next.waitForExistence(timeout: 5) { return }
        if element.exists && element.isHittable { element.tap() }
        XCTAssertTrue(next.waitForExistence(timeout: 10))
    }
    @MainActor private func row(_ text: String, app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-' AND label CONTAINS %@", text)).firstMatch
    }
    @MainActor private func openDetail(_ text: String, app: XCUIApplication) {
        // Full-suite recordings/hierarchies show occasional synthesized row
        // taps leaving Rankings open. Require the actual destination before
        // editing, with bounded retries; preserve every domain assertion.
        for _ in 0..<3 {
            tap(row(text, app: app), app: app)
            if app.navigationBars["Dish Details"].waitForExistence(timeout: 5) { return }
            app.activate()
        }
        XCTFail("Could not open \(text): \(app.debugDescription)")
    }
    /// Edit Cook lives in the cook's ⋯ menu (Dish page actions).
    @MainActor private func editCook(app: XCUIApplication) {
        app.cookAction("detail-edit-cook").tap()
        XCTAssertTrue(app.textFields["dish-name"].waitForExistence(timeout: 10))
    }
    @MainActor private func closeContains(app: XCUIApplication) {
        let done = app.buttons["contains-done"]
        tap(done, app: app)
        // The failure recording showed the Contains sheet still covering the
        // editor after a synthesized tap. Confirm dismissal before reaching
        // for the editor's Cancel/Save controls, with one bounded retry.
        if !done.waitForNonExistence(timeout: 5), done.exists && done.isHittable { done.tap() }
        XCTAssertTrue(done.waitForNonExistence(timeout: 10))
    }
    @MainActor private func capture(_ title: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = title
        attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor func testAutomaticResultPersistsBeforeCloseAndCanceledDraftCreatesNothing() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication(); app.launchArguments = ["--ui-test-store", UUID().uuidString, "--test-reduce-motion"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        // Stage B: an empty library has no Sort control; this flow ranks a single cook.
        XCTAssertFalse(app.buttons["ranking-sort"].exists)
        app.revealCreation(); tap(app.buttons["new-dish"], app: app)
        tap(app.textFields["dish-name"], app: app); app.textFields["dish-name"].typeText("Canceled Soup\n")
        tap(app.buttons["Continue"], app: app); tap(app.buttons["Cancel"], app: app)
        // Started ranking: Cancel asks first (December 18, 2026).
        tap(app.alerts.buttons.matching(identifier: "cook-discard").firstMatch, app: app)
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 10))
        XCTAssertFalse(row("Canceled Soup", app: app).exists)
        app.revealCreation(); tap(app.buttons["new-dish"], app: app)
        tap(app.textFields["dish-name"], app: app); app.textFields["dish-name"].typeText("Roasted Carrots\n")
        tap(app.buttons["Continue"], app: app); tap(app.buttons["Liked it"], app: app)
        XCTAssertTrue(app.buttons["ranking-result-close"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Save Cook"].exists)
        XCTAssertEqual(app.staticTexts["result-rank"].label, "#1 overall")
        XCTAssertFalse(app.staticTexts["result-score"].exists)
        XCTAssertTrue(app.images["score-locked"].exists)
        XCTAssertFalse(app.buttons["result-share-dish"].exists)
        capture("Automatically saved ranking result", app: app)
        // Relaunch without closing proves the result is feedback for an already saved transaction.
        app.terminate(); app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        let saved = row("Roasted Carrots", app: app)
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertTrue(saved.label.hasPrefix("Rank 1,"))
        XCTAssertTrue(saved.label.hasSuffix("score locked"))
        XCTAssertFalse(saved.label.contains("5.5"))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-' AND label CONTAINS 'Roasted Carrots'")).count, 1)
        XCTAssertFalse(row("Canceled Soup", app: app).exists)
    }
    @MainActor func testContainsEditPersistenceAndCourseFilterWithIndependentClear() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication(); app.launchArguments = ["--ui-test-store", UUID().uuidString, "--discovery-fixture"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
            app.showAllVersions()
        openDetail("Golden sear", app: app); editCook(app: app)
        app.openCookingDetails() // Contains is in the Edit Cook form's Details sheet.
        transition(app.buttons["cook-contains"], to: app.buttons["contains-done"], app: app)
        tap(app.buttons["contains-milk"], app: app); tap(app.buttons["contains-wheat"], app: app)
        closeContains(app: app); tap(app.buttons["save-cook-metadata"], app: app)
        XCTAssertTrue(app.staticTexts["detail-contains"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["detail-contains"].label.contains("Milk"))
        app.terminate(); app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        openDetail("Golden sear", app: app); editCook(app: app)
        app.openCookingDetails() // Contains is in the Edit Cook form's Details sheet.
        transition(app.buttons["cook-contains"], to: app.buttons["contains-done"], app: app)
        XCTAssertEqual(app.buttons["contains-milk"].value as? String, "Selected")
        XCTAssertEqual(app.buttons["contains-wheat"].value as? String, "Selected")
        closeContains(app: app); tap(app.buttons["Cancel"], app: app)
        tap(app.navigationBars.buttons.firstMatch, app: app)
        // Grub Rank filters are Course · Cuisine (Avoid and Dietary moved to Food Bible, November 9, 2026; Avoid
        // matching stays covered by CookingDiscoveryTests). Any-of within a group, true global ranks kept.
        app.openRankingFilterGroup("course")
        tap(app.buttons["filter-course-main"], app: app); tap(app.buttons["filter-course-dessert"], app: app)
        tap(app.buttons["filters-done"], app: app)
        XCTAssertTrue(row("Golden sear", app: app).waitForExistence(timeout: 10))
        XCTAssertTrue(row("Golden sear", app: app).label.hasPrefix("Rank 2,"))
        XCTAssertTrue(row("Sea Bass", app: app).label.hasPrefix("Rank 3,"))
        XCTAssertTrue(row("Apple Cake", app: app).label.hasPrefix("Rank 5,"), "Filters never renumber")
        XCTAssertFalse(row("Lemon Pasta", app: app).exists)
        // A course with no cooks shows the empty state.
        app.openRankingFilterGroup("course")
        tap(app.buttons["filter-course-main"], app: app); tap(app.buttons["filter-course-dessert"], app: app)
        tap(app.buttons["filter-course-soup"], app: app)
        tap(app.buttons["filters-done"], app: app)
        XCTAssertTrue(app.staticTexts["No filter matches"].waitForExistence(timeout: 10))
        // Clearing the group restores every cook with its rank.
        app.openRankingFilterGroup("course"); tap(app.buttons["filter-group-clear"], app: app)
        tap(app.buttons["filters-done"], app: app)
        XCTAssertTrue(row("Lemon Pasta", app: app).waitForExistence(timeout: 10))
        XCTAssertTrue(row("Lemon Pasta", app: app).label.hasPrefix("Rank 4,"))
        XCTAssertTrue(row("Golden sear", app: app).label.hasPrefix("Rank 2,"))
    }
    @MainActor func testParentDishSearchEmptyClearAndHeroAppearances() throws {
        XCUIDevice.shared.orientation = .portrait
        for options in [["--test-light"], ["--test-dark"], ["--test-light", "--test-large-type"], ["--test-dark", "--test-large-type", "--test-reduce-motion"]] {
            let app = XCUIApplication(); app.launchArguments = ["--ui-test-store", UUID().uuidString, "--discovery-fixture"] + options
            app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
            app.showAllVersions()
            openDetail("Smoky Sunday", app: app)
            XCTAssertTrue(app.descendants(matching: .any)["hero-photo"].waitForExistence(timeout: 10))
            capture("Hero photo \(options)", app: app)
            tap(app.navigationBars.buttons.firstMatch, app: app)
            // A cook without its own photo shows the Dish's representative cook photo (DishView header, Nov 16, 2026).
            openDetail("Golden sear", app: app)
            XCTAssertTrue(app.descendants(matching: .any)["hero-photo"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.descendants(matching: .any)["hero-placeholder"].exists)
            capture("Hero Dish photo \(options)", app: app)
            tap(app.navigationBars.buttons.firstMatch, app: app)
            // A Dish with no photo anywhere shows the placeholder.
            openDetail("Sea Bass", app: app)
            XCTAssertTrue(app.descendants(matching: .any)["hero-placeholder"].waitForExistence(timeout: 10))
            capture("Hero placeholder \(options)", app: app)
            tap(app.navigationBars.buttons.firstMatch, app: app)
            app.openExistingDishPicker()
            let search = app.textFields["parent-dish-search"]
            XCTAssertTrue(search.waitForExistence(timeout: 10)); tap(search, app: app); search.typeText("nonexistent")
            XCTAssertFalse(app.buttons["choose-dish-Harissa Chicken"].exists)
            XCTAssertTrue(app.staticTexts["parent-dish-empty"].waitForExistence(timeout: 10))
            tap(app.buttons["parent-dish-search-clear"], app: app)
            tap(search, app: app); search.typeText("harissa")
            XCTAssertTrue(app.buttons["choose-dish-Harissa Chicken"].exists)
            XCTAssertFalse(app.buttons["choose-dish-Apple Cake"].exists)
            capture("Parent dish search \(options)", app: app)
            transition(app.buttons["choose-dish-Harissa Chicken"], to: app.staticTexts["inherited-dish-name"], app: app)
            XCTAssertTrue(app.staticTexts["inherited-dish-name"].waitForExistence(timeout: 10))
            XCTAssertEqual(app.staticTexts["inherited-dish-name"].label, "Harissa Chicken")
            tap(app.buttons["Cancel"], app: app)
            if options == ["--test-light"] {
                // Create from a nested version detail, then close all the way to Rankings.
                openDetail("Golden sear", app: app)
                let sibling = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'version-row-' AND label CONTAINS 'Smoky Sunday'")).firstMatch
                tap(sibling, app: app); tap(app.buttons.matching(identifier: "detail-new-version").firstMatch, app: app)
                tap(app.buttons["Continue"], app: app); tap(app.buttons["Liked it"], app: app)
                for _ in 0..<12 {
                    if app.buttons["ranking-result-close"].waitForExistence(timeout: 1) { break }
                    tap(app.buttons["comparison-choice-new"], app: app)
                }
                XCTAssertTrue(app.buttons["ranking-result-close"].waitForExistence(timeout: 10))
                XCTAssertFalse(app.buttons["Save Cook"].exists)
                tap(app.buttons["ranking-result-close"], app: app)
                XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 10))
                XCTAssertTrue(row("Harissa Chicken — Cook 3", app: app).exists)
            }
            app.terminate()
        }
    }
}
