import XCTest

/// The Pass redesign (November 17, 2026): captions on the card, comments in a sheet with Hands, and Dish
/// Details with the creator's other shared cooks (Recent / Highest Rated, locked scores never ranked).
final class PassRedesignUITests: StayGrubbyUITestCase {
    private let postID = "20000000-0000-0000-0000-000000000001"
    @MainActor private func launch(extra: [String] = [], recipe: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--social-review-feed",
                               "--social-review-comment", "--pass-redesign-review", "--recipes-review",
                               "--test-reduce-motion", "--test-light"] + (recipe ? ["--recipes-review-feed"] : []) + extra
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        app.tabBars.buttons["The Pass"].tap()
        return app
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    @MainActor private func reach(_ element: XCUIElement, _ app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 4)
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(); _ = element.waitForExistence(timeout: 1) }
        XCTAssertTrue(element.exists && element.isHittable, app.debugDescription)
    }

    @MainActor func testCaptionExpandsAndCommentsSheetWorksWithoutLeavingTheFeed() throws {
        let app = launch()
        let caption = app.staticTexts["post-description-\(postID)"]
        XCTAssertTrue(caption.waitForExistence(timeout: 10))
        XCTAssertTrue(caption.label.hasPrefix("Friendly Cook Marinated overnight"), caption.label)
        let more = app.buttons["post-caption-more-\(postID)"]
        reach(more, app); shot("Pass card caption collapsed", app)
        let collapsed = caption.frame.height
        more.tap()
        XCTAssertFalse(more.waitForExistence(timeout: 1), "more disappears once expanded")
        XCTAssertGreaterThan(caption.frame.height, collapsed, "The full caption shows in place")
        XCTAssertTrue(app.buttons["post-recipe"].exists, "The linked Recipe is on the card")

        let viewComments = app.buttons["social-comments-\(postID)"]
        reach(viewComments, app); XCTAssertEqual(viewComments.value as? String, "1 comment")
        XCTAssertFalse(app.buttons["social-view-comments-\(postID)"].exists, "One comment entry point, no repeated count line")
        viewComments.tap()
        XCTAssertTrue(app.navigationBars["Comments"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Harissa Chicken with Roasted Peppers"].exists, "The sheet names the Dish")
        let hands = app.buttons["comments-hands"]; XCTAssertTrue(hands.waitForExistence(timeout: 5))
        hands.tap()
        XCTAssertTrue(NSPredicate(format: "value == '1 Hand'").evaluate(with: hands) || hands.waitForValue("1 Hand"), "Hands work in the sheet")
        XCTAssertTrue(app.buttons["social-report-comment"].exists, "Reporting stays available on others' comments")
        let input = app.textFields["comment-body"]; XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap(); input.typeText("Mint is a great call")
        app.buttons["comment-send"].tap()
        let mine = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Mint is a great call'")).firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 8)); shot("Comments sheet", app)
        let author = app.staticTexts.matching(NSPredicate(format: "identifier == 'comment-author' AND label == 'You'")).firstMatch
        XCTAssertTrue(author.exists, "The commenter's name is its own line")
        XCTAssertLessThanOrEqual(author.frame.maxY, mine.frame.minY + 1, "Name sits above the comment text")
        let delete = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'comment-delete-'")).firstMatch
        XCTAssertTrue(delete.exists, "Your own comment can be 86'd")
        app.navigationBars["Comments"].buttons["Done"].tap()
        XCTAssertTrue(app.buttons["social-comments-\(postID)"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.navigationBars["Dish Details"].exists, "Comments never pushed a duplicate post screen")
    }

    @MainActor func testDishDetailsShowsContextAndSortsOtherCooksWithoutRankingLockedScores() throws {
        let app = launch()
        let open = app.buttons["post-open-\(postID)"]; XCTAssertTrue(open.waitForExistence(timeout: 10)); open.tap()
        XCTAssertTrue(app.navigationBars["Dish Details"].waitForExistence(timeout: 8))
        let details = app.scrollViews["dish-details"]; XCTAssertTrue(details.waitForExistence(timeout: 8))
        let full = details.staticTexts["post-description-\(postID)"]; XCTAssertTrue(full.waitForExistence(timeout: 8))
        XCTAssertTrue(full.label.contains("handful of mint"), "The full description, not a duplicate card")
        let source = app.descendants(matching: .any)["dish-fact-Source"]; XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertTrue(source.label.contains("Weeknight Fire"), source.label)
        XCTAssertTrue(app.buttons["post-recipe"].exists && app.buttons["post-recipe-as-posted"].exists, "Live and as-posted Recipe")
        shot("Dish Details top", app)

        let charred = app.buttons["dish-cook-20000000-0000-0000-0000-0000000000A1"]
        let weeknight = app.buttons["dish-cook-20000000-0000-0000-0000-0000000000A2"]
        reach(charred, app); reach(weeknight, app)
        XCTAssertFalse(app.buttons["dish-cook-20000000-0000-0000-0000-0000000000A3"].exists, "Another Dish is never grouped")
        XCTAssertLessThan(weeknight.frame.minY, charred.frame.minY, "Recent first")
        XCTAssertTrue(weeknight.label.contains("Score locked"), weeknight.label)
        shot("Dish Details other cooks recent", app)
        app.buttons["dish-cooks-sort"].press(forDuration: 0.2)
        let highest = app.buttons["Highest Rated"]; XCTAssertTrue(highest.waitForExistence(timeout: 5)); highest.tap()
        XCTAssertTrue(NSPredicate(format: "label CONTAINS 'Highest Rated'").evaluate(with: app.buttons["dish-cooks-sort"]))
        XCTAssertLessThan(charred.frame.minY, weeknight.frame.minY, "Highest Rated puts the unlocked 9.1 first; the locked cook is never ranked")
        shot("Dish Details other cooks highest rated", app)
        charred.tap()
        XCTAssertTrue(app.staticTexts["Charred and smoky"].waitForExistence(timeout: 8), "Each cook opens its own Dish Details")
    }

    /// The post layout Guy picked (December 28, 2026), on the card and on the post page.
    @MainActor func testPostLayoutShowsTagsCreditAndActionsInOrder() throws {
        let app = launch(extra: ["--post-layout-review"])
        let open = app.buttons["post-open-\(postID)"]; XCTAssertTrue(open.waitForExistence(timeout: 10))
        try checkLayout(app, title: open, page: false); shot("Post layout · card", app)
        open.tap(); XCTAssertTrue(app.navigationBars["Dish Details"].waitForExistence(timeout: 8))
        try checkLayout(app, title: app.staticTexts["post-title"], page: true); shot("Post layout · page", app)
        // A credit opens the post it was made from, or the Kitchen when no post is named (December 29, 2026).
        app.buttons["post-original-by"].tap()
        let done = app.buttons["Done"]; XCTAssertTrue(done.waitForExistence(timeout: 8), "No post named: the Kitchen opens"); done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 8))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let credit = app.buttons["post-inspired-by"]; reach(credit, app); credit.tap()
        XCTAssertTrue(app.navigationBars["Dish Details"].waitForExistence(timeout: 8), "Inspired by opens the post")
    }
    @MainActor private func checkLayout(_ app: XCUIApplication, title: XCUIElement, page: Bool) throws {
        let tagged = app.descendants(matching: .any).matching(identifier: "post-cooked-with").firstMatch
        XCTAssertTrue(tagged.waitForExistence(timeout: 8)); XCTAssertTrue(tagged.label.contains("with Outgoing Cook and Blocked Cook"), tagged.label)
        let time = app.staticTexts["post-time"].firstMatch, name = app.buttons["View Friendly Cook’s profile"].firstMatch
        XCTAssertTrue(time.exists && name.exists)
        XCTAssertGreaterThan(time.frame.minX, app.frame.midX, "The time is on the right")
        XCTAssertGreaterThan(tagged.frame.midY, name.frame.midY, "Tags sit under the name")
        let make = app.buttons["recreate-\(postID)"], recipe = app.buttons["post-recipe"], story = app.staticTexts["post-description-\(postID)"]
        reach(make, app)
        let credit = app.buttons["post-inspired-by"]; XCTAssertTrue(credit.exists && app.buttons["post-original-by"].exists, "Tags never hide the credit")
        XCTAssertLessThan(credit.frame.midY, make.frame.minY); XCTAssertGreaterThan(credit.frame.midY, page ? title.frame.maxY : title.frame.midY)
        XCTAssertLessThan(make.frame.maxX, recipe.frame.minX, "Make My Version left, View Recipe right")
        XCTAssertGreaterThanOrEqual(story.frame.minY, make.frame.maxY, "The description is under the actions")
    }
    @MainActor func testPostWithoutRecipeOrTagsLeavesNoGapsAndManyTagsAreCounted() throws {
        let plain = launch(recipe: false)
        let make = plain.buttons["recreate-\(postID)"]; reach(make, plain)
        XCTAssertFalse(plain.buttons["post-recipe"].exists)
        XCTAssertGreaterThan(make.frame.width, plain.frame.width * 0.85, "Make My Version fills the bar")
        XCTAssertFalse(plain.buttons["post-inspired-by"].exists)
        XCTAssertEqual(plain.descendants(matching: .any).matching(identifier: "post-cooked-with").count, 0)
        shot("Post layout · nothing extra", plain); plain.terminate()

        let many = launch(extra: ["--post-many-tags-review"])
        let tagged = many.descendants(matching: .any).matching(identifier: "post-cooked-with").firstMatch
        XCTAssertTrue(tagged.waitForExistence(timeout: 10)); XCTAssertTrue(tagged.label.contains("with Friendly Cook and 4 other Sous Chefs"), tagged.label)
        shot("Post layout · many tags", many); tagged.tap()
        XCTAssertTrue(many.navigationBars["Cooked with"].waitForExistence(timeout: 5), "A sheet slides up")
        XCTAssertTrue(many.buttons["cooked-with-person-outgoing_cook"].exists, "Everyone is listed")
        shot("Post layout · tag list", many)
        many.buttons["cooked-with-person-friend_cook"].tap()
        XCTAssertTrue(many.navigationBars["Cooked with"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(many.staticTexts["@friend_cook"].firstMatch.waitForExistence(timeout: 8), "Their Kitchen opens after the sheet closes")
    }
}

private extension XCUIElement {
    func waitForValue(_ value: String, timeout: TimeInterval = 5) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
