#if DEBUG
import XCTest

final class V1RevisionUITests: StayGrubbyUITestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    @MainActor private func launch(_ count: Int, large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--score-unlock-fixture", "\(count)", "--test-dark", "--test-reduce-motion"]
        if large { app.launchArguments.append("--test-large-type") }
        app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 20)); return app
    }
    @MainActor private func tap(_ element: XCUIElement, _ app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 15))
        for _ in 0..<10 { if element.isHittable { element.tap(); return }; app.swipeUp() }
        XCTFail("Unreachable \(element)")
    }
    @MainActor private func transition(_ control: XCUIElement, to next: XCUIElement, _ app: XCUIApplication) {
        tap(control, app)
        if !next.waitForExistence(timeout: 5), control.exists && control.isHittable { app.activate(); control.tap() }
        XCTAssertTrue(next.waitForExistence(timeout: 15))
    }
    @MainActor private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name
        attachment.lifetime = .keepAlways; add(attachment)
    }
    @MainActor private func firstRow(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'")).firstMatch
    }
    @MainActor func testCenteredDetailActionsInLightAndDarkKeepEditAndNewVersionRoutes() {
        for appearance in ["--test-light", "--test-dark"] {
            let app = XCUIApplication()
            app.launchArguments = ["--ui-test-store", UUID().uuidString, "--score-unlock-fixture", "12", appearance]
            app.launchWithReviewOptions()
            XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 20))
            transition(firstRow(app), to: app.navigationBars["Dish Details"], app)
            let share = app.buttons["detail-share-dish"], menu = app.buttons["cook-more-actions"]
            XCTAssertGreaterThan(share.frame.minY, menu.frame.maxY) // Labelled Share in the page body (Nov 28, 2026), not a second toolbar icon.
            XCTAssertGreaterThanOrEqual(share.frame.height, 44 - 0.01)
            capture("Native Dish toolbar \(appearance)", app)
            transition(app.cookAction("detail-edit-cook"), to: app.textFields["version-title"], app)
            tap(app.buttons["Cancel"], app)
            XCTAssertTrue(menu.waitForExistence(timeout: 15))
            let version = app.buttons["detail-new-version"]
            for _ in 0..<10 { if version.exists && version.isHittable { break }; app.swipeUp() }
            XCTAssertTrue(version.exists && version.isHittable)
            XCTAssertGreaterThanOrEqual(version.frame.height, 44 - 0.01)
            capture("Centered plus \(appearance)", app)
            transition(version, to: app.buttons["Continue"], app)
            tap(app.buttons["Cancel"], app)
            XCTAssertTrue(app.navigationBars["Dish Details"].waitForExistence(timeout: 15))
            app.terminate()
        }
    }
    /// Grub Rank lists every ranked cook in its own row with its global rank; no view toggle (Nov 28, 2026,
    /// replacing the November 18 one-row-per-Dish view).
    @MainActor func testGrubRankShowsEveryCookWithoutChangingUnlockProgress() {
        let app = launch(9)
        app.showAllVersions() // asserts there is no view toggle
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'"))
        XCTAssertTrue(rows.matching(NSPredicate(format: "label BEGINSWITH 'Rank 1,'")).firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(rows.matching(NSPredicate(format: "label BEGINSWITH 'Rank 2,'")).firstMatch.exists, "Ranks have no gaps")
        let lower = rows.matching(NSPredicate(format: "label CONTAINS 'Version 1'")).firstMatch
        for _ in 0..<6 where !lower.exists { app.swipeUp() }
        XCTAssertTrue(lower.exists, "A Dish's lower-ranked cook has its own row")
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        let banner = app.descendants(matching: .any)["score-unlock-banner"]
        XCTAssertTrue(banner.label.contains("9 / 10")); capture("All Dishes", app)
    }
    @MainActor func testFreshRerankReactionControlsAutomaticResultAndProfileTopThree() {
        let app = launch(12)
        transition(firstRow(app), to: app.navigationBars["Dish Details"], app)
        let share = app.buttons["detail-share-dish"], menu = app.buttons["cook-more-actions"]
        XCTAssertTrue(share.exists && menu.exists)
        XCTAssertGreaterThan(share.frame.minY, menu.frame.maxY) // Labelled Share in the page body (Nov 28, 2026), not a second toolbar icon.
        capture("Native Detail toolbar red", app)
        transition(app.cookAction("detail-rerank"), to: app.buttons["Liked it"], app)
        XCTAssertTrue(app.buttons["It was fine"].exists && app.buttons["Didn't like it"].exists)
        capture("Fresh Re-rank initial reaction", app)
        transition(app.buttons["It was fine"], to: app.buttons["Skip"], app)
        tap(app.buttons["Skip"], app)
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Undo"].isEnabled)
        tap(app.buttons["Undo"], app)
        XCTAssertFalse(app.buttons["Undo"].isEnabled)
        tap(app.buttons["Too Tough"], app)
        for _ in 0..<30 {
            if app.buttons["ranking-result-close"].waitForExistence(timeout: 1) { break }
            tap(app.buttons["comparison-choice-new"], app)
        }
        XCTAssertTrue(app.staticTexts["Re-ranked"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["result-score"].exists && app.buttons["result-share-dish"].exists)
        XCTAssertFalse(app.buttons["Save Answers"].exists || app.buttons["Save Score"].exists)
        capture("Automatic Re-rank result", app)
        tap(app.buttons["ranking-result-close"], app)
        XCTAssertTrue(menu.waitForExistence(timeout: 15))
        tap(app.navigationBars.buttons.firstMatch, app)
        tap(app.tabBars.buttons["My Kitchen"], app)
        let top = app.buttons["profile-share-top-three"]
        XCTAssertTrue(top.waitForExistence(timeout: 15) && top.isEnabled)
        let entries = app.descendants(matching: .any).matching(identifier: "profile-entry-count").firstMatch
        for _ in 0..<12 { if entries.exists { break }; app.swipeUp() }
        XCTAssertTrue(entries.exists)
        XCTAssertEqual(entries.label,
                       "12 cooks ranked", "Re-rank must not count as another entry in Profile")
        for _ in 0..<8 { if top.isHittable { break }; app.swipeDown() }
        tap(top, app)
        XCTAssertTrue(app.cells.matching(identifier: "actionGroupCell").matching(NSPredicate(format: "label == 'Copy'")).firstMatch.waitForExistence(timeout: 15))
        capture("Profile current Top 3 native share", app)
    }
    @MainActor func testLockedLargeTypeRerankCancellationAndVersionThresholdCrossing() {
        let app = launch(9, large: true)
        transition(firstRow(app), to: app.navigationBars["Dish Details"], app)
        XCTAssertTrue(app.descendants(matching: .any)["dish-sharing-locked"].exists)
        let rerank = app.cookAction("detail-rerank")
        transition(rerank, to: app.buttons["Liked it"], app)
        tap(app.buttons["Cancel"], app)
        // Cancel returns to Dish Details; Re-rank lives in the Dish actions menu (closed again).
        XCTAssertTrue(app.buttons["cook-more-actions"].waitForExistence(timeout: 15))
        capture("Accessible locked action stack", app)
        transition(app.cookAction("detail-rerank"), to: app.buttons["Liked it"], app)
        transition(app.buttons["Liked it"], to: app.buttons["Skip"], app)
        tap(app.buttons["Cancel"], app)
        XCTAssertTrue(app.buttons["cook-more-actions"].waitForExistence(timeout: 15))
        tap(app.navigationBars.buttons.firstMatch, app)
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["score-unlock-banner"].label.contains("9 / 10"))
        tap(app.tabBars.buttons["My Kitchen"], app)
        XCTAssertFalse(app.buttons["profile-share-top-three"].isEnabled)
        let dishCount = app.descendants(matching: .any).matching(identifier: "profile-dish-count").firstMatch
        for _ in 0..<12 { if dishCount.exists { break }; app.swipeUp() }
        XCTAssertTrue(dishCount.exists)
        let dishCountBefore = dishCount.label
        tap(app.tabBars.buttons["Grub Rank"], app)
        app.openExistingDishPicker()
        let dish = app.buttons["choose-dish-Matzo Ball Soup"]
        transition(dish, to: app.buttons["Continue"], app)
        transition(app.buttons["Continue"], to: app.buttons["Liked it"], app)
        tap(app.buttons["Liked it"], app)
        for _ in 0..<30 {
            if app.buttons["ranking-result-close"].waitForExistence(timeout: 1) { break }
            tap(app.buttons["comparison-choice-new"], app)
        }
        // The crossing cook's own result first; Continue opens the unlock milestone.
        XCTAssertTrue(app.staticTexts["Your dish is ranked!"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.buttons["ranking-result-close"].label, "Continue")
        tap(app.buttons["ranking-result-close"], app)
        XCTAssertTrue(app.staticTexts["Your scores are unlocked!"].waitForExistence(timeout: 15))
        capture("Second version crosses entry threshold large text", app)
        tap(app.buttons["ranking-result-close"], app)
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        tap(app.tabBars.buttons["My Kitchen"], app)
        let entries = app.descendants(matching: .any).matching(identifier: "profile-entry-count").firstMatch
        for _ in 0..<12 { if entries.exists { break }; app.swipeUp() }
        XCTAssertTrue(entries.waitForExistence(timeout: 15))
        XCTAssertEqual(entries.label, "10 cooks ranked")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "profile-dish-count").firstMatch.label,
                       dishCountBefore, "The tenth independently ranked version is not a new Dish")
        XCTAssertTrue(app.buttons["profile-share-top-three"].isEnabled)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "score-unlock-banner").firstMatch.exists)
        for rank in 1...3 {
            let food = app.descendants(matching: .any).matching(identifier: "profile-top-food-\(rank)").firstMatch
            XCTAssertTrue(food.exists)
            XCTAssertNotNil(food.label.range(of: "score [0-9]+\\.[0-9]", options: .regularExpression))
        }
        capture("Version unlock reaches integrated Profile", app)
    }
    @MainActor func testSearchCanFindLowerMatchingVersionInEitherMode() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--discovery-fixture", "--test-light"]
        app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 20))
        let golden = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-' AND label CONTAINS 'Golden sear'")).firstMatch
        // Every cook has its own row now (Nov 28, 2026), so the lower cook is listed before searching too.
        // Grub Rank has no Dietary filter (Food Bible owns that depth); search finds the lower cook.
        XCTAssertFalse(app.buttons["ranking-filter-dietary"].exists)
        app.revealSearch()
        let field = app.rankingSearchField
        tap(field, app); field.typeText("Golden\n")
        XCTAssertTrue(golden.waitForExistence(timeout: 10))
        XCTAssertTrue(golden.label.hasPrefix("Rank 2,"))
        app.showAllVersions()
        XCTAssertTrue(golden.exists)
        capture("Lower matching version retains global rank in search", app)
        // The search X appears while text exists, clears on tap, then disappears.
        let clear = app.buttons["header-clear-search"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5)); clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["clear-filters"].exists)
    }

    @MainActor func testGenuineRerankLeaderKeepsIndividualPrimaryAndOffersUpdatedTopThree() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--sharing-fixture", "new-leader", "--test-light"]
        app.launchWithReviewOptions()
        XCTAssertTrue(app.staticTexts["Re-ranked"].waitForExistence(timeout: 20))
        let preview = app.images["ranking-share-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertTrue(preview.label.contains("NEW #1 DISH"))
        let individual = app.buttons["result-share-dish"], updated = app.buttons["result-share-updated-top-three"]
        XCTAssertTrue(individual.exists && updated.exists)
        XCTAssertLessThan(individual.frame.minY, updated.frame.minY)
        capture("Genuine Re-rank new leader with optional Top 3", app)
        tap(updated, app)
        XCTAssertTrue(app.cells.matching(identifier: "actionGroupCell").matching(NSPredicate(format: "label == 'Copy'")).firstMatch.waitForExistence(timeout: 15))
        capture("Updated normal Top 3 native image sheet", app)
    }

}
#endif
