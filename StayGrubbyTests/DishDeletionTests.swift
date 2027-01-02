import Foundation
import SwiftData
import Testing
@testable import StayGrubby

/// Connected deletes (January 2, 2027): a Dish, its cooks and its Recipe go together, and a failed request
/// deletes nothing.
@MainActor struct DishDeletionTests {
    @MainActor private final class Store {
        let container: ModelContainer
        var context: ModelContext { container.mainContext }
        let list: RankingList
        init() throws {
            container = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
            _ = try CookingStore.prepare(context: container.mainContext)
            list = try CookingStore.globalRanking(context: container.mainContext)
            let binding = SyncStoreBinding(accountID: UUID(), restorationRequired: false); binding.enabled = true
            container.mainContext.insert(binding)
            try container.mainContext.save()
        }
        @discardableResult func cook(_ name: String, in dish: Dish? = nil) throws -> CookingAttempt {
            var draft = dish.map(CookingDraft.init(dish:)) ?? CookingDraft()
            draft.dishName = dish?.name ?? name
            var session = RankingEngine(itemID: UUID(), orderedIDs: list.orderedItems.map(\.id), reaction: .liked)
            while session.nextOpponent != nil { session.answer(.newItem) }
            return try CookingStore.create(draft: draft, existingDish: dish, session: session, context: context)
        }
        func operations() throws -> [String] { try context.fetch(FetchDescriptor<SyncOperation>()).sorted { $0.sequence < $1.sequence }.map(\.kind) }
    }
    @MainActor private final class Server {
        var recipes: [Recipe] = []
        var deleted: [UUID] = []
        var fails = false
        func handle(_ endpoint: String, _ action: String, _ payload: SocialPayload) throws -> Data {
            if fails { throw URLError(.notConnectedToInternet) }
            guard endpoint == "recipes" else { return Data("{}".utf8) }
            if action == "delete", let id = payload.recipeID { deleted.append(id); return Data("{}".utf8) }
            return try JSONEncoder().encode(DishRecipeResponse(recipe: recipes.first, recipes: recipes))
        }
    }
    private func recipe(dish: UUID?, owner: Bool = true) -> Recipe {
        var value = Recipe(id: UUID(), isOwner: owner, content: RecipeContent(title: "Risotto"), visibility: "private", revision: 1, createdAt: 1, updatedAt: 1, saved: false)
        value.dishID = dish
        return value
    }

    @Test func deletingADishTakesItsCooksEvidenceAndOnlyItsOwnRecipes() async throws {
        let s = try Store(), server = Server()
        let soup = try s.cook("Soup"), first = try s.cook("Risotto")
        let risotto = try #require(first.dish)
        let second = try s.cook("Risotto", in: risotto), salad = try s.cook("Salad")
        let id = risotto.id, cooks = Set([first.id, second.id]), items = Set([first.rankedItemID, second.rankedItemID])
        let mine = recipe(dish: id)
        server.recipes = [mine, recipe(dish: nil), recipe(dish: UUID()), recipe(dish: id, owner: false)]
        let before = try s.operations()

        let gone = try await DishDeletion.deleteDish(id, context: s.context, mediaRoot: nil, request: server.handle, intake: nil)
        #expect(Set(gone) == cooks && server.deleted == [mine.id])
        #expect(Set(try s.context.fetch(FetchDescriptor<Dish>()).map(\.name)) == ["Soup", "Salad"])
        #expect(Set(s.list.orderedItems.map(\.id)) == Set([soup.rankedItemID, salad.rankedItemID]))
        let evidence = try s.context.fetch(FetchDescriptor<Comparison>())
        #expect(evidence.allSatisfy { !items.contains($0.firstItemID) && !items.contains($0.secondItemID) })
        #expect(try s.operations() == before + ["deleteDish"], "One synced edit for the whole Dish")

        // Already gone (another iPhone): nothing more to delete, no error, no write.
        server.recipes = []
        #expect(try await DishDeletion.deleteDish(id, context: s.context, mediaRoot: nil, request: server.handle, intake: nil).isEmpty)
        #expect(try s.operations() == before + ["deleteDish"])
    }

    @Test func aFailedRequestDeletesNothing() async throws {
        let s = try Store(), server = Server(); server.fails = true
        let dish = try #require(try s.cook("Risotto").dish), before = try s.operations()
        await #expect(throws: (any Error).self) {
            try await DishDeletion.deleteDish(dish.id, context: s.context, mediaRoot: nil, request: server.handle, intake: nil)
        }
        #expect(try s.context.fetchCount(FetchDescriptor<CookingAttempt>()) == 1 && s.list.items.count == 1)
        #expect(try s.operations() == before)
    }

    @Test func aPostCanTakeNothingItsCookOrItsWholeDish() async throws {
        let s = try Store(), server = Server()
        let first = try s.cook("Risotto"), dish = try #require(first.dish)
        try s.cook("Risotto", in: dish); let third = try s.cook("Risotto", in: dish)
        func post(_ cook: CookingAttempt, author: Bool = true) -> SocialPost {
            SocialPost(id: UUID(), author: SocialPerson(id: UUID(), displayName: "Cook", username: "cook", relationship: .none), title: "Risotto", versionTitle: nil,
                       scoreText: nil, achievement: nil, createdAt: 1, photoPath: nil, published: true, isAuthor: author, moderationState: "active", sourceAttemptID: cook.id)
        }
        func finish(_ scope: PostDeletionScope, _ post: SocialPost) async throws -> Int {
            try await DishDeletion.finish(scope, post: post, context: s.context, mediaRoot: nil, request: server.handle, intake: nil).count
        }
        let other = post(third, author: false), last = post(third)
        #expect(try await finish(.post, last) == 0)
        #expect(try await finish(.dish, other) == 0, "Someone else's post never reaches your Dishes")
        #expect(dish.attempts.count == 3)
        #expect(try await finish(.cook, post(first)) == 1)
        #expect(dish.attempts.count == 2 && server.deleted.isEmpty)
        #expect(try await finish(.dish, last) == 2)
        #expect(try s.context.fetchCount(FetchDescriptor<Dish>()) == 0)
    }

    @Test func confirmationsSayWhatGoes() {
        let one = DeletionCopy.dish(cooks: 1, hasRecipe: true, recoverable: true, signedIn: true)
        #expect(one.contains("its cook from Grub Rank, and any posts of it from The Pass") && one.contains("Recently Deleted for 30 days"))
        #expect(DeletionCopy.dish(cooks: 3, hasRecipe: false, recoverable: true, signedIn: true).contains("all 3 of its cooks"))
        #expect(!DeletionCopy.dish(cooks: 3, hasRecipe: false, recoverable: true, signedIn: true).contains("Recipe"))
        #expect(!DeletionCopy.dish(cooks: 1, hasRecipe: nil, recoverable: true, signedIn: false).contains("Pass"))
        #expect(DeletionCopy.post(dish: "Risotto", cooks: 1, recoverable: true).contains("delete “Risotto” from your Grub Rank?"))
        #expect(DeletionCopy.post(dish: nil, cooks: nil, recoverable: true).contains("ranking stay intact"))
    }

    @Test func aDeletedDishDropsItsWaitingRecipeText() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DishDeletion-\(UUID().uuidString)"), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        func item() -> RecipeIntake {
            RecipeIntake(id: UUID(), recipeID: UUID(), dishID: UUID(), dishName: "Omelette", raw: "2 eggs", createdAt: .now, stage: .needsFix, formatsWithAI: true, draft: nil, message: nil)
        }
        let gone = item(), kept = item()
        try RecipeIntakeJournal(version: 1, accountID: owner, items: [gone, kept]).save(root: root)
        let intake = RecipeIntakeCoordinator()
        intake.connect(root: root, owner: owner, request: { _, _, _ in throw URLError(.notConnectedToInternet) }, importRequest: nil, scope: nil)
        intake.dishDeleted(gone.dishID)
        #expect(intake.items.map(\.id) == [kept.id])
        #expect(try RecipeIntakeJournal.load(root: root, accountID: owner).items.map(\.id) == [kept.id])
        intake.disconnect()
    }
}
