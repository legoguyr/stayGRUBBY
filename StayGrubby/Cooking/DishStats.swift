import Foundation

/// The Dish page's statistics (Recipe, Dish & Cook UX overhaul, December 9, 2026). Read-only, derived on
/// every render from the same eligible Grub Rank entries Grub Rank and My Kitchen use
/// (`ScoreUnlockPolicy.entries`), so a Dish shows the same cooks and scores wherever it is opened.
///
/// Scores belong to individual ranked cooks. The average is a presentation of those cooks' existing
/// displayed scores — never a Recipe score, never stored or synced, and never another person's score.
/// Locked scores are not shown and never count as zero; unscored cooks are left out.
@MainActor struct DishStats: Equatable {
    /// Your eligible ranked cooks of this Dish.
    let cookCount: Int
    /// Arithmetic mean of those cooks' scores; nil while scores are locked or when none is scored.
    let averageScore: Double?

    static func make(dish: Dish, entries: [CookingDiscovery.Entry], scores: ScoreUnlockState) -> DishStats {
        let mine = entries.filter { $0.attempt.dish?.id == dish.id }
        return DishStats(cookCount: mine.count,
                         averageScore: average(mine.compactMap { $0.attempt.rankedItem?.score }, scores: scores))
    }

    /// Recipe scope (December 10, 2026): only the cooks made from that Recipe (`RecipeCookIndex` item IDs),
    /// among the same eligible entries. Never widened to the Recipe's Dish.
    static func make(itemIDs: Set<UUID>, entries: [CookingDiscovery.Entry], scores: ScoreUnlockState) -> DishStats {
        let mine = entries.filter { itemIDs.contains($0.attempt.rankedItemID) }
        return DishStats(cookCount: mine.count,
                         averageScore: average(mine.compactMap { $0.attempt.rankedItem?.score }, scores: scores))
    }

    /// Mean of finite scores, only when scores are unlocked.
    nonisolated static func average(_ values: [Double], scores: ScoreUnlockState) -> Double? {
        guard scores.isUnlocked else { return nil }
        let finite = values.filter(\.isFinite)
        return finite.isEmpty ? nil : finite.reduce(0, +) / Double(finite.count)
    }

    /// "8.4", or "—" when no average is available (locked or unscored). Same rounding as every score.
    func averageText(_ scores: ScoreUnlockState) -> String { averageScore.flatMap(scores.scoreText) ?? "—" }

    /// The shared statistics (Your Cooks, Average Score) for `FoodStatsLine`; `scope` names what they count
    /// for VoiceOver ("of your cooks from this Recipe"). Identifiers are prefixed per page (`dish`, `recipe`).
    func items(_ scores: ScoreUnlockState, prefix: String, scope: String) -> [SGStat] {
        let average = averageScore.flatMap(scores.scoreText)
        return [
            SGStat(value: "\(cookCount)", label: cookCount == 1 ? "Your Cook" : "Your Cooks",
                   accessibilityLabel: "\(cookCount) of your cooks \(scope)", identifier: "\(prefix)-stat-cooks"),
            SGStat(value: averageText(scores), label: "Average Score", shortLabel: "Avg. Score",
                   accessibilityLabel: average.map { "Average score \($0) \(scope)" }
                       ?? (scores.isUnlocked ? "Average score not available" : "Average score locked until \(ScoreUnlockPolicy.requiredRankedEntryCount) cooks are ranked"),
                   identifier: "\(prefix)-stat-average"),
        ]
    }
}
