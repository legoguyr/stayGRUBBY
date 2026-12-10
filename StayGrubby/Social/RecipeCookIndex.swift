import Foundation

/// One of your own cooks made from a Recipe: the ranked item it belongs to and the Recipe revision it was made
/// from (`api.recipe_cooks`, recorded evidence in `recipe_cooks`; December 10, 2026). Never another person's.
nonisolated struct RecipeCookLink: Codable, Hashable, Sendable {
    let itemID: UUID
    var attemptID: UUID? = nil
    let revision: Int
}
nonisolated struct RecipeCookLinksPage: Codable, Sendable { let cooks: [RecipeCookLink] }

/// Your cooks of one Recipe, read once and kept in memory for a minute (never persisted). It is the only
/// source for Recipe-scoped statistics and "which revision did I cook": when it can't be read, callers show
/// nothing rather than falling back to the Dish's cooks, so a Recipe count never silently becomes a Dish count.
@MainActor enum RecipeCookIndex {
    static let maximumAge: TimeInterval = 60
    private static var values: [UUID: (links: [RecipeCookLink], at: Date)] = [:]

    static func load(_ recipeID: UUID, request: SocialRequest?) async -> [RecipeCookLink]? {
        if let entry = values[recipeID], Date().timeIntervalSince(entry.at) < maximumAge { return entry.links }
        guard let request else { return nil }
        var payload = SocialPayload(); payload.recipeID = recipeID
        do {
            let links = try JSONDecoder().decode(RecipeCookLinksPage.self, from: await request("recipe_cooks", "mine", payload)).cooks
            values[recipeID] = (links, Date()); return links
        } catch { return nil }
    }
    static func clear() { values.removeAll() }

    /// Revision used per ranked item ("Recipe rev. 2" on a cook row).
    static func revisions(_ links: [RecipeCookLink]) -> [UUID: Int] {
        Dictionary(links.map { ($0.itemID, $0.revision) }, uniquingKeysWith: { first, _ in first })
    }
    /// How many of your cooks used each revision ("Cooked twice" in Recipe History).
    static func cooksPerRevision(_ links: [RecipeCookLink]) -> [Int: Int] {
        links.reduce(into: [:]) { $0[$1.revision, default: 0] += 1 }
    }
}
