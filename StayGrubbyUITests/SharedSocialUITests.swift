import XCTest

final class SharedSocialUITests: StayGrubbyUITestCase {
    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--shared-review", "--social-review-feed"] + extra
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15)); return app
    }
    @MainActor private func notifications(_ app: XCUIApplication) {
        for _ in 0..<3 {
            app.tabBars.buttons["The Pass"].tap()
            if app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "primary-brand-title", "The Pass")).firstMatch.waitForExistence(timeout: 3) { break }
        }
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "primary-brand-title", "The Pass")).firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        let link = app.buttons["notifications-open"]
        XCTAssertTrue(link.waitForExistence(timeout: 8), app.debugDescription)
        for _ in 0..<3 {
            link.tap()
            if app.navigationBars["Tickets"].waitForExistence(timeout: 3) { return }
        }
        XCTAssertTrue(app.navigationBars["Tickets"].waitForExistence(timeout: 8), app.debugDescription)
    }
    @MainActor private func invite(_ app: XCUIApplication) {
        notifications(app)
        let row = app.buttons["notification-50000000-0000-0000-0000-000000000001"]
        XCTAssertTrue(row.waitForExistence(timeout: 8)); row.tap()
        if !app.buttons["shared-begin"].waitForExistence(timeout: 3), row.exists && row.isHittable { row.tap() }
        XCTAssertTrue(app.buttons["shared-begin"].waitForExistence(timeout: 8), app.debugDescription)
    }
    @MainActor private func finish(_ app: XCUIApplication, title: String) {
        app.buttons["Continue"].tap(); XCTAssertTrue(app.buttons["Liked it"].waitForExistence(timeout: 5)); app.buttons["Liked it"].tap()
        XCTAssertTrue(app.buttons["ranking-result-close"].waitForExistence(timeout: 12), app.debugDescription)
        XCTAssertEqual(app.staticTexts["result-dish-title"].label, title)
        XCTAssertFalse(app.staticTexts["result-score"].exists)
    }
    @MainActor func testInvitationJoinRanksOwnCookAndCannotJoinTwice() throws {
        let app = launch(["--test-dark"]); invite(app); app.buttons["shared-begin"].tap()
        let name = app.textFields["dish-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 8)); XCTAssertEqual(name.value as? String, "Lemon Chicken Together")
        finish(app, title: "Lemon Chicken Together")
        app.buttons["ranking-result-close"].tap()
        XCTAssertTrue(app.buttons["shared-begin"].waitForExistence(timeout: 8)); app.buttons["shared-begin"].tap()
        // Tapping again opens the saved cook instead of a second form.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Lemon Chicken Together'")).firstMatch.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertFalse(app.textFields["dish-name"].waitForExistence(timeout: 2))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Shared cook saved independently, duplicate join prevented"; shot.lifetime = .keepAlways; add(shot)
    }
    /// A tag Ticket opens the actual post (owner request, December 23, 2026).
    @MainActor func testTagTicketOpensThePostWithRankIt() throws {
        let app = launch(["--test-light", "--tag-ticket-review"]); notifications(app)
        let row = app.buttons["notification-50000000-0000-0000-0000-000000000001"]
        XCTAssertTrue(row.waitForExistence(timeout: 8)); XCTAssertTrue(row.label.contains("tagged you in Harissa Chicken"), row.label); row.tap()
        XCTAssertTrue(app.navigationBars["Dish Details"].waitForExistence(timeout: 8), app.debugDescription)
        let rank = app.buttons["shared-begin"]
        for _ in 0..<4 where !(rank.exists && rank.isHittable) { app.swipeUp() }
        XCTAssertTrue(rank.exists && rank.label == "Rank It"); XCTAssertTrue(app.buttons["shared-decline"].exists)
        XCTAssertFalse(app.buttons["recreate-20000000-0000-0000-0000-000000000001"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Tag Ticket opens the post"; shot.lifetime = .keepAlways; add(shot)
        rank.tap(); XCTAssertTrue(app.textFields["dish-name"].waitForExistence(timeout: 8))
    }
    /// Rank It on the Ticket itself: everything is filled in except Private Notes, and it all stays editable.
    @MainActor func testRankItFromTicketFillsEverythingExceptPrivateNotes() throws {
        let app = launch(["--test-light", "--tag-ticket-review"]); notifications(app)
        let rank = app.buttons["notification-rank-50000000-0000-0000-0000-000000000001"]
        XCTAssertTrue(rank.waitForExistence(timeout: 8), app.debugDescription); XCTAssertGreaterThanOrEqual(rank.frame.height, 44)
        let tickets = XCTAttachment(screenshot: app.screenshot()); tickets.name = "Rank It on the Ticket"; tickets.lifetime = .keepAlways; add(tickets)
        rank.tap()
        let name = app.textFields["dish-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertEqual(name.value as? String, "Harissa Chicken with Roasted Peppers")
        XCTAssertEqual(app.textFields["version-title"].value as? String, "Grilled with lemon")
        let form = XCTAttachment(screenshot: app.screenshot()); form.name = "Filled-in ranking form"; form.lifetime = .keepAlways; add(form)
        let scroll = app.scrollViews["cooking-form"]
        let recipe = app.buttons["tagged-recipe"]
        for _ in 0..<5 where !(recipe.exists && recipe.isHittable) { scroll.swipeUp() }
        XCTAssertTrue(recipe.exists && recipe.label.contains("Harissa Chicken"))
        func field(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
        for _ in 0..<5 where !field("cook-dish-private-notes").exists { scroll.swipeUp() }
        XCTAssertEqual(field("cook-dish-description").value as? String, "Charred hard and finished with lemon")
        // An empty multi-line field reports an empty value, not its placeholder.
        XCTAssertEqual(field("cook-dish-private-notes").value as? String, "", "Private Notes start empty")
        finish(app, title: "Harissa Chicken with Roasted Peppers"); app.buttons["ranking-result-close"].tap()
        XCTAssertTrue(app.navigationBars["Tickets"].waitForExistence(timeout: 8))
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: rank)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 12), .completed, "A ranked tag has no Rank It")
    }
    @MainActor func testDeclineAddsNoPrivateCooking() throws {
        let app = launch(["--test-light"]); invite(app); app.buttons["shared-decline"].tap()
        XCTAssertTrue(app.staticTexts["Tag declined"].waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Nothing was added to your cooking history."].exists)
        app.tabBars.buttons["Grub Rank"].tap(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Lemon Chicken Together"].exists)
        // Nothing was ranked, so Rank a Dish offers no existing Dish to add a cook to.
        app.revealCreation(); app.buttons["new-dish"].tap()
        XCTAssertTrue(app.textFields["dish-name"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["cook-existing-dish"].exists)
    }
    /// Make My Version (owner, November 28, 2026) replaces the hidden Run It Back entry on others' posts.
    @MainActor func testMakeMyVersionEntryOnOthersPostsWithSharedCookingKept() throws {
        let app = launch(["--test-light"]); app.tabBars.buttons["The Pass"].tap()
        XCTAssertTrue(app.buttons["post-open-20000000-0000-0000-0000-000000000001"].waitForExistence(timeout: 8))
        let entry = app.buttons["recreate-20000000-0000-0000-0000-000000000001"]
        for _ in 0..<4 where !entry.exists { app.swipeUp() }
        XCTAssertTrue(entry.exists && entry.label.contains("Make My Version"))
        notifications(app)
        XCTAssertTrue(app.buttons["notification-50000000-0000-0000-0000-000000000001"].waitForExistence(timeout: 8))
    }
    /// Opening Tickets marks them all read; there is no Mark All Read button (owner decision, December 16, 2026).
    @MainActor func testOpeningTicketsMarksAllReadAtLightAccessibilitySize() throws {
        let app = launch(["--test-light", "--test-large-type"]); notifications(app)
        let unread = app.staticTexts["notifications-unread"]
        XCTAssertTrue(unread.waitForExistence(timeout: 8)); XCTAssertEqual(unread.label, "6 New Tickets", "This visit still shows how many were new")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Notifications light accessibility size"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertFalse(app.buttons["Mark All Read"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let bell = app.buttons["notifications-open"]
        let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0 unread'"), object: bell)
        XCTAssertEqual(XCTWaiter.wait(for: [cleared], timeout: 8), .completed)
        bell.tap()
        XCTAssertTrue(app.buttons["notification-50000000-0000-0000-0000-000000000001"].waitForExistence(timeout: 8))
        XCTAssertFalse(unread.exists, "The next visit has no New section")
    }
    @MainActor func testCookedWithOnlyCurrentFriendsQueuesAfterRanking() throws {
        let app = launch(["--test-dark"]); app.revealCreation(); app.buttons["new-dish"].tap()
        let name = app.textFields["dish-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Dinner Together\n")
        let friend = app.buttons["cooked-with-10000000-0000-0000-0000-000000000001"]
        let form = app.scrollViews["cooking-form"]
        // Scroll until the avatar is fully above the pinned Continue bar (hittable alone is not enough).
        let continueBar = app.buttons["Continue"]
        for _ in 0..<8 {
            if friend.exists && friend.isHittable && (!continueBar.exists || friend.frame.maxY < continueBar.frame.minY) { break }
            form.swipeUp()
        }
        XCTAssertTrue(friend.waitForExistence(timeout: 5)); XCTAssertLessThan(friend.frame.maxY, continueBar.frame.minY, "The last form row can scroll clear of Continue")
        XCTAssertEqual(friend.value as? String, "Not selected"); friend.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Selected'"), object: friend)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed, app.debugDescription)
        XCTAssertFalse(app.buttons["cooked-with-10000000-0000-0000-0000-000000000002"].exists)
        finish(app, title: "Dinner Together"); app.buttons["ranking-result-close"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", Dinner Together, score ")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), app.debugDescription); row.tap()
        let participants = app.buttons["cook-collaborators"]
        for _ in 0..<6 { if participants.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(participants.waitForExistence(timeout: 8))
        XCTAssertTrue(participants.label.contains("Cooked with Friendly Cook"), participants.label); participants.tap()
        // The names open a menu: their Kitchen, or taking back an invitation they haven't answered.
        let removal = app.buttons["Remove invitation for Friendly Cook"]
        XCTAssertTrue(removal.waitForExistence(timeout: 8)); removal.tap()
        XCTAssertTrue(participants.waitForNonExistence(timeout: 8), "A removed Sous Chef leaves the line")
    }
    @MainActor func testFriendRequestNotificationRoutesToRecipientActions() throws {
        let app = launch(["--test-light"]); notifications(app)
        let row = app.buttons["notification-50000000-0000-0000-0000-000000000002"]
        XCTAssertTrue(row.waitForExistence(timeout: 8)); row.tap()
        let accept = app.buttons["friend-action-accept"]
        if !accept.waitForExistence(timeout: 3), row.isHittable { row.tap() }
        XCTAssertTrue(accept.waitForExistence(timeout: 8)); accept.tap()
        XCTAssertTrue(app.buttons["kitchen-sous-chefs-open"].waitForExistence(timeout: 8)); XCTAssertFalse(accept.exists)
    }
    /// Tickets match The Pass (owner request, December 28, 2026): the Dish by name, its food, the person's
    /// Kitchen from the avatar, and a request answered in place.
    @MainActor func testTicketsNameTheDishOpenKitchensAndAcceptInPlace() throws {
        for appearance in ["--test-light", "--test-dark"] {
            let app = launch([appearance]); notifications(app)
            let like = app.buttons["notification-50000000-0000-0000-0000-000000000004"]
            XCTAssertTrue(like.waitForExistence(timeout: 8), app.debugDescription)
            XCTAssertTrue(like.label.contains("Hands") && !like.label.contains("your cooking"), like.label)
            XCTAssertEqual(like.value as? String, "New")
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Tickets \(appearance)"; shot.lifetime = .keepAlways; add(shot)
            app.buttons["notification-person-50000000-0000-0000-0000-000000000004"].tap()
            XCTAssertTrue(app.buttons["friend-profile-actions"].waitForExistence(timeout: 8), app.debugDescription)
            app.buttons["Done"].firstMatch.tap()
            let accept = app.buttons["notification-accept-50000000-0000-0000-0000-000000000002"]
            XCTAssertTrue(accept.waitForExistence(timeout: 8)); XCTAssertGreaterThanOrEqual(accept.frame.height, 44); accept.tap()
            XCTAssertTrue(accept.waitForNonExistence(timeout: 8)); XCTAssertTrue(like.exists)
            app.terminate()
        }
    }
    @MainActor func testCommentNotificationRoutesAndBlockHidesInaccessibleActivity() throws {
        let app = launch(["--test-dark", "--social-review-comment"]); notifications(app)
        let row = app.buttons["notification-50000000-0000-0000-0000-000000000005"]
        for _ in 0..<4 { if row.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 8)); row.tap()
        XCTAssertTrue(app.navigationBars["Comments"].waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "A friendly cooking comment")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars["Comments"].buttons["Done"].tap()
        let profile = app.buttons["View Friendly Cook’s profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        app.buttons["friend-profile-actions"].tap()
        XCTAssertTrue(app.buttons["Block"].waitForExistence(timeout: 5)); app.buttons["Block"].tap(); app.buttons["Block Person"].tap()
        XCTAssertTrue(app.staticTexts["Post unavailable"].waitForExistence(timeout: 8), app.debugDescription)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Tickets"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["notification-50000000-0000-0000-0000-000000000001"].exists)
        XCTAssertEqual(app.staticTexts["notifications-unread"].label, "1 New Ticket", "Only the other person's request is left")
    }
}
