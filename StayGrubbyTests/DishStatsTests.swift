import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import StayGrubby

/// Dish page statistics (Recipe, Dish & Cook UX overhaul, December 9, 2026): your eligible cooks and the
/// arithmetic average of their existing scores, from the same entries as Grub Rank. Never writes.
@MainActor struct DishStatsTests {
    private func secondCook(of existing: CookingAttempt, in f: CookingReRankingWorkflowTests.Fixture) throws -> CookingAttempt {
        var draft = CookingDraft(dish: try #require(existing.dish)); draft.versionTitle = "Second"
        var session = RankingEngine(itemID: UUID(), orderedIDs: f.list.orderedItems.map(\.id), reaction: .liked)
        while session.nextOpponent != nil { session.answer(.newItem) }
        return try CookingStore.create(draft: draft, existingDish: existing.dish, session: session, context: f.context)
    }

    @Test func averageIsTheMeanOfThisDishsEligibleScoredCooksOnly() throws {
        let f = try CookingReRankingWorkflowTests().fixture(10); defer { withExtendedLifetime(f) {} }
        let first = try #require(f.cooks.first), dish = try #require(first.dish)
        let second = try secondCook(of: first, in: f)
        let before = try CookingGraphExport.snapshot(context: f.context)
        let entries = ScoreUnlockPolicy.entries(in: f.context), scores = ScoreUnlockPolicy.state(in: f.context)
        #expect(scores.isUnlocked)
        let stats = DishStats.make(dish: dish, entries: entries, scores: scores)
        #expect(stats.cookCount == 2)
        let expected = ([first, second].compactMap { $0.rankedItem?.score }).reduce(0, +) / 2
        #expect(abs((stats.averageScore ?? .nan) - expected) < 0.000_001)
        #expect(stats.averageText(scores) == scores.scoreText(expected))
        // Another Dish's cooks never count, and a one-cook Dish averages to its own cook's score.
        let other = try #require(f.cooks[1].dish)
        let single = DishStats.make(dish: other, entries: entries, scores: scores)
        #expect(single.cookCount == 1 && single.averageScore == f.cooks[1].rankedItem?.score)
        // Presentation only: the cooking graph is unchanged.
        #expect(try CookingGraphExport.snapshot(context: f.context) == before)
    }

    @Test func lockedOrUnscoredAveragesShowADashNeverZero() throws {
        let f = try CookingReRankingWorkflowTests().fixture(3); defer { withExtendedLifetime(f) {} }
        let dish = try #require(f.cooks.first?.dish)
        let scores = ScoreUnlockPolicy.state(in: f.context)
        #expect(!scores.isUnlocked)
        let stats = DishStats.make(dish: dish, entries: ScoreUnlockPolicy.entries(in: f.context), scores: scores)
        #expect(stats.cookCount == 1, "Cooks are counted while scores are locked")
        #expect(stats.averageScore == nil && stats.averageText(scores) == "—")
        let unlocked = ScoreUnlockState(rankedEntryCount: ScoreUnlockPolicy.requiredRankedEntryCount)
        #expect(DishStats.average([], scores: unlocked) == nil)
        #expect(DishStats.average([.nan, 8, 6], scores: unlocked) == 7, "Non-finite scores are left out, not zero")
        #expect(DishStats.average([8, 6], scores: .locked) == nil)
    }

    /// The missing-score bug: the score gate was injected only by Grub Rank, so the Dish page opened from a
    /// Recipe (Food Bible) read the default `.locked`. The root gate reads the same state as Grub Rank.
    @Test func everyTabReadsTheSameScoreGate() throws {
        let f = try CookingReRankingWorkflowTests().fixture(10); defer { withExtendedLifetime(f) {} }
        #expect(ScoreUnlockPolicy.state(in: f.context) == ScoreUnlockPolicy.state(in: f.context, list: f.list))
        #expect(ScoreUnlockPolicy.state(in: f.context).isUnlocked)
        #expect(EnvironmentValues().scoreUnlockState == .locked, "Without the root gate a score falls back to locked")
    }
}

/// Recipe scope (December 10, 2026): only cooks made from that Recipe, never widened to its Dish.
@MainActor struct RecipeScopedStatsTests {
    @Test func recipeStatisticsCountOnlyTheCooksMadeFromIt() throws {
        let f = try CookingReRankingWorkflowTests().fixture(10); defer { withExtendedLifetime(f) {} }
        let entries = ScoreUnlockPolicy.entries(in: f.context), scores = ScoreUnlockPolicy.state(in: f.context)
        let made = try #require(f.cooks.first)
        let recipe = DishStats.make(itemIDs: [made.rankedItemID], entries: entries, scores: scores)
        #expect(recipe.cookCount == 1 && recipe.averageScore == made.rankedItem?.score)
        // Unknown or empty: zero cooks and no average, never the Dish's cooks.
        let none = DishStats.make(itemIDs: [], entries: entries, scores: scores)
        #expect(none.cookCount == 0 && none.averageScore == nil && none.averageText(scores) == "—")
        let items = recipe.items(scores, prefix: "recipe", scope: "from this Recipe")
        #expect(items.map(\.identifier) == ["recipe-stat-cooks", "recipe-stat-average"])
        #expect(items[0].accessibilityLabel == "1 of your cooks from this Recipe")
        #expect(items[1].label == "Average Score" && items[1].shortLabel == "Avg. Score")
    }

    @Test func recordedRevisionsAreGroupedNeverInferred() {
        let a = UUID(), b = UUID(), c = UUID()
        let links = [RecipeCookLink(itemID: a, revision: 1), RecipeCookLink(itemID: b, revision: 1), RecipeCookLink(itemID: c, revision: 3)]
        #expect(RecipeCookIndex.revisions(links) == [a: 1, b: 1, c: 3])
        #expect(RecipeCookIndex.cooksPerRevision(links) == [1: 2, 3: 1])
        #expect(RecipeCookIndex.revisions([]).isEmpty)
    }
}
