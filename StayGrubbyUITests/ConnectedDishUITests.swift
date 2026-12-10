import XCTest

/// Connected UI Phase 1 (November 15, 2026): one Dish page with Dish and Recipe tabs, Food Bible
/// My Recipes / Saved Recipes, and saves that reference (never copy) another creator's Recipe.
final class ConnectedDishUITests: StayGrubbyUITestCase {
    @MainActor private func launch(_ arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--test-reduce-motion"] + arguments
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15))
        return app
    }
    @MainActor private func reach(_ element: XCUIElement, _ app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), app.debugDescription)
        for _ in 0..<10 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    /// The missing-score bug (physical iPhone, December 9, 2026): a Dish opened from its Recipe in Food Bible
    /// showed a lock instead of the score Grub Rank shows, because only Grub Rank provided the score gate.
    @MainActor func testDishOpenedFromItsRecipeShowsTheSameScoreAsGrubRank() throws {
        let app = launch(["--score-unlock-fixture", "10", "--test-light"])
        let cook = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'")).firstMatch
        XCTAssertTrue(cook.waitForExistence(timeout: 10)); cook.tap()
        let title = app.staticTexts["dish-title"]; XCTAssertTrue(title.waitForExistence(timeout: 10)); let dishName = title.label
        let score = app.descendants(matching: .any)["dish-cook-score"]
        XCTAssertTrue(score.waitForExistence(timeout: 5)); let grubRankScore = score.label
        XCTAssertNotEqual(grubRankScore, "Score locked", "Ten ranked cooks unlock scores")
        let average = app.descendants(matching: .any)["dish-stat-average"]; XCTAssertTrue(average.label.hasPrefix("Average score "), average.label)
        XCTAssertFalse(average.label.contains("locked"), average.label)
        // Give the Dish a Recipe, then reach the same Dish from Food Bible.
        let add = app.buttons["dish-add-recipe"]; reach(add, app); add.tap()
        XCTAssertTrue(app.buttons["dish-recipe-manual"].waitForExistence(timeout: 5)); app.buttons["dish-recipe-manual"].tap()
        XCTAssertTrue(app.textFields["recipe-edit-title"].waitForExistence(timeout: 8)); app.buttons["recipe-save"].tap()
        XCTAssertTrue(app.segmentedControls["dish-tabs"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Food Bible"].tap()
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS %@", dishName)).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10), app.debugDescription); entry.tap()
        let tabs = app.segmentedControls["dish-tabs"]; XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["recipe-make"].waitForExistence(timeout: 10))
        shot("Recipe reader · compact facts and servings", app)
        tabs.buttons["Dish"].tap()
        XCTAssertTrue(score.waitForExistence(timeout: 5))
        XCTAssertEqual(score.label, grubRankScore, "The same cook's score wherever the Dish is opened")
        XCTAssertFalse(app.descendants(matching: .any)["dish-stat-average"].label.contains("locked"))
        shot("Dish page from Food Bible · score and stats", app)
    }

    @MainActor func testDishPageTabsShareOneHeaderAndSwitchWithoutLosingTheRanking() throws {
        let app = launch(["--discovery-fixture", "--bible-review", "--stage4-review", "--recipe-photo-review", "--test-light"])
        let cook = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'")).firstMatch
        XCTAssertTrue(cook.waitForExistence(timeout: 10)); cook.tap()
        let tabs = app.segmentedControls["dish-tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertTrue(tabs.buttons["Dish"].isSelected)
        // The header's score mark (score + "#N in Grub Rank") is one combined accessibility element.
        let rank = app.descendants(matching: .any)["dish-cook-score"]
        XCTAssertTrue(rank.waitForExistence(timeout: 5)); let rankBefore = rank.label
        XCTAssertTrue(rankBefore.contains("#1 in Grub Rank"), "The first Grub Rank row is #1: \(rankBefore)")
        // Make sure this Dish has a Recipe (Add Recipe writes it on the same Dish).
        let view = app.segmentedControls["dish-tabs"].buttons["Recipe"], add = app.buttons["dish-add-recipe"]
        for _ in 0..<8 where !(view.exists || add.exists) { app.swipeUp() }
        if !view.exists {
            reach(add, app); add.tap()
            XCTAssertTrue(app.buttons["dish-recipe-manual"].waitForExistence(timeout: 5)); app.buttons["dish-recipe-manual"].tap()
            XCTAssertTrue(app.textFields["recipe-edit-title"].waitForExistence(timeout: 8)); app.buttons["recipe-save"].tap()
        }
        reach(view, app); view.tap()
        // The Recipe tab is the same page: header stays, Recipe content is already there.
        XCTAssertTrue(tabs.buttons["Recipe"].isSelected)
        XCTAssertTrue(app.buttons["recipe-make"].waitForExistence(timeout: 3))
        // December 9, 2026: no "Dish details" row in the Recipe — the slider is the only route between them.
        XCTAssertFalse(app.buttons["recipe-open-dish"].exists); XCTAssertFalse(app.descendants(matching: .any)["recipe-makes"].exists)
        let recipeHeroOnRecipeTab = app.descendants(matching: .any)["recipe-hero"].exists
        XCTAssertFalse(app.buttons["recipe-fork"].exists)
        shot("Connected Dish page · Recipe tab", app)
        // Back and forth is immediate (no loading state) and the ranking is unchanged.
        for _ in 0..<3 {
            app.swipeDown(); app.swipeDown()
            tabs.buttons["Dish"].tap()
            XCTAssertTrue(app.buttons["cook-more-actions"].waitForExistence(timeout: 2))
            XCTAssertFalse(app.descendants(matching: .any)["Opening the Recipe"].exists)
            tabs.buttons["Recipe"].tap()
            XCTAssertTrue(app.buttons["recipe-make"].waitForExistence(timeout: 2))
        }
        tabs.buttons["Dish"].tap()
        // One header photo for the page: the same source on both tabs.
        XCTAssertEqual(app.descendants(matching: .any)["recipe-hero"].exists, recipeHeroOnRecipeTab)
        // The Dish's statistics, one unboxed line on the Dish tab (Your Cooks · Sous Remakes · Avg. Score), never a control.
        let count = app.descendants(matching: .any)["dish-stat-cooks"]
        reach(count, app); XCTAssertTrue(count.label.hasSuffix("of your cooks of this Dish"), count.label) // scoped label, Dec 10
        XCTAssertFalse(app.buttons["dish-stat-cooks"].exists); XCTAssertTrue(app.descendants(matching: .any)["dish-stat-average"].exists)
        XCTAssertFalse(app.buttons["dish-view-recipe"].exists, "The Recipe is the slider's tab, not a second button")
        XCTAssertEqual(app.descendants(matching: .any)["dish-cook-score"].label, rankBefore)
        shot("Connected Dish page · Dish tab", app)
        // All Cooks sit on the Dish tab under the shown cook (December 10, 2026).
        XCTAssertFalse(tabs.buttons["Cooks"].exists)
        let cooks = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'version-row-'")).firstMatch
        reach(cooks, app)
        shot("Connected Dish page · All Cooks on the Dish tab", app)
    }

    @MainActor func testSavedRecipeIsACreditedReferenceSeparateFromMyRecipes() throws {
        let app = launch(["--recipes-review", "--stage5-review", "--test-dark"])
        app.tabBars.buttons["My Kitchen"].tap(); XCTAssertTrue(app.buttons["friends-open"].waitForExistence(timeout: 8))
        app.buttons["friends-open"].tap()
        let friend = app.buttons["friend-person-friend_cook"]; XCTAssertTrue(friend.waitForExistence(timeout: 15)); friend.tap()
        let open = app.buttons["kitchen-recipes-open"]; reach(open, app); open.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'kitchen-recipe-' AND label CONTAINS 'Sous Chef Lemon Cake'")).firstMatch
        reach(card, app); card.tap()
        let save = app.buttons["recipe-save"]; reach(save, app)
        XCTAssertFalse(app.buttons["recipe-fork"].exists, "No in-app copy of another creator's Recipe")
        XCTAssertEqual(save.label, "Save Recipe"); save.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'recipe-save' AND label == 'Saved to Food Bible'")).firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        // The Sous Chef's Recipes open in a sheet; close it to reach the tab bar.
        for _ in 0..<4 where !app.tabBars.buttons["Food Bible"].isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        }
        app.tabBars.buttons["Food Bible"].tap()
        let library = app.segmentedControls["bible-library"]; XCTAssertTrue(library.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-' AND label CONTAINS 'Sous Chef Lemon Cake'")).firstMatch.exists,
                       "A save never becomes one of My Recipes")
        library.buttons["Saved Recipes"].tap()
        let saved = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-saved-' AND label CONTAINS 'Sous Chef Lemon Cake'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 8)); XCTAssertTrue(saved.label.contains("by "), saved.label)
        shot("Food Bible Saved Recipes dark", app)
        saved.tap()
        let unsave = app.buttons["recipe-save"]; reach(unsave, app); XCTAssertEqual(unsave.label, "Saved to Food Bible"); unsave.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'recipe-save' AND label == 'Save Recipe'")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["bible-saved-empty"].waitForExistence(timeout: 8))
    }

    /// Read caching: switching tabs and coming back neither refetches nor shows a loading screen; pull to
    /// refresh still refreshes (one request), and a content change makes the next appearance refresh.
    @MainActor func testThePassAndFoodBibleReuseLoadedContentAcrossTabSwitches() throws {
        let app = launch(["--recipes-review", "--stage5-review", "--request-log", "--test-light"])
        let log = app.descendants(matching: .any)["review-request-log"]
        func count(_ key: String) -> Int {
            let entry = log.label.split(separator: " ").first { $0.hasPrefix(key + "=") }
            return entry.flatMap { Int($0.split(separator: "=")[1]) } ?? 0
        }
        app.tabBars.buttons["The Pass"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["grub-list"].waitForExistence(timeout: 10))
        let feedLoaded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in count("social_feed.activity_page") >= 1 }, object: nil)
        wait(for: [feedLoaded], timeout: 10)
        app.tabBars.buttons["Food Bible"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-'")).firstMatch.waitForExistence(timeout: 10))
        let feed = count("social_feed.activity_page"), bible = count("recipes.library_index")
        XCTAssertGreaterThan(bible, 0)
        for _ in 0..<3 {
            app.tabBars.buttons["The Pass"].tap()
            XCTAssertFalse(app.descendants(matching: .any)["Loading posts"].exists, "Posts stay on screen")
            app.tabBars.buttons["Grub Rank"].tap()
            app.tabBars.buttons["Food Bible"].tap()
            XCTAssertFalse(app.descendants(matching: .any)["Opening your cookbook"].exists, "The cookbook stays on screen")
        }
        XCTAssertEqual(count("social_feed.activity_page"), feed, log.label)
        XCTAssertEqual(count("recipes.library_index"), bible, log.label)
        shot("Read caching · request log after tab switches", app)
        // Pull to refresh is an explicit refresh: exactly one more cookbook read.
        // (A synthesized pull is occasionally swallowed by the simulator; retry the gesture, not the assertion.)
        for _ in 0..<3 where count("recipes.library_index") == bible {
            let start = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-'")).firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 420)), withVelocity: .slow, thenHoldForDuration: 0.6)
            let refreshed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in count("recipes.library_index") > bible }, object: nil)
            _ = XCTWaiter.wait(for: [refreshed], timeout: 5)
        }
        XCTAssertEqual(count("recipes.library_index"), bible + 1, log.label)
    }

    /// My Kitchen statistics open Grub Rank with search and filters cleared. Grub Rank lists every ranked cook
    /// as its own row (owner, November 28, 2026), so both Dishes Ranked and Cooks Ranked show every cook.
    @MainActor func testKitchenStatisticsOpenGrubRankInTheMatchingView() throws {
        let app = launch(["--discovery-fixture", "--test-light"])
        func count(_ id: String) -> Int { Int(app.descendants(matching: .any)[id].label.split(separator: " ").first ?? "") ?? -1 }
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-'"))
        XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 10)); app.showAllVersions()
        app.tabBars.buttons["My Kitchen"].tap()
        let dishes = app.descendants(matching: .any)["profile-dish-count"]; XCTAssertTrue(dishes.waitForExistence(timeout: 10))
        let dishCount = count("profile-dish-count"), makes = count("profile-entry-count")
        XCTAssertEqual(dishCount, 4, "Discovery fixture: four Dishes"); XCTAssertEqual(makes, 5, "Discovery fixture: five cooks")
        dishes.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        for _ in 0..<16 where rows.count < makes { app.swipeUp() }
        XCTAssertEqual(rows.count, makes, "Grub Rank lists every cook, including a Dish's repeat cooks")
        app.tabBars.buttons["My Kitchen"].tap()
        let total = app.descendants(matching: .any)["profile-entry-count"]; XCTAssertTrue(total.waitForExistence(timeout: 10)); total.tap()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        for _ in 0..<16 where rows.count < makes { app.swipeUp() }
        XCTAssertEqual(rows.count, makes, "Cooks Ranked opens the same every-cook list")
        XCTAssertFalse(app.descendants(matching: .any)["discovery-result-count"].exists, "No search or filter narrows the list")
        shot("Grub Rank from Total Makes", app)
    }

    /// A repeat cook's Dish header shows that cook's own Grub Rank, the same "#N" as its Grub Rank row
    /// (December 10, 2026). Discovery fixture: Smoky Sunday is #1, Golden sear (same Dish) is #2.
    @MainActor func testDishHeaderShowsTheShownCooksOwnGrubRank() throws {
        let app = launch(["--discovery-fixture", "--test-light"])
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-' AND label CONTAINS 'Golden sear'")).firstMatch
        reach(row, app)
        let label = row.label
        let rank = try XCTUnwrap(label.split(separator: ",").first.flatMap { Int($0.replacingOccurrences(of: "Rank ", with: "")) }, label)
        XCTAssertGreaterThan(rank, 1, "Golden sear is below its Dish's best cook: \(label)")
        row.tap()
        let score = app.descendants(matching: .any)["dish-cook-score"]; XCTAssertTrue(score.waitForExistence(timeout: 10))
        XCTAssertTrue(score.label.contains("#\(rank) in Grub Rank"), "Header \(score.label) vs row \(label)")
        shot("Repeat cook header · own Grub Rank", app)
    }

    /// Owner steer (December 10, 2026): the Dish | Recipe slider sits directly under the photo and, once the
    /// page scrolls up, pins under the navigation bar. Light default text and dark large text.
    @MainActor func testDishSliderSitsUnderThePhotoAndPinsUnderTheNavigationBar() throws {
        for options in [["--test-light"], ["--test-dark", "--test-large-type"]] {
            let app = launch(["--discovery-fixture"] + options)
            let cook = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cook-row-' AND label CONTAINS 'Smoky Sunday'")).firstMatch
            reach(cook, app); cook.tap()
            // Give the Dish a Recipe so the slider appears, then come back to the Dish tab at the top.
            let add = app.buttons["dish-add-recipe"]; reach(add, app); add.tap()
            XCTAssertTrue(app.buttons["dish-recipe-manual"].waitForExistence(timeout: 5)); app.buttons["dish-recipe-manual"].tap()
            XCTAssertTrue(app.textFields["recipe-edit-title"].waitForExistence(timeout: 8)); app.buttons["recipe-save"].tap()
            let tabs = app.segmentedControls["dish-tabs"]; XCTAssertTrue(tabs.waitForExistence(timeout: 10))
            tabs.buttons["Dish"].tap()
            for _ in 0..<6 { app.swipeDown() }
            let hero = app.descendants(matching: .any).matching(identifier: "hero-photo").firstMatch; XCTAssertTrue(hero.waitForExistence(timeout: 5))
            XCTAssertGreaterThanOrEqual(tabs.frame.minY, hero.frame.maxY - 2, "The slider starts under the photo \(options)")
            let title = app.descendants(matching: .any).matching(identifier: "dish-title").firstMatch
            XCTAssertLessThan(tabs.frame.maxY, title.frame.minY + 2, "…and above the Dish name \(options)")
            shot("Dish slider under the photo \(options)", app)
            for _ in 0..<4 { app.swipeUp() }
            let bar = app.navigationBars.firstMatch
            XCTAssertTrue(tabs.isHittable, "Pinned slider stays usable \(options)")
            XCTAssertLessThan(abs(tabs.frame.minY - bar.frame.maxY), 24, "Pinned under the navigation bar \(options)")
            shot("Dish slider pinned \(options)", app)
            tabs.buttons["Recipe"].tap(); XCTAssertTrue(app.buttons["recipe-make"].waitForExistence(timeout: 3))
            tabs.buttons["Dish"].tap(); XCTAssertTrue(app.buttons["cook-more-actions"].waitForExistence(timeout: 2))
            app.terminate()
        }
    }
}
