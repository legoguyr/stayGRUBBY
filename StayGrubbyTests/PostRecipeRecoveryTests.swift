#if DEBUG
import Foundation
import Testing
@testable import StayGrubby

/// Own posts gain a Recipe already shared with Sous Chefs; private Recipes, other people's posts and
/// posts whose Recipe the author removed are never touched (owner acceptance, November 29, 2026).
@MainActor struct PostRecipeRecoveryTests {
    private let me = SocialPerson(id: UUID(), displayName: "Me", username: "me", relationship: .none)
    private func post(author: Bool = true, attached: Bool = false, active: Bool = true) -> SocialPost {
        SocialPost(id: UUID(), author: me, title: "Soup", versionTitle: nil, scoreText: nil, achievement: nil, createdAt: 1,
                   photoPath: nil, published: true, isAuthor: author, moderationState: active ? "active" : "hidden",
                   recipeID: attached ? UUID() : nil, recipeAttachmentPresent: attached)
    }
    private func defaults() -> UserDefaults {
        let name = "post-recipe-recovery-\(UUID().uuidString)"; let value = UserDefaults(suiteName: name)!
        value.removePersistentDomain(forName: name); return value
    }
    /// A fake server: `share_options` returns `recipe`; records every `share_post`.
    private final class Server: @unchecked Sendable {
        var recipe: Recipe?; var shared: [UUID] = []; var lookups = 0
        init(_ visibility: String?) {
            recipe = visibility.map { Recipe(id: UUID(), isOwner: true, content: .init(title: "Soup"), visibility: $0, revision: 3, createdAt: 1, updatedAt: 1, saved: false) }
        }
        var request: SocialRequest {
            { endpoint, action, payload in
                if endpoint == "recipes" && action == "share_options" { self.lookups += 1; return try JSONEncoder().encode(RecipeShareOption(recipe: self.recipe)) }
                if endpoint == "recipes" && action == "share_post" { self.shared.append(payload.postID!); #expect(payload.recipeID == self.recipe?.id && payload.sourceRevision == 3); return Data("{}".utf8) }
                throw URLError(.unsupportedURL)
            }
        }
    }

    @Test func sousChefRecipeIsAttachedToOwnPostOnce() async {
        let store = defaults(), server = Server("friends"), mine = post()
        #expect(!(await PostRecipeRecovery.run(posts: [mine], request: server.request, defaults: store)).isEmpty)
        #expect(server.shared == [mine.id])
        // Checked recently: no second lookup.
        #expect((await PostRecipeRecovery.run(posts: [mine], request: server.request, defaults: store)).isEmpty)
        #expect(server.lookups == 1)
    }
    @Test func privateRecipeIsNeverAttached() async {
        let server = Server("private")
        #expect((await PostRecipeRecovery.run(posts: [post()], request: server.request, defaults: defaults())).isEmpty)
        #expect(server.shared.isEmpty)
    }
    @Test func othersPostsAttachedOnesHiddenOnesAndDeclinedOnesAreSkipped() async {
        let store = defaults(), server = Server("friends"), declined = post()
        PostRecipeRecovery.declined(declined.id, defaults: store)
        let posts = [post(author: false), post(attached: true), post(active: false), declined]
        #expect(PostRecipeRecovery.candidates(posts, defaults: store).isEmpty)
        #expect((await PostRecipeRecovery.run(posts: posts, request: server.request, defaults: store)).isEmpty)
        #expect(server.lookups == 0 && server.shared.isEmpty)
    }
    @Test func savingARecipeRechecksImmediately() async {
        let store = defaults(), server = Server(nil), mine = post(), start = Date()
        #expect((await PostRecipeRecovery.run(posts: [mine], request: server.request, defaults: store, now: start)).isEmpty)
        #expect(PostRecipeRecovery.candidates([mine], defaults: store, now: start.addingTimeInterval(60)).isEmpty)
        server.recipe = Recipe(id: UUID(), isOwner: true, content: .init(title: "Soup"), visibility: "friends", revision: 3, createdAt: 1, updatedAt: 1, saved: false)
        PostRecipeRecovery.recipeChanged(defaults: store, now: start.addingTimeInterval(120))
        #expect(!(await PostRecipeRecovery.run(posts: [mine], request: server.request, defaults: store, now: start.addingTimeInterval(180))).isEmpty)
        #expect(server.shared == [mine.id])
    }
    @Test func batchIsBounded() async {
        let server = Server("friends")
        _ = await PostRecipeRecovery.run(posts: (0..<12).map { _ in post() }, request: server.request, defaults: defaults())
        #expect(server.lookups == PostRecipeRecovery.batchLimit)
    }
}
#endif
