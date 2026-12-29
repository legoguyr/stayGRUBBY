import Foundation
import Supabase
import Testing
@testable import StayGrubby

/// Rank a Dish → Recipe box (December 16, 2026): the local journal keeps the owner's text and never loses
/// pending work; the coordinator drops text from a cook that was never saved.
@MainActor struct RecipeIntakeTests {
    private func item(_ stage: RecipeIntake.Stage, age: TimeInterval = 0, raw: String = "2 eggs\nWhisk and cook.") -> RecipeIntake {
        RecipeIntake(id: UUID(), recipeID: UUID(), dishID: UUID(), dishName: "Omelette", raw: raw, createdAt: .now.addingTimeInterval(-age),
                     stage: stage, formatsWithAI: true, draft: nil, message: nil)
    }
    private func root() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("RecipeIntake-\(UUID().uuidString)") }

    @Test func journalRoundTripsAndRejectsAnotherAccount() throws {
        let root = root(), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let saved = [item(.waiting), item(.saved)]
        try RecipeIntakeJournal(version: 1, accountID: owner, items: saved).save(root: root)
        #expect(try RecipeIntakeJournal.load(root: root, accountID: owner).items == saved)
        #expect(throws: (any Error).self) { try RecipeIntakeJournal.load(root: root, accountID: UUID()) }
    }

    @Test func pruningOnlyDropsOldReviewedEntries() {
        let reviewed = (0..<(RecipeIntakeJournal.retained + 5)).map { item(.reviewed, age: TimeInterval($0)) }
        let pending = [item(.waiting, age: 10_000), item(.needsFix, age: 10_000), item(.saved, age: 10_000)]
        let kept = RecipeIntakeJournal.pruned(reviewed + pending)
        #expect(kept.filter { $0.stage == .reviewed }.count == RecipeIntakeJournal.retained)
        #expect(Set(pending.map(\.id)).isSubset(of: Set(kept.map(\.id))))
        // The newest reviewed entries stay.
        #expect(kept.contains { $0.id == reviewed[0].id } && !kept.contains { $0.id == reviewed.last!.id })
    }

    @Test func summaryCountsComeFromTheFormattedDraft() {
        var value = item(.saved)
        #expect(value.title == "Omelette" && value.ingredientCount == 0 && value.stepCount == 0)
        value.draft = RecipeContent(title: "Fluffy Omelette", components: [RecipeComponent(ingredients: [.init(name: "eggs"), .init(name: "butter")], steps: [.init(instruction: "Whisk."), .init(instruction: "Cook.")])], yield: "2")
        #expect(value.title == "Fluffy Omelette" && value.servings == "2" && value.ingredientCount == 2 && value.stepCount == 2)
        #expect(!value.needsOwner && !item(.reviewed).needsOwner && item(.needsFix).needsOwner) // Formatted Recipes are accepted automatically.
    }

    @Test func connectDropsTextFromACookThatWasNeverSavedAndKeepsTheRest() throws {
        let root = root(), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let abandoned = item(.ranking), kept = item(.needsFix)
        try RecipeIntakeJournal(version: 1, accountID: owner, items: [abandoned, kept]).save(root: root)
        let coordinator = RecipeIntakeCoordinator()
        coordinator.connect(root: root, owner: owner, request: { _, _, _ in throw URLError(.notConnectedToInternet) }, importRequest: nil, scope: nil)
        #expect(coordinator.items.map(\.id) == [kept.id])
        #expect(coordinator.originalText(recipeID: kept.recipeID) == kept.raw)
        #expect(coordinator.pending(dishID: kept.dishID)?.id == kept.id)
        coordinator.disconnect()
    }

    @Test func withoutConsentTheTextIsKeptForTheOwnerToFinish() throws {
        let root = root(), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let coordinator = RecipeIntakeCoordinator()
        coordinator.connect(root: root, owner: owner, request: { _, _, _ in throw URLError(.notConnectedToInternet) }, importRequest: nil, scope: nil)
        let dish = UUID()
        let id = try #require(coordinator.begin(dishID: dish, dishName: "Shakshuka", raw: "  eggs, tomatoes  ", formatsWithAI: false))
        #expect(coordinator.item(id)?.raw == "eggs, tomatoes" && coordinator.item(id)?.stage == .ranking)
        coordinator.cookSaved(id, dishID: dish, dishName: "Shakshuka")
        #expect(coordinator.item(id)?.stage == .needsFix)
        // Text kept without AI gets the quiet toast, never the "didn’t format" Retry pop-up.
        #expect(coordinator.failure == nil && coordinator.notice?.failed == true)
        coordinator.retryFormatting(id)
        #expect(coordinator.item(id)?.stage == .needsFix, "Retry never sends text the owner kept out of AI")
        let fix = coordinator.fixDraft(try #require(coordinator.item(id)))
        #expect(fix.draft.title == "Shakshuka")
        // Cancelling before the cook is saved keeps nothing; a saved cook's text is never discarded.
        coordinator.discard(id)
        #expect(coordinator.item(id) != nil)
        let cancelled = try #require(coordinator.begin(dishID: UUID(), dishName: "Toast", raw: "bread", formatsWithAI: false))
        coordinator.discard(cancelled)
        #expect(coordinator.item(cancelled) == nil)
        coordinator.disconnect()
    }

    /// Rank It from a tag: the Recipe waits for the cook, then becomes a credited copy on the new Dish,
    /// shared because the tagger shares theirs, so the ranker's post can offer View Recipe.
    @Test func taggedRecipeIsCopiedAndSharedOnTheNewDish() async throws {
        let root = root(), owner = UUID(), source = UUID(), dish = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        var calls: [(String, SocialPayload)] = []
        let coordinator = RecipeIntakeCoordinator()
        coordinator.connect(root: root, owner: owner, request: { _, action, payload in
            calls.append((action, payload))
            return try JSONEncoder().encode(Recipe(id: payload.targetID ?? payload.recipeID!, isOwner: true, content: .init(title: "Soup"), visibility: payload.visibility ?? "private", revision: 1, createdAt: 1, updatedAt: 1, saved: false))
        }, importRequest: nil, scope: nil)
        let id = try #require(coordinator.begin(dishID: dish, dishName: "My soup", copy: .init(title: "Soup"), of: source))
        #expect(calls.isEmpty && coordinator.item(id)?.stage == .ranking)
        coordinator.cookSaved(id, dishID: dish, dishName: "My soup")
        for _ in 0..<200 where coordinator.item(id)?.stage != .reviewed { try await Task.sleep(for: .milliseconds(10)) }
        let item = try #require(coordinator.item(id))
        #expect(item.stage == .reviewed && calls.map(\.0) == ["fork", "set_dish", "save"])
        #expect(calls.first?.1.recipeID == source && calls.first?.1.targetID == item.recipeID && calls[1].1.recipeDishID == dish)
        #expect(calls.last?.1.recipeID == item.recipeID && calls.last?.1.visibility == "friends" && calls.last?.1.expectedRevision == 1)
        #expect(coordinator.originalText(recipeID: item.recipeID) == nil, "A copy has no original text of yours")
        coordinator.disconnect()
    }
    /// The tagger stopped sharing the Recipe before the copy was made: the ranker's own save stays private.
    @Test func taggedRecipeNoLongerSharedIsSavedPrivately() async throws {
        let root = root(), dish = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        var calls: [(String, SocialPayload)] = []
        let coordinator = RecipeIntakeCoordinator()
        coordinator.connect(root: root, owner: UUID(), request: { _, action, payload in
            calls.append((action, payload))
            if action != "save" { throw PostgrestError(code: "42501", message: "Recipe unavailable") }
            return try JSONEncoder().encode(Recipe(id: payload.recipeID!, isOwner: true, content: .init(title: "Soup"), visibility: payload.visibility ?? "friends", revision: 1, createdAt: 1, updatedAt: 1, saved: false))
        }, importRequest: nil, scope: nil)
        let id = try #require(coordinator.begin(dishID: dish, dishName: "My soup", copy: .init(title: "Soup"), of: UUID()))
        coordinator.cookSaved(id, dishID: dish, dishName: "My soup")
        for _ in 0..<200 where coordinator.item(id)?.stage != .reviewed { try await Task.sleep(for: .milliseconds(10)) }
        #expect(coordinator.item(id)?.stage == .reviewed)
        #expect(calls.last?.0 == "save" && calls.last?.1.visibility == "private")
        coordinator.disconnect()
    }
}
