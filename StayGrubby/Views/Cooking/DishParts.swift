import SwiftUI
import SwiftData
import Supabase

// D2 Unified Dish Detail parts (FOOD_ARCHITECTURE §8). Each part owns one record and is
// shared by Dish Detail (from Grub Rank) and the Recipe reader (from Food Bible).

/// Dish name, the selected cook's name, its score and global rank. "Signature Dish" marks the #1 cook;
/// the old "From your Grub Rank" eyebrow and the cook count are gone (December 9, 2026): counts live once,
/// in `DishStatsRow`.
struct DishIdentityHeader: View {
    let attempt: CookingAttempt
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            if globalRank == 1 { SGEyebrow(text: "Signature Dish") }
            Text(attempt.dish?.name ?? "Dish").font(SGTheme.TypeRole.hero)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("dish-title")
            if let name = attempt.meaningfulVersionLabel {
                Text(name).font(SGTheme.TypeRole.body).foregroundStyle(.secondary).accessibilityIdentifier("detail-cook-name")
            }
            HStack(spacing: SGTheme.Space.small) {
                // This cook's own score: scores belong to ranked cooks, never to a Dish or Recipe.
                if let item = attempt.rankedItem { ScoreBadge(score: item.score).accessibilityElement(children: .combine).accessibilityIdentifier("dish-cook-score") }
                if let dishPosition { Text("#\(dishPosition) in Grub Rank").font(SGTheme.TypeRole.body).foregroundStyle(.secondary).fixedSize()
                    .accessibilityIdentifier("dish-position") }
            }
        }
    }
    /// The Dish's place in All Dishes (by its best cook), the same number Grub Rank shows (Nov 18, 2026).
    private var dishPosition: Int? {
        guard let dish = attempt.dish, let ordered = attempt.rankedItem?.list?.orderedItems else { return nil }
        let rank = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.id, $0) })
        func best(_ dish: Dish) -> Int? { dish.attempts.compactMap { rank[$0.rankedItemID] }.min() }
        guard let mine = best(dish), let all = attempt.modelContext.flatMap({ try? $0.fetch(FetchDescriptor<Dish>()) }) else { return nil }
        return all.filter { other in other.id != dish.id && (best(other).map { $0 < mine } ?? false) }.count + 1
    }
    private var globalRank: Int? {
        guard let item = attempt.rankedItem, let ordered = item.list?.orderedItems,
              let index = ordered.firstIndex(where: { $0.id == item.id }) else { return nil }
        return index + 1
    }
}

/// Your Cooks · Sous Remakes · Average Score: the Dish page's one stats area (December 9, 2026).
/// Counts and the average come from `DishStats` (the same eligible entries as Grub Rank); Sous Remakes
/// is the existing server count. Nothing here writes.
struct DishStatsRow: View {
    let dish: Dish
    @Environment(\.scoreUnlockState) private var scores
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var size
    /// Observed so the stats refresh when a cook is ranked, re-ranked or deleted.
    @Query private var attempts: [CookingAttempt]
    private var stats: DishStats {
        _ = attempts.count
        return DishStats.make(dish: dish, entries: ScoreUnlockPolicy.entries(in: context), scores: scores)
    }
    var body: some View {
        let stats = stats
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: SGTheme.Space.small))
                                              : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        layout {
            SGStatTile(value: "\(stats.cookCount)", title: stats.cookCount == 1 ? "Your Cook" : "Your Cooks",
                       accessibilityLabel: stats.cookCount == 1 ? "1 of your cooks" : "\(stats.cookCount) of your cooks")
                .accessibilityIdentifier("dish-stat-cooks")
            SousRemakesLabel(scope: .dish(dish.id), style: .stat)
            SGStatTile(value: stats.averageText(scores), title: "Average Score",
                       accessibilityLabel: stats.averageScore.flatMap(scores.scoreText).map { "Average score \($0)" }
                           ?? (scores.isUnlocked ? "Average score not available" : "Average score locked until \(ScoreUnlockPolicy.requiredRankedEntryCount) cooks are ranked"))
                .accessibilityIdentifier("dish-stat-average")
        }
        .padding(.vertical, SGTheme.Space.small)
        .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field, style: .continuous))
    }
}

/// A number over a quiet label: one statistic in a stats row (Dish page; Sous Remakes).
struct SGStatTile: View {
    let value: String
    let title: String
    var accessibilityLabel: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
            Text(value).font(SGTheme.TypeRole.title).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            Text(title).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading)
        .padding(.horizontal, SGTheme.Space.small)
        .accessibilityElement(children: .ignore).accessibilityLabel(accessibilityLabel ?? "\(value) \(title)")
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
                let tags = marks.tags(for: entry.attempt)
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

/// The Dish Detail overflow actions, in one place for every Dish surface.
struct DishActions: View {
    var editCook: () -> Void
    var rerank: () -> Void
    var shareWithSousChefs: (() -> Void)?
    var editDishText: () -> Void
    /// Only when the Dish has several cooks: separate cooks that are really different Dishes.
    var separateCooks: (() -> Void)? = nil
    var editCollections: (() -> Void)? = nil
    var delete: () -> Void
    var body: some View {
        Menu {
            Button("Edit Cook", systemImage: "pencil", action: editCook).accessibilityIdentifier("detail-edit-cook")
            Button("Re-rank", systemImage: "arrow.triangle.2.circlepath", action: rerank).accessibilityIdentifier("detail-rerank")
            if let shareWithSousChefs { Button("Post to The Pass", systemImage: "person.2", action: shareWithSousChefs).accessibilityIdentifier("share-with-friends") }
            Button("Edit Private Notes", systemImage: "lock", action: editDishText).accessibilityIdentifier("dish-text-edit")
            if let editCollections { Button(DishVariationCopy.plural, systemImage: DishVariationCopy.symbol, action: editCollections).accessibilityIdentifier("dish-collections-edit") }
            if let separateCooks { Button("Separate Cooks", systemImage: "square.split.2x1", action: separateCooks).accessibilityIdentifier("cook-separate") }
            Button("Delete Cook", systemImage: "trash", role: .destructive, action: delete)
        } label: { SGToolbarIcon(symbol: "ellipsis") }
            .sgUtilityTint()
            .accessibilityLabel("More cook actions").accessibilityIdentifier("cook-more-actions")
    }
}
