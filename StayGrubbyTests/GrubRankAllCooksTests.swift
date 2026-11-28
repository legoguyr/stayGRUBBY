import Foundation
import SwiftData
import Testing
@testable import StayGrubby

/// Grub Rank lists every ranked cook (owner, November 28, 2026): a repeat cook ranked below its Dish's
/// best cook was previously hidden by the one-row-per-Dish projection.
@MainActor struct GrubRankAllCooksTests {
    @Test func repeatCookOfOneDishGetsItsOwnRowAndRank() throws {
        let container = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext, list = try CookingStore.prepare(context: context)
        func rank(_ name: String, dish: Dish? = nil, wins: Bool) throws -> CookingAttempt {
            var draft = CookingDraft(); draft.dishName = name
            var session = RankingEngine(itemID: UUID(), orderedIDs: list.orderedItems.map(\.id), reaction: .liked)
            while session.nextOpponent != nil { session.answer(wins ? .newItem : .existingItem) }
            return try CookingStore.create(draft: draft, existingDish: dish, session: session, context: context)
        }
        let first = try rank("Ragu", wins: true)
        let other = try rank("Tacos", wins: false)
        let repeatCook = try rank("Ragu", dish: first.dish, wins: false) // Ranks below both: previously hidden.
        let before = (Set(list.comparisons.map(\.id)), Dictionary(uniqueKeysWithValues: list.items.map { ($0.id, $0.strength) }))
        let eligible = ScoreUnlockPolicy.entries(in: context, list: list)
        let rows = RankingsPresentation.entries(eligible, matching: eligible, mode: .allVersions)
        #expect(rows.map(\.attempt.id) == [first.id, other.id, repeatCook.id])
        #expect(rows.map(\.globalRank) == [1, 2, 3])
        #expect(RankingsPresentation.entries(eligible, matching: eligible, mode: .topVersion).count == 2) // The old view.
        #expect(first.dish?.id == repeatCook.dish?.id && first.rankedItemID != repeatCook.rankedItemID)
        #expect(repeatCook.otherCookCountLabel == "Cooked 2 times" && other.otherCookCountLabel == nil)
        #expect(Set(list.comparisons.map(\.id)) == before.0) // Presentation only: no evidence or strength change.
        #expect(Dictionary(uniqueKeysWithValues: list.items.map { ($0.id, $0.strength) }) == before.1)
    }
}
