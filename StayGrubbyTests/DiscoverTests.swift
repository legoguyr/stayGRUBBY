import Foundation
import Testing
@testable import StayGrubby

/// Discover's client contract (January 1, 2027): bounded requests, the server's shapes, and the search rules.
@MainActor struct DiscoverTests {
    private let author = SocialPerson(id: UUID(), displayName: "Maya", username: "maya", relationship: .none)

    @Test func pagesSendAsOfOffsetAndFilter() async throws {
        var seen: [(String, String, SocialPayload)] = []
        let post = SocialPost(id: UUID(), author: author, title: "Short Rib", versionTitle: nil, scoreText: "9.1", achievement: nil, createdAt: 1000, photoPath: nil, published: true, isAuthor: false, moderationState: "active")
        let request: SocialRequest = { endpoint, action, payload in
            seen.append((endpoint, action, payload))
            return try JSONEncoder().encode(DiscoverPage(posts: [post], hasMore: true))
        }
        let page = try await DiscoverService.page(request: request, asOf: 1234, offset: 25, filter: DiscoverFilter(kind: "cuisine", value: "Italian"))
        #expect(page.posts.map(\.id) == [post.id] && page.hasMore)
        #expect(seen[0].0 == "social_feed" && seen[0].1 == "discover")
        #expect(seen[0].2.asOf == 1234 && seen[0].2.offset == 25 && seen[0].2.cuisine == "Italian" && seen[0].2.course == nil)
        _ = try await DiscoverService.page(request: request, asOf: 1, offset: 0, filter: DiscoverFilter(kind: "course", value: "main"))
        #expect(seen[1].2.course == "main" && seen[1].2.cuisine == nil)
    }

    @Test func decodesHomeRecipesAndPeople() throws {
        let recipeID = UUID(), personID = UUID()
        let json = """
        {"facets":[{"kind":"cuisine","value":"Italian","count":3},{"kind":"course","value":"main","count":9}],
         "recipes":[{"recipeID":"\(recipeID)","recipeTitle":"Red Wine Short Ribs","dishTitle":"Red Wine Short Ribs","revision":2,
           "cooked":false,"cooks":0,"kind":"recipe","author":{"id":"\(personID)","displayName":"Jonah","username":"jonah","relationship":"none"}}],
         "people":[{"id":"\(personID)","displayName":"Jonah","username":"jonah","relationship":"incoming"}]}
        """
        let home = try JSONDecoder().decode(DiscoverHome.self, from: Data(json.utf8))
        #expect(home.facets.map(\.title) == ["Italian", DishCategory.main.label])
        #expect(home.recipes[0].id == recipeID && home.recipes[0].entry.cooked == false && home.recipes[0].author?.username == "jonah")
        #expect(home.recipes[0].detail == "By @jonah · Not cooked yet")
        #expect(home.people[0].relationship == .incoming)
    }

    @Test func recipeWithoutCreatorOrCountStillDecodes() throws {
        let json = #"{"recipeID":"\#(UUID())","recipeTitle":"Tomato Sauce","dishTitle":"Tomato Sauce","revision":1,"author":null,"kind":"component","cooks":6}"#
        let recipe = try JSONDecoder().decode(DiscoverRecipe.self, from: Data(json.utf8))
        #expect(recipe.author == nil && recipe.kind == "component" && recipe.detail == "Component · 6 cooks")
    }

    @Test func searchNeedsTwoCharactersAndDropsLeadingHandleMarks() {
        #expect(DiscoverService.searchable("a") == nil)
        #expect(DiscoverService.searchable("  short rib ") == "short rib")
        #expect(DiscoverService.searchable("@ma") == "ma")
        #expect(DiscoverService.searchable("#b") == nil)
        #expect(DiscoverService.searchable(String(repeating: "x", count: 61)) == nil)
    }

    @Test func discoverFlagIsOffByDefault() {
        #expect(!FeatureFlags.off.isOn(.discover) || DebugReviewConfiguration.current.featureFlags.contains("discover"))
        #expect(FeatureFlags(enabled: ["discover"]).isOn(.discover))
    }
}
