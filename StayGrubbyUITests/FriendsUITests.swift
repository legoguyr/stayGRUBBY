import XCTest

final class FriendsUITests: StayGrubbyUITestCase {
    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--social-review-trace"] + extra
        app.launchWithReviewOptions()
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15)); app.tabBars.buttons["My Kitchen"].tap()
        let friends = app.buttons["friends-open"]
        XCTAssertTrue(friends.waitForExistence(timeout: 10))
        // Your total sits beside your Sous Chefs, under your name; the largest text stacks the two.
        let remakes = app.descendants(matching: .any).matching(identifier: "sous-remakes").firstMatch
        XCTAssertTrue(remakes.waitForExistence(timeout: 5)); XCTAssertEqual(remakes.label, "28 Sous Remakes")
        if extra.contains("--test-large-type") { XCTAssertGreaterThanOrEqual(remakes.frame.minY, friends.frame.maxY - 2) }
        else { XCTAssertEqual(remakes.frame.midY, friends.frame.midY, accuracy: 2) }
        friends.tap()
        XCTAssertTrue(app.navigationBars["Sous Chefs"].waitForExistence(timeout: 5))
        return app
    }
    @MainActor private func section(_ title: String, in app: XCUIApplication) {
        if ["Blocked Accounts", "Sent Requests"].contains(title) {
            for _ in 0..<3 {
                if app.buttons["settings-open"].isHittable { break }
                app.navigationBars.buttons.element(boundBy: 0).tap()
            }
            XCTAssertTrue(app.buttons["settings-open"].waitForExistence(timeout: 5)); app.buttons["settings-open"].tap()
            XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 5)); app.buttons[title].tap()
        } else {
            let control=app.segmentedControls.buttons[title]
            XCTAssertTrue(control.waitForExistence(timeout:5))
            for _ in 0..<2 {
                if control.isSelected { break }; control.tap()
                let selected=XCTNSPredicateExpectation(predicate:NSPredicate(format:"isSelected == true"),object:control)
                if XCTWaiter.wait(for:[selected],timeout:3) == .completed { break }
            }
            XCTAssertTrue(control.isSelected,app.debugDescription)
        }
    }
    @MainActor func testFriendsRequestsAndBlockingUseMinimalProfiles() throws {
        let app = launch(["--test-dark"])
        let friend = app.buttons["friend-person-friend_cook"]
        XCTAssertTrue(friend.waitForExistence(timeout: 5)); friend.tap()
        XCTAssertTrue(app.staticTexts["@friend_cook"].waitForExistence(timeout: 5))
        // The same Kitchen page as yours, filled only from what they posted.
        XCTAssertTrue(app.staticTexts["Signature Dishes"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Dishes Ranked"].exists)
        XCTAssertFalse(app.buttons["Edit Cook"].exists)
        app.buttons["friend-profile-actions"].tap(); app.buttons["Remove Sous Chef"].tap(); app.buttons["Remove Sous Chef"].tap()
        XCTAssertTrue(app.navigationBars["Sous Chefs"].waitForExistence(timeout: 5))
        XCTAssertFalse(friend.exists)
        section("Requests", in: app)
        let incoming = app.buttons["friend-person-incoming_cook"]
        XCTAssertTrue(incoming.waitForExistence(timeout: 5),app.debugDescription); incoming.tap()
        // Not yet a Sous Chef: a locked Kitchen explains what accepting unlocks (no empty posts block).
        let locked = app.descendants(matching: .any)["kitchen-locked"]
        XCTAssertTrue(locked.waitForExistence(timeout: 5)); XCTAssertTrue(locked.label.contains("Accept their request"), locked.label)
        XCTAssertFalse(app.staticTexts["profile-posts-empty"].exists)
        app.buttons["friend-action-accept"].tap()
        XCTAssertTrue(app.buttons["kitchen-sous-chefs-open"].waitForExistence(timeout: 5)); XCTAssertFalse(locked.exists)
        app.buttons["friend-profile-actions"].tap()
        app.buttons["Block"].tap(); app.buttons["Block Person"].tap()
        XCTAssertTrue(app.navigationBars["Sous Chefs"].waitForExistence(timeout: 5))
        section("Blocked Accounts", in: app)
        let blocked = app.buttons["friend-person-incoming_cook"]
        XCTAssertTrue(blocked.waitForExistence(timeout: 5)); blocked.tap()
        app.buttons["friend-action-unblock"].tap()
        XCTAssertTrue(app.navigationBars["Blocked Accounts"].waitForExistence(timeout: 5))
        XCTAssertFalse(blocked.exists)
        section("Sent Requests", in: app)
        let outgoing = app.buttons["friend-person-outgoing_cook"]
        XCTAssertTrue(outgoing.waitForExistence(timeout: 5)); outgoing.tap(); app.buttons["friend-action-cancel"].tap()
        XCTAssertTrue(app.navigationBars["Sent Requests"].waitForExistence(timeout: 5)); XCTAssertFalse(outgoing.exists)
    }
    @MainActor func testSousChefKitchenMatchesMineAndListsTheirSousChefs() throws {
        let app = launch(["--test-dark", "--social-review-feed", "--public-kitchens"])
        // The fixture seeds a shared cook when The Pass first loads.
        app.tabBars.buttons["The Pass"].tap()
        XCTAssertTrue(app.staticTexts["Harissa Chicken with Roasted Peppers"].waitForExistence(timeout: 8))
        app.buttons["View Friendly Cook’s profile"].tap()
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
        XCTAssertTrue(element("profile-top-food-1").waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertEqual(element("profile-top-food-1").label, "Rank 1, Harissa Chicken with Roasted Peppers, Grilled with lemon, score 8.6")
        XCTAssertEqual(element("sous-remakes").label, "3 Sous Remakes")
        XCTAssertEqual(element("profile-dish-count").label, "1 dish posted")
        XCTAssertEqual(element("profile-entry-count").label, "1 cook posted")
        XCTAssertTrue(app.staticTexts["Recent Cooks"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Sous Chef Kitchen"; shot.lifetime = .keepAlways; add(shot)
        app.buttons["kitchen-sous-chefs-open"].tap()
        XCTAssertTrue(app.staticTexts["You"].waitForExistence(timeout: 5))
        let list = XCTAttachment(screenshot: app.screenshot()); list.name = "Their Sous Chefs"; list.lifetime = .keepAlways; add(list)
        let ask = app.buttons["kitchen-sous-chef-request-new_cook"]
        XCTAssertTrue(ask.exists); ask.tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 5)); XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Requested'")).count, 2)
        // Every person opens the same Kitchen page.
        app.buttons["kitchen-sous-chef-new_cook"].tap()
        XCTAssertTrue(app.buttons["friend-action-cancel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["kitchen-sous-chefs-open"].waitForExistence(timeout: 5))
    }
    @MainActor func testSearchAtLightAccessibilitySize() throws {
        let app = launch(["--test-light", "--test-large-type"])
        section("Find Sous Chefs", in: app)
        let field = app.textFields["friends-search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap()
        let focus = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [focus], timeout: 5), .completed)
        field.typeText("new_cook\n")
        let person = app.buttons["friend-person-new_cook"]
        XCTAssertTrue(person.waitForExistence(timeout: 5)); person.tap()
        XCTAssertTrue(app.buttons["friend-action-request"].waitForExistence(timeout: 5)); app.buttons["friend-action-request"].press(forDuration: 0.2)
        XCTAssertTrue(app.buttons["friend-action-cancel"].waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "Friends light accessibility size"; shot.lifetime = .keepAlways; add(shot)
    }
    @MainActor func testPrivateProfileReportFlow() throws {
        let app = launch(["--test-dark"])
        let friend = app.buttons["friend-person-friend_cook"]
        XCTAssertTrue(friend.waitForExistence(timeout: 5)); friend.tap()
        let report = app.buttons["social-report-profile"]
        XCTAssertTrue(report.waitForExistence(timeout: 5)); report.tap()
        XCTAssertTrue(app.buttons["social-report-send"].waitForExistence(timeout: 5))
        app.buttons["social-report-send"].tap()
        XCTAssertTrue(app.alerts["Report sent"].waitForExistence(timeout: 5)); app.alerts.buttons["Done"].tap()
    }

}
