import SwiftUI

/// Sous Remakes (owner, November 28, 2026): how often other people cooked and saved their own version of
/// your creations. Counted on the server (`api.sous_remakes`) from existing provenance; only your own
/// creations are ever counted for you. `cooks` (distinct people) is kept for future analytics, not shown.
nonisolated struct SousRemakeCount: Codable, Equatable, Sendable { let remakes: Int; let cooks: Int }
/// `.post`: any post you can see on The Pass — the creator's Sous Remakes of that post's Dish (community
/// count; needs the `post` action, which a server without it rejects, so nothing is shown).
nonisolated enum SousRemakeScope: Hashable, Sendable { case mine, dish(UUID), recipe(UUID), post(UUID) }

/// Recently read counts, kept in memory for one minute so moving between a Dish, its Recipe and a post doesn't
/// re-ask the server (December 9, 2026). Never persisted; any content change clears it.
@MainActor enum SousRemakeCache {
    static let maximumAge: TimeInterval = 60
    private static var values: [SousRemakeScope: (count: Int, at: Date)] = [:]
    static func value(_ scope: SousRemakeScope) -> Int? {
        guard let entry = values[scope], Date().timeIntervalSince(entry.at) < maximumAge else { return nil }
        return entry.count
    }
    static func store(_ count: Int, for scope: SousRemakeScope) { values[scope] = (count, Date()) }
    static func clear() { values.removeAll() }
}

extension SousRemakeCount {
    /// The count for `scope` from the one-minute cache, else from the server; nil when it can't be read
    /// (offline, a server without the action, or a scope the caller may not see). Never estimated.
    @MainActor static func load(_ scope: SousRemakeScope, request: SocialRequest?) async -> Int? {
        guard let request else { return nil }
        if let cached = SousRemakeCache.value(scope) { return cached }
        var payload = SocialPayload(), action = "mine"
        switch scope {
        case .mine: break
        case .dish(let id): action = "dish"; payload.dishID = id
        case .recipe(let id): action = "recipe"; payload.recipeID = id
        case .post(let id): action = "post"; payload.postID = id
        }
        do {
            let value = try JSONDecoder().decode(SousRemakeCount.self, from: await request("sous_remakes", action, payload)).remakes
            SousRemakeCache.store(value, for: scope); return value
        } catch { return nil }
    }
}

/// "28 Sous Remakes" and its My Kitchen tile, shown only for a genuine count above zero. A server without the
/// endpoint, offline or any failure shows nothing; nothing is estimated or stored. Statistics lines use
/// `FoodStatsLine`, which loads the same count.
enum SousRemakesLabel {
    static func text(_ value: Int) -> String { value == 1 ? "1 Sous Remake" : "\(value) Sous Remakes" }
}
