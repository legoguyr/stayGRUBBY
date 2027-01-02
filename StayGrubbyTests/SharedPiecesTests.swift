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
    @Test func sourceDetailsReadAsOneLine() throws {
        func line(_ draft: DishSourceDraft, isMine: Bool = true) throws -> FoodSource {
            var content = RecipeContent(title: "Norma"); RecipeSource.apply(draft, to: &content)
            let saved = try JSONDecoder().decode(RecipeContent.self, from: JSONEncoder().encode(content))
            #expect(RecipeSource.draft(saved) == RecipeSource.draft(content))
            return try #require(FoodSource(saved, isMine: isMine))
        }
        var book = DishSourceDraft(choice: .cookbook); book.cookbookTitle = "Sunday in Sicily"; book.cookbookAuthors = "Sample Author"; book.cookbookPage = "112"
        #expect(try line(book).sentence == "From Sunday in Sicily" && line(book).detail == "Sample Author · page 112")
        book.changed = true; #expect(try line(book).sentence == "Adapted from Sunday in Sicily")
        var restaurant = DishSourceDraft(choice: .restaurant); restaurant.restaurantName = "Trattoria"; restaurant.restaurantLocation = "Chicago"
        #expect(try line(restaurant).sentence == "Inspired by Trattoria" && line(restaurant).detail == "Chicago")
        var online = DishSourceDraft(choice: .online); online.onlineURL = "www.example.com/a"; online.onlineRecipeName = "Crispy pasta"
        #expect(try line(online).sentence == "From example.com" && line(online).detail == "Crispy pasta")
        var family = DishSourceDraft(choice: .friendFamily); #expect(try line(family).sentence == "A family Recipe")
        family.friendName = "Rose"; #expect(try line(family).sentence == "From Rose")
        let chef = person("Sam Rivera", "sam_cooks")
        #expect(try line(DishSourceDraft(sousChef: chef, id: chef.id)).sentence == "From @sam_cooks")
        #expect(try line(DishSourceDraft(sousChef: nil, id: chef.id)).sentence == "From a Sous Chef")
        #expect(try line(DishSourceDraft(choice: .myOwn)).sentence == "My own Recipe")
        #expect(FoodSource(RecipeContent(source: "My Own"), isMine: false) == nil)
    }
    @Test func oldAILabelsAreNotSourcesAndRemovingASourceIsExplicit() throws {
        #expect(RecipeSource.draft(RecipeContent(source: "User dictation")) == nil && RecipeSource.line(" Provided recipe text ") == nil)
        var content = RecipeContent(title: "Soup", source: "Cookbook · Zahav"); RecipeSource.apply(nil, to: &content)
        #expect(content.source == nil && content.sourceDetails == RecipeSourceDetails())
        let sent = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(content)) as? [String: Any])
        #expect((sent["sourceDetails"] as? [String: Any])?.isEmpty == true)
    }
    @Test func aCarriedSourceNeverReplacesTheRecipesOwn() {
        var book = DishSourceDraft(choice: .cookbook); book.cookbookTitle = "Zahav"
        let carried = SourceSharing.carried(book)
        var empty = RecipeContent(title: "Hummus"), named = RecipeContent(title: "Hummus", source: "Serious Eats")
        carried?.fill(&empty); carried?.fill(&named)
        #expect(empty.source == "Cookbook · Zahav" && empty.sourceDetails?.name == "Zahav" && named.source == "Serious Eats" && SourceSharing.carried(nil) == nil)
    }
    @Test func booksComeFromYourOwnRecipesAndDishes() throws {
        func entry(_ title: String, _ book: String?, author: String? = nil, page: String? = nil, updated: Double) -> CookbookEntry {
            CookbookEntry(dishID: nil, recipeID: UUID(), dishTitle: title, recipeTitle: title, course: nil, cuisine: nil, revision: 1, updatedAt: updated,
                          sourceDetails: book.map { RecipeSourceDetails(kind: "cookbook", name: $0, author: author, page: page) })
        }
        let entries = [entry("Norma", "Sunday in Sicily", author: "Sample Author", page: "112", updated: 1), entry("Caponata", "sunday in sicily ", updated: 3),
                       entry("Stew", "The Weeknight Pot", updated: 2), entry("Plain", nil, updated: 9)]
        let books = SourceBooks.used(entries: entries, dishes: [])
        #expect(books.map(\.title) == ["sunday in sicily", "The Weeknight Pot"] && books.first?.author == "Sample Author")
        let items = SourceBooks.items(in: try #require(books.first), entries: entries, dishes: [])
        #expect(items.map(\.entry.recipeTitle) == ["Caponata", "Norma"] && items.last?.page == "112")
        #expect(SourceBook(title: "Zahav", author: "A")?.contains(title: "zahav", author: "B") == false && SourceBook(title: " ", author: nil) == nil)
    }
}
