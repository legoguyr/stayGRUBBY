#if DEBUG
import Foundation
import SwiftData
import Testing
@testable import StayGrubby

/// Automatic "Share with Sous Chefs" posts carry the same Recipe the composer attaches by default
/// (November 28, 2026): a Recipe already shared with Sous Chefs is attached; a private one never is.
@MainActor struct AutomaticPostRecipeTests {
    private func run(recipeVisibility: String?) async throws -> SocialPayload? {
        let container = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext, owner = UUID()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let list = try CookingStore.prepare(context: context), item = UUID()
        var draft = CookingDraft(); draft.dishName = "Shared soup"
        var session = RankingEngine(itemID: item, orderedIDs: list.orderedItems.map(\.id), reaction: .loved)
        while session.nextOpponent != nil { session.answer(.newItem) }
        _ = try CookingStore.create(draft: draft, session: session, context: context)
        let binding = SyncStoreBinding(accountID: owner, restorationRequired: false); context.insert(binding)
        binding.enabled = true
        binding.acceptedSnapshotData = try CookingGraphExport.snapshot(context: context).encoded()
        binding.acceptedRevision += 1
        try context.save()

        let recipe = recipeVisibility.map { Recipe(id: UUID(), isOwner: true, content: .init(title: "Soup"), visibility: $0, revision: 2, createdAt: 1, updatedAt: 1, saved: false) }
        let review = SocialReview()
        var prepared: SocialPayload?
        let request: SocialRequest = { endpoint, action, payload in
            if endpoint == "recipes" && action == "share_options" { return try JSONEncoder().encode(RecipeShareOption(recipe: recipe)) }
            if endpoint == "recipes" && action == "dish" { return Data(#"{"recipe":null}"#.utf8) }
            if endpoint == "social_content" && action == "prepare" { prepared = payload }
            return try await review.request(endpoint, action, payload)
        }
        let worker = SocialPublicationCoordinator()
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        worker.record(itemID: item, includePhoto: false)
        await worker.retryNow()
        #expect(worker.status(item) == .shared)
        worker.disconnect()
        return prepared
    }

    @Test func sousChefRecipeIsAttached() async throws {
        let payload = try #require(try await run(recipeVisibility: "friends"))
        #expect(payload.includeRecipe == true && payload.recipeID != nil && payload.sourceRevision == 2)
    }
    @Test func privateRecipeIsNeverAttached() async throws {
        let payload = try #require(try await run(recipeVisibility: "private"))
        #expect(payload.includeRecipe != true && payload.recipeID == nil)
    }
    @Test func noRecipeMeansNoAttachment() async throws {
        let payload = try #require(try await run(recipeVisibility: nil))
        #expect(payload.includeRecipe != true && payload.recipeID == nil)
    }
}
#endif
