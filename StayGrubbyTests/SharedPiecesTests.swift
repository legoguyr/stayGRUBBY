import Foundation
import Testing
@testable import StayGrubby

/// The rules behind the shared pieces (December 26, 2026). Layout is covered by the screens that use them.
@MainActor struct SharedPiecesTests {
    private func person(_ name: String, _ username: String) -> SocialPerson {
        .init(id: UUID(), displayName: name, username: username, relationship: .friends)
    }

    @Test func pickerListsTheMostTaggedFirstWithoutAddingAnyone() {
        let alex = person("Alex", "alex"), sam = person("Sam", "sam"), jo = person("Jo", "jo"), away = person("Away", "away")
        let sending = SousChefPickerModel.order([alex, jo, sam], frequent: [sam, away], sharesEligibility: false)
        #expect(sending.map(\.username) == ["sam", "alex", "jo"], "Someone who can't receive it is never offered")
        let tagging = SousChefPickerModel.order([alex, jo, sam], frequent: [sam, away], sharesEligibility: true)
        #expect(tagging.map(\.username) == ["sam", "away", "alex", "jo"])
        #expect(SousChefPickerModel.order([], frequent: [sam], sharesEligibility: true).isEmpty)
    }
    @Test func pickerSearchMatchesNamesAndHandles() {
        let sam = person("Sam Rivera", "sam_cooks")
        for query in ["", "  ", "river", "@sam", "COOKS"] { #expect(SousChefPickerModel.matches(sam, query: query), "\(query)") }
        #expect(!SousChefPickerModel.matches(sam, query: "alex"))
    }

    @Test func recipeSourceKeepsEveryChoice() throws {
        let cases: [(DishSourceType, WritableKeyPath<DishSourceDraft, String>?, String)] = [
            (.original, nil, "My Own"), (.cookbook, \.cookbookTitle, "Cookbook · Zahav"),
            (.restaurant, \.restaurantName, "Restaurant · Zahav"), (.friendFamily, \.friendName, "Friend / Family · Zahav"), (.other, \.otherName, "Zahav")
        ]
        for (type, name, stored) in cases {
            var draft = DishSourceDraft(type: type); if let name { draft[keyPath: name] = " Zahav " }
            var content = RecipeContent(title: "Hummus"); RecipeSource.apply(draft, to: &content)
            #expect(content.source == stored && content.externalURL == nil)
            let read = try #require(RecipeSource.draft(content))
            #expect(read.type == type && RecipeSource.summary(read) == stored)
        }
        var unnamed = RecipeContent(); RecipeSource.apply(DishSourceDraft(type: .cookbook), to: &unnamed)
        #expect(unnamed.source == "Cookbook" && RecipeSource.draft(unnamed)?.type == .cookbook)
    }
    @Test func recipeSourceLinksAreSecureAndLeaveWithTheirChoice() {
        var online = DishSourceDraft(type: .onlineRecipe); online.onlineURL = " www.example.com/soup "
        var content = RecipeContent(title: "Soup"); RecipeSource.apply(online, to: &content)
        #expect(content.externalURL == "https://www.example.com/soup" && content.source == nil)
        #expect(RecipeSource.draft(content).map({ RecipeSource.summary($0) }) == "Online · example.com")
        RecipeSource.apply(DishSourceDraft(type: .original), to: &content)
        #expect(content.externalURL == nil && content.source == "My Own")
        RecipeSource.apply(nil, to: &content); #expect(content.source == nil && RecipeSource.draft(content) == nil)
        #expect(RecipeSource.secureLink("http://example.com") == "https://example.com" && RecipeSource.secureLink(" ") == nil)
    }
    /// Opening and closing the editor on a Recipe saved before the choices existed changes nothing.
    @Test func olderRecipeSourcesReadAndSaveUnchanged() {
        for (source, link) in [("The Home Cookbook", nil), ("Serious Eats", "https://example.com/a"), (nil, "https://example.com/a"), ("Cookbook · Zahav", "https://example.com/a"), (nil, nil)] as [(String?, String?)] {
            let saved = RecipeContent(title: "Soup", source: source, externalURL: link)
            var content = saved; RecipeSource.apply(RecipeSource.draft(saved), to: &content)
            #expect(content == saved)
        }
    }
}
