import Foundation

/// Presentation state only. Discovery never writes models or calls a model/network; an unset
/// Cuisine falls back to the on-device `CuisineInference` lexicon for filtering only.
nonisolated struct CookingFilters: Equatable {
    /// Browse-only selections (never stored). Within a group, any selected value matches;
    /// Avoid excludes any selected allergen. Groups combine with AND.
    var cuisineIDs: Set<String> = []
    var categories: Set<DishCategory> = []
    var dietary: Set<DietaryTag> = []
    var avoidedAllergens: Set<Allergen> = []

    var count: Int { categories.count + cuisineIDs.count + dietary.count + avoidedAllergens.count }
    var isActive: Bool { count > 0 }
}

@MainActor
enum CookingDiscovery {
    struct Entry: Identifiable {
        var id: UUID { attempt.id }
        let globalRank: Int
        let attempt: CookingAttempt
    }

    /// Build the bridge once, then walk the authoritative global order.
    /// Keep original ranks even when intervening entries do not match.
    static func entries(in list: RankingList, attempts: [CookingAttempt],
                        query: String = "", filters: CookingFilters = CookingFilters()) -> [Entry] {
        let byItem = Dictionary(attempts.map { ($0.rankedItemID, $0) }, uniquingKeysWith: { first, _ in first })
        let search = TagNormalization.key(query)
        return list.orderedItems.enumerated().compactMap { index, item in
            guard let attempt = byItem[item.id], matches(attempt, search: search, filters: filters) else { return nil }
            return Entry(globalRank: index + 1, attempt: attempt)
        }
    }

    /// The user's Dish Cuisine, else a suggestion from the Dish name (never stored).
    static func filterCuisine(for attempt: CookingAttempt) -> Cuisine? {
        if let cuisine = attempt.dish?.cuisine { return cuisine }
        return CuisineInference.suggestion(for: attempt.dish?.name ?? attempt.rankedItem?.name ?? "")
    }

    private static func matches(_ attempt: CookingAttempt, search: String, filters: CookingFilters) -> Bool {
        if !filters.cuisineIDs.isEmpty && !(filterCuisine(for: attempt).map { filters.cuisineIDs.contains($0.id) } ?? false) { return false }
        if !filters.categories.isEmpty && !filters.categories.contains(attempt.category) { return false }
        let dietary = attempt.dietaryTags
        let allergies = attempt.allergyTags
        if !filters.dietary.isEmpty && dietary.isDisjoint(with: filters.dietary) { return false }
        if !attempt.containedAllergens.isDisjoint(with: filters.avoidedAllergens) { return false }
        guard !search.isEmpty else { return true }
        let fields = [attempt.dish?.name ?? attempt.rankedItem?.name ?? "", attempt.versionLabel,
                      attempt.category.label] + dietary.map(\.label) + allergies.map(\.label) + attempt.containedAllergens.map { "Contains \($0.label)" }
        return fields.contains { TagNormalization.key($0).contains(search) }
    }
}
