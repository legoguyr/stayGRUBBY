import XCTest

final class SocialIntegrationUITests: StayGrubbyUITestCase {
    @MainActor func testExplicitPostDeletionPreservesPrivateCookAcrossRelaunch() throws {
        let (app, row) = deletePost(named: "Integrated Private Soup", choosing: "Delete Post Only")
        XCTAssertTrue(row.waitForExistence(timeout: 5)); XCTAssertTrue(row.label.contains("score locked"))
        app.terminate(); app.launchWithReviewOptions()
        XCTAssertTrue(row.waitForExistence(timeout: 15)); XCTAssertTrue(row.label.contains("score locked"))
    }
    /// Connected deletes (January 2, 2027): the same dialog also takes the Dish out of Grub Rank.
    @MainActor func testDeletingPostAndDishRemovesItFromGrubRankAcrossRelaunch() throws {
        let (app, row) = deletePost(named: "Connected Soup", choosing: "Delete Post and Dish")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Couldn’t delete everything"].exists)
        app.terminate(); app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15)); XCTAssertFalse(row.exists)
    }
    /// Ranks and posts a Dish, deletes the post from its page, and returns to Grub Rank.
    @MainActor private func deletePost(named dish: String, choosing choice: String) -> (XCUIApplication, XCUIElement) {
        continueAfterFailure = false
        let app = XCUIApplication(), store = UUID().uuidString
        app.launchArguments = ["--ui-test-store", store, "--social-review", "--social-review-ready", "--test-light"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText(dish)
        app.buttons["Continue"].tap(); app.buttons["Liked it"].tap()
        XCTAssertTrue(app.cookAction("share-with-friends").waitForExistence(timeout: 15)); app.cookAction("share-with-friends").tap()
        XCTAssertTrue(app.staticTexts["social-share-score-locked"].waitForExistence(timeout: 5))
        let publish = app.buttons["social-share-publish"]
        for _ in 0..<7 { if publish.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(publish.isHittable); publish.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "social-share-success").firstMatch.waitForExistence(timeout: 8)); app.buttons["social-share-done"].tap()
        XCTAssertTrue(app.navigationBars["Post to The Pass"].waitForNonExistence(timeout: 8), app.debugDescription)
        app.buttons["ranking-result-close"].tap()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 8))
        app.tabBars.buttons["My Kitchen"].tap()
        let post = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'profile-post-'")).firstMatch
        let kitchen = app.scrollViews["kitchen-scroll"]
        for _ in 0..<7 { if post.isHittable { break }; kitchen.swipeUp() }
        XCTAssertTrue(post.waitForExistence(timeout: 8)); XCTAssertTrue(post.isHittable); post.tap()
        let actions = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'post-actions-'")).firstMatch
        XCTAssertTrue(actions.waitForExistence(timeout: 8)); actions.press(forDuration: 0.2)
        let deletion = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'feed-delete-'")).firstMatch
        for _ in 0..<3 { if deletion.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(deletion.waitForExistence(timeout: 5)); deletion.tap()
        let confirm = app.buttons[choice]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), app.debugDescription)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Delete post choices"; shot.lifetime = .keepAlways; add(shot)
        confirm.tap()
        // Delete returns to My Kitchen (no dead "Post unavailable" page), where the post is gone.
        XCTAssertTrue(app.staticTexts["profile-posts-empty"].waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertFalse(app.navigationBars["Dish Details"].exists)
        app.tabBars.buttons["Grub Rank"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-' AND label CONTAINS %@", dish)).firstMatch
        return (app, row)
    }
    @MainActor func testCommentReportingAtLightAccessibilitySize() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--social-review-feed", "--social-review-comment", "--test-light", "--test-large-type"]
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15)); selectFeed(app)
        let comments = app.buttons["social-comments-20000000-0000-0000-0000-000000000001"]
        for _ in 0..<4 { if comments.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(comments.waitForExistence(timeout: 5)); comments.tap()
        let report = app.buttons["social-report-comment"]
        XCTAssertTrue(report.waitForExistence(timeout: 8)); report.tap()
        XCTAssertTrue(app.navigationBars["Report comment"].waitForExistence(timeout: 5), app.debugDescription)
        let send = app.buttons["social-report-send"]
        for _ in 0..<4 { if send.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(send.waitForExistence(timeout: 5), app.debugDescription); send.tap()
        XCTAssertTrue(app.alerts["Report sent"].waitForExistence(timeout: 5)); app.alerts.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Report comment"].waitForNonExistence(timeout: 8), app.debugDescription)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Feed after light accessibility comment report"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertFalse(app.buttons["Edit Cook"].exists)
    }
    @MainActor private func selectFeed(_ app: XCUIApplication) {
        let feed = app.tabBars.buttons["The Pass"]
        for _ in 0..<3 {
            feed.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: feed)
            if XCTWaiter.wait(for: [selected], timeout: 3) == .completed { break }
        }
        XCTAssertTrue(feed.isSelected, app.debugDescription)
    }

}
