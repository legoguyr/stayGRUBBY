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

    /// Mean of finite scores, only when scores are unlocked.
    nonisolated static func average(_ values: [Double], scores: ScoreUnlockState) -> Double? {
        guard scores.isUnlocked else { return nil }
        let finite = values.filter(\.isFinite)
        return finite.isEmpty ? nil : finite.reduce(0, +) / Double(finite.count)
    }

    /// "8.4", or "—" when no average is available (locked or unscored). Same rounding as every score.
    func averageText(_ scores: ScoreUnlockState) -> String { averageScore.flatMap(scores.scoreText) ?? "—" }
}
