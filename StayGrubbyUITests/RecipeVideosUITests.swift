import XCTest

final class RecipeVideosUITests: StayGrubbyUITestCase {
    @MainActor private func recipe(_ extra: [String] = [], videos: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--social-review", "--social-review-ready", "--recipes-review", "--test-dark"] + (videos ? ["--feature-flag", "recipe_videos"] : []) + extra
        app.launchWithReviewOptions(); XCTAssertTrue(app.rankingHeader.waitForExistence(timeout: 15)); app.openRecipes()
        let search = app.textFields["bible-search"]; XCTAssertTrue(search.waitForExistence(timeout: 8)); search.tap(); search.typeText("Lemon Soup\n")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'bible-entry-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8)); row.tap(); XCTAssertTrue(app.waitForRecipeReader(timeout: 8))
        return app
    }
    @MainActor private func reach(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, app.debugDescription)
    }
    @MainActor private func shot(_ name: String) { let item = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); item.name = name; item.lifetime = .keepAlways; add(item) }
    @MainActor private func paste(_ link: String, _ app: XCUIApplication) {
        let add = app.buttons["recipe-video-add"]; reach(add, app); add.tap()
        let field = app.textFields["recipe-video-link"]; XCTAssertTrue(field.waitForExistence(timeout: 8)); field.tap(); field.typeText(link)
        app.buttons["recipe-video-use-link"].tap()
    }

    @MainActor func testHiddenUntilTurnedOn() {
        XCTAssertFalse(recipe(videos: false).buttons["recipe-video-add"].exists)
    }
    @MainActor func testPasteSearchAndRemove() {
        let app = recipe()
        paste("https://www.tiktok.com/@samplecook", app)
        XCTAssertTrue(app.staticTexts["recipe-video-message"].waitForExistence(timeout: 5)); shot("Not a video")
        app.navigationBars.buttons["Cancel"].tap()
        paste("https://www.tiktok.com/@samplecook/video/6718335390845095173", app)
        let title = app.textFields["recipe-video-title"]; XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("Norma in 60 seconds"); shot("After a link")
        app.buttons["recipe-video-save"].tap()
        let video = app.buttons["recipe-video-6718335390845095173"]; XCTAssertTrue(video.waitForExistence(timeout: 8)); XCTAssertTrue(video.label.contains("Norma in 60 seconds"))

        app.buttons["recipe-video-add"].tap(); XCTAssertTrue(app.buttons["recipe-video-search-run"].waitForExistence(timeout: 5)); shot("Add a Video")
        app.buttons["recipe-video-search-run"].tap()
        let result = app.buttons["recipe-video-result-M7lc1UVf-VE"]; XCTAssertTrue(result.waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["recipe-video-result-aaaaaaaaaaa"].exists, "Made for kids is never offered"); shot("YouTube results")
        reach(result, app); result.tap(); app.buttons["recipe-video-save"].tap()
        XCTAssertTrue(app.buttons["recipe-video-M7lc1UVf-VE"].waitForExistence(timeout: 8)); shot("Two videos on a Recipe")

        app.buttons["recipe-video-options-6718335390845095173"].tap(); app.buttons["Remove Video"].firstMatch.tap()
        XCTAssertTrue(app.buttons["recipe-video-remove-confirm"].waitForExistence(timeout: 5)); app.buttons["recipe-video-remove-confirm"].firstMatch.tap()
        XCTAssertTrue(video.waitForNonExistence(timeout: 8)); XCTAssertTrue(app.buttons["recipe-video-M7lc1UVf-VE"].exists)
    }
    /// Plays the three real players over the network, so it runs only when asked for:
    /// `TEST_RUNNER_STAYGRUBBY_LIVE_VIDEOS=1`. It taps all over each player and expects to still be on it.
    @MainActor func testLivePlayersStayOnOneVideo() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STAYGRUBBY_LIVE_VIDEOS"] == "1", "Needs the network")
        let app = recipe(["--recipe-videos-live"])
        for (link, id) in [("https://www.youtube.com/watch?v=M7lc1UVf-VE", "M7lc1UVf-VE"), ("https://www.tiktok.com/@slaterchef/video/7604913393245490454", "7604913393245490454"), ("https://www.instagram.com/reel/DhqgQC-OoLS/", "DhqgQC-OoLS")] {
            paste(link, app)
            XCTAssertTrue(app.buttons["recipe-video-save"].waitForExistence(timeout: 20), app.debugDescription); app.buttons["recipe-video-save"].tap()
            let row = app.buttons["recipe-video-\(id)"]; XCTAssertTrue(row.waitForExistence(timeout: 8)); row.tap()
            let player = app.otherElements["recipe-video-player"]; XCTAssertTrue(player.waitForExistence(timeout: 8))
            // YouTube and TikTok start by themselves, but can take a while to load. Instagram waits for a tap.
            if id != "DhqgQC-OoLS" { _ = XCTWaiter().wait(for: [expectation(for: NSPredicate(format: "value == %@", "playing"), evaluatedWith: player)], timeout: 60) }
            sleep(8); shot("\(id) 1 opened")
            player.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap(); sleep(4); shot("\(id) 2 tapped middle")
            player.swipeUp(); player.swipeLeft(); sleep(1)
            // Not the lower right on YouTube: that is its fullscreen button, which hides Done.
            for (x, y) in [(0.1, 0.06), (0.9, 0.06), (0.1, 0.93), (0.5, 0.93)] + (id == "M7lc1UVf-VE" ? [] : [(0.9, 0.93), (0.92, 0.6)]) { player.coordinate(withNormalizedOffset: .init(dx: x, dy: y)).tap(); sleep(1) }
            sleep(2); shot("\(id) 3 after swipes and edge taps")
            // YouTube doesn't allow its own links to be turned off, so only its player may leave, and only outward.
            if id != "M7lc1UVf-VE" { XCTAssertEqual(app.state, .runningForeground, id) }
            if app.state != .runningForeground { shot("\(id) left the app"); app.activate() }
            let value = player.value as? String ?? "none"
            if id == "7604913393245490454" || id == "M7lc1UVf-VE" { XCTAssertEqual(value, "playing", id) }
            print("LIVE \(id) state=\(player.value ?? "none") foreground=\(app.state == .runningForeground)")
            XCTAssertTrue(app.buttons["recipe-video-done"].waitForExistence(timeout: 5)); app.buttons["recipe-video-done"].tap()
        }
    }
}
