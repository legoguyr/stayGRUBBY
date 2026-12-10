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

    /// Recipe page statistics (December 10, 2026): only your own Recipe, only over that Recipe's own Dish. A
    /// Dish reached through a weaker link never lends its cooks, so a Recipe count never silently becomes Dish-wide.
    @Test func recipeStatisticsCountOnlyTheOwnersRecipeDish() throws {
        let f = try CookingReRankingWorkflowTests().fixture(10); defer { withExtendedLifetime(f) {} }
        let first = try #require(f.cooks.first), dish = try #require(first.dish)
        _ = try secondCook(of: first, in: f)
        let entries = ScoreUnlockPolicy.entries(in: f.context), scores = ScoreUnlockPolicy.state(in: f.context)
        let own = try #require(DishStats.make(recipeDishID: dish.id, isOwner: true, dish: dish, entries: entries, scores: scores))
        #expect(own == DishStats.make(dish: dish, entries: entries, scores: scores), "Same selector as the Dish page")
        #expect(own.cookCount == 2)
        #expect(DishStats.make(recipeDishID: dish.id, isOwner: false, dish: dish, entries: entries, scores: scores) == nil,
                "Another creator's Recipe shows no personal statistics")
        #expect(DishStats.make(recipeDishID: nil, isOwner: true, dish: dish, entries: entries, scores: scores) == nil,
                "A Recipe without its own Dish borrows no cooks")
        let other = try #require(f.cooks[1].dish)
        #expect(DishStats.make(recipeDishID: other.id, isOwner: true, dish: dish, entries: entries, scores: scores) == nil,
                "Another Dish's Recipe never counts this Dish's cooks")
        #expect(!DishStats.appliesToRecipe(recipeDishID: nil, isOwner: true, dishID: nil))
    }

    /// Statistics columns share the width equally and never go negative (no clipped or ellipsized labels).
    @Test func statisticColumnsShareTheLine() {
        #expect(SGStatColumnsLayout.columnWidth(available: 288, count: 3, spacing: 16) == (288 - 32) / 3)
        #expect(SGStatColumnsLayout.columnWidth(available: 361, count: 1, spacing: 16) == 361)
        #expect(SGStatColumnsLayout.columnWidth(available: 10, count: 3, spacing: 16) == 0)
        #expect(SGStatColumnsLayout.columnWidth(available: 300, count: 0, spacing: 16) == 0)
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
