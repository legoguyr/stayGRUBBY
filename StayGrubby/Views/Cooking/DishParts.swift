import SwiftUI
import SwiftData
import Supabase

// D2 Unified Dish Detail parts (FOOD_ARCHITECTURE §8). Each part owns one record and is
// shared by Dish Detail (from Grub Rank) and the Recipe reader (from Food Bible).

/// Dish name, the selected cook's name, and that cook's score with its own place in Grub Rank — the
/// same `FoodIdentityBlock` as a post on The Pass (December 9, 2026). "Signature Dish" marks the #1 cook.
/// Scores belong to ranked cooks: this is the shown cook's score, never a Dish or Recipe score.
struct DishIdentityHeader: View {
    let attempt: CookingAttempt
    @Environment(\.scoreUnlockState) private var scores
    var body: some View {
        FoodIdentityBlock(eyebrow: globalRank == 1 ? "Signature Dish" : nil, title: attempt.dish?.name ?? "Dish",
                          subtitle: attempt.meaningfulVersionLabel) {
            if let item = attempt.rankedItem {
                FoodScoreMark(text: scores.scoreText(item.score), rank: globalRank.map { "#\($0) in Grub Rank" }, rankIdentifier: "dish-position")
                    .accessibilityIdentifier("dish-cook-score")
            }
        }
    }
    /// The shown cook's own place in Grub Rank: the same number as its Grub Rank row and its All Cooks
    /// "#N" (December 10, 2026; every cook is its own Grub Rank row since November 28). Presentation only.
    private var globalRank: Int? {
        guard let item = attempt.rankedItem, let ordered = item.list?.orderedItems,
              let index = ordered.firstIndex(where: { $0.id == item.id }) else { return nil }
        return index + 1
    }
}

/// 4 Your Cooks · 12 Sous Remakes · 8.7 Average Score — the Dish's statistics (December 9–10, 2026). Counts
/// and the average come from `DishStats` (the same eligible entries as Grub Rank); Sous Remakes is the server
/// count for this Dish. Laid out by `SGStatLine`, which never clips a label. Nothing here writes.
struct DishStatsRow: View {
    let dish: Dish
    @Environment(\.scoreUnlockState) private var scores
    @Environment(\.modelContext) private var context
    /// Observed so the statistics refresh when a cook is ranked, re-ranked or deleted.
    @Query private var attempts: [CookingAttempt]
    var body: some View {
        let _ = attempts.count
        let stats = DishStats.make(dish: dish, entries: ScoreUnlockPolicy.entries(in: context), scores: scores)
        FoodStatsLine(stats: stats.items(scores, prefix: "dish", scope: "of this Dish"), remakes: .dish(dish.id))
    }
}

/// The same statistics for a Recipe, counting only your cooks made from it (`RecipeCookIndex`), and its Sous
/// Remakes for its owner. Shown once that list is known; never falls back to the Dish's cooks, never a
/// Recipe score — the average is of your own cooks' scores.
struct RecipeStatsRow: View {
    let recipe: Recipe
    @Environment(\.scoreUnlockState) private var scores
    @Environment(\.modelContext) private var context
    @Environment(\.socialRequest) private var request
    @Query private var attempts: [CookingAttempt]
    @State private var links: [RecipeCookLink]?
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            if let links, !links.isEmpty || recipe.isOwner {
                let _ = attempts.count
                let stats = DishStats.make(itemIDs: Set(links.map(\.itemID)), entries: ScoreUnlockPolicy.entries(in: context), scores: scores)
                Text("From this Recipe").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .textCase(.uppercase).accessibilityHidden(true)
                FoodStatsLine(stats: stats.items(scores, prefix: "recipe", scope: "from this Recipe"),
                              remakes: recipe.isOwner ? .recipe(recipe.id) : nil)
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("recipe-stats")
        .task(id: recipe.id) { links = await RecipeCookIndex.load(recipe.id, request: request) }
        .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in
            RecipeCookIndex.clear(); Task { links = await RecipeCookIndex.load(recipe.id, request: request) }
        }
    }
}

/// Every cook of one Dish with name, global rank, gated score and date. Cook Again is offered
/// by the host; a cook's name is edited in Edit Cook. `current` marks the cook Dish Detail is showing.
struct DishCooksSection: View {
    let dish: Dish
    var current: CookingAttempt? = nil
    /// Destination-based rows for hosts outside the Grub Rank stack (the Recipe reader).
    var linksByDestination = false
    /// A cook's own page lists only the Dish's other cooks (the current one is the page itself).
    var othersOnly = false
    var title = "Cooks"
    /// The Recipe revision each cook was made from, by ranked item (`RecipeCookIndex`); shown as "Recipe rev. N"
    /// only where it was recorded — never inferred.
    var revisions: [UUID: Int] = [:]
    var cookAgain: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            if textSize.isAccessibilitySize || cookAgain == nil {
                SGSectionHeader(title: title)
                if let cookAgain { cookAgainButton(cookAgain) }
            } else if let cookAgain {
                SGSectionHeader(title: title) { cookAgainButton(cookAgain) }
            }
            let marks = CookMarks(entries: entries)
            let shown = othersOnly ? entries.filter { $0.attempt.id != current?.id } : entries
            if othersOnly && shown.isEmpty {
                Text("This is your only cook of this Dish so far.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    .accessibilityIdentifier("dish-no-other-cooks")
            }
            ForEach(shown, id: \.attempt.id) { entry in
                let tags = marks.tags(for: entry.attempt) + (revisions[entry.attempt.rankedItemID].map { ["Recipe rev. \($0)"] } ?? [])
                if entry.attempt.id == current?.id {
                    row(entry.attempt, rank: entry.rank, current: true, tags: tags)
                } else if linksByDestination {
                    NavigationLink { AttemptDetailView(attempt: entry.attempt) } label: { row(entry.attempt, rank: entry.rank, current: false, tags: tags) }
                        .buttonStyle(.plain)
                } else {
                    NavigationLink(value: entry.attempt.id) { row(entry.attempt, rank: entry.rank, current: false, tags: tags) }
                        .buttonStyle(.plain)
                }
            }
        }.padding(.vertical, SGTheme.Space.medium)
    }

    private func cookAgainButton(_ action: @escaping () -> Void) -> some View {
        Button("Cook Again", systemImage: "plus", action: action)
            .labelStyle(SGCenteredActionLabelStyle())
            .buttonStyle(SGButtonStyle()).accessibilityIdentifier("detail-new-version")
            .disabled(current?.rankedItem?.list == nil && current != nil)
    }

    /// Cooks in true global rank order; cooks without a ranked item are omitted.
    var entries: [(rank: Int, attempt: CookingAttempt)] {
        guard let ordered = dish.attempts.lazy.compactMap({ $0.rankedItem?.list }).first?.orderedItems else { return [] }
        let ranks = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($0.element.id, $0.offset + 1) })
        return dish.attempts.compactMap { cook in ranks[cook.rankedItemID].map { ($0, cook) } }.sorted { $0.rank < $1.rank }
    }

    private func row(_ cook: CookingAttempt, rank: Int, current: Bool, tags: [String]) -> some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            HStack(spacing: SGTheme.Space.small) {
                // Every row keeps the thumbnail column (placeholder without a photo) so the journal aligns.
                DishPhoto(media: cook.primaryImage, thumbnail: true, name: cook.meaningfulVersionLabel ?? cook.dish?.name ?? "Dish")
                    .sgPhotoFrame(.compactThumbnail)
                if !textSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        CookVersionIdentity(cook: cook)
                        CookTags(tags: tags)
                    }
                }
                Spacer(minLength: 0)
                Text("#\(rank)").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                if let item = cook.rankedItem { ScoreBadge(score: item.score) }
                Image(systemName: current ? "checkmark.circle.fill" : "chevron.right")
                    .foregroundStyle(current ? SGTheme.ColorToken.accent : .secondary)
            }
            if textSize.isAccessibilitySize { CookVersionIdentity(cook: cook); CookTags(tags: tags) }
        }
        .padding(.vertical, SGTheme.Space.small).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(([cook.meaningfulVersionLabel.map { "\($0), cook of \(dish.name)" } ?? dish.name, "rank \(rank)"] + tags).joined(separator: ", "))
        .accessibilityIdentifier("version-row-\(cook.id)")
        .accessibilityHint(current ? "Current cook" : "Opens this cook")
    }
}

/// Which cooks of a Dish are the most recent and the best ranked. Presentation only: rank order comes
/// from the existing global Grub Rank (never a new score), dates from the cooks themselves.
struct CookMarks {
    let latestID: UUID?
    let topID: UUID?
    init(entries: [(rank: Int, attempt: CookingAttempt)]) {
        guard entries.count > 1 else { latestID = nil; topID = nil; return }
        topID = entries.min { $0.rank < $1.rank }?.attempt.id
        latestID = entries.max { ($0.attempt.cookedAt ?? $0.attempt.createdAt) < ($1.attempt.cookedAt ?? $1.attempt.createdAt) }?.attempt.id
    }
    func tags(for cook: CookingAttempt) -> [String] {
        [cook.id == latestID ? "Latest" : nil, cook.id == topID ? "Top cook" : nil].compactMap { $0 }
    }
}

/// Quiet capsule tags under a cook's name ("Latest", "Top cook").
struct CookTags: View {
    let tags: [String]
    var body: some View {
        if !tags.isEmpty {
            HStack(spacing: SGTheme.Space.xSmall) {
                ForEach(tags, id: \.self) { tag in
                    Text(tag).font(.caption.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(SGTheme.ColorToken.accent.opacity(0.1), in: Capsule())
                }
            }.accessibilityHidden(true)
        }
    }
}

/// Edit Dish, then Edit Recipe (or Add Recipe when the Dish has none): the one edit group offered wherever
/// the owner edits a Dish — the Dish page's ⋯ on either tab and the ⋯ on their own post on The Pass
/// (owner steer, December 13, 2026: "it's all the same Lego connector"). Each host supplies the actions;
/// the sheets they open are the same `EditCookingView`, `RecipeEditor` and `AddRecipeFlow` everywhere.
struct DishEditMenuItems: View {
    var editDish: (() -> Void)?
    var editRecipe: (() -> Void)? = nil
    var addRecipe: (() -> Void)? = nil
    var recipeSymbol = "book"
    var dishIdentifier = "detail-edit-cook"
    var recipeIdentifier = "dish-edit-recipe"
    var body: some View {
        if let editDish { Button("Edit Dish", systemImage: "pencil", action: editDish).accessibilityIdentifier(dishIdentifier) }
        if let editRecipe { Button("Edit Recipe", systemImage: recipeSymbol, action: editRecipe).accessibilityIdentifier(recipeIdentifier) }
        else if let addRecipe { Button("Add Recipe", systemImage: "plus", action: addRecipe).accessibilityIdentifier("dish-add-recipe") }
    }
}

/// The Dish Detail overflow actions, in one place for every Dish surface.
struct DishActions: View {
    var editCook: () -> Void
    var rerank: () -> Void
    var shareWithSousChefs: (() -> Void)?
    var editDishText: () -> Void
    /// Only when the Dish has several cooks: separate cooks that are really different Dishes.
    var separateCooks: (() -> Void)? = nil
    /// Combine Dishes with this Dish kept (December 10, 2026).
    var combine: (() -> Void)? = nil
    var editCollections: (() -> Void)? = nil
    var delete: () -> Void
    /// The Dish's Recipe, when the owner can edit it: Edit Dish and Edit Recipe are offered together on either
    /// Dish page tab (owner steer, December 10, 2026).
    var editRecipe: (() -> Void)? = nil
    /// When the Dish has no Recipe yet: Add Recipe takes Edit Recipe's place.
    var addRecipe: (() -> Void)? = nil
    var body: some View {
        Menu {
            // Edit Dish opens the cook form (its *This Dish* section, then the shown cook).
            DishEditMenuItems(editDish: editCook, editRecipe: editRecipe, addRecipe: addRecipe)
            Button("Re-rank", systemImage: "arrow.triangle.2.circlepath", action: rerank).accessibilityIdentifier("detail-rerank")
            if let shareWithSousChefs { Button("Post to The Pass", systemImage: "person.2", action: shareWithSousChefs).accessibilityIdentifier("share-with-friends") }
            Button("Edit Private Notes", systemImage: "lock", action: editDishText).accessibilityIdentifier("dish-text-edit")
            if let editCollections { Button(DishVariationCopy.plural, systemImage: DishVariationCopy.symbol, action: editCollections).accessibilityIdentifier("dish-collections-edit") }
            if let combine { Button("Combine with Other Dishes", systemImage: "arrow.triangle.merge", action: combine).accessibilityIdentifier("dish-combine") }
            if let separateCooks { Button("Separate Cooks", systemImage: "square.split.2x1", action: separateCooks).accessibilityIdentifier("cook-separate") }
            Button("Delete Cook", systemImage: "trash", role: .destructive, action: delete)
        } label: { SGToolbarIcon(symbol: "ellipsis") }
            .sgUtilityTint()
            .accessibilityLabel("More cook actions").accessibilityIdentifier("cook-more-actions")
    }
}
