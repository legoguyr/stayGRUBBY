import SwiftUI

// Shared food-page parts (Unified Recipe, Dish, Cook & The Pass design, December 9, 2026). The Dish page,
// the Cook page and a post on The Pass are built from these, so a Dish reads the same wherever it opens:
// name and score first, one compact metadata line, an unboxed statistics line, and allergens last.

/// Dish name (with an optional eyebrow and the cook's name) beside its score mark. The score sits on the
/// right on every food page, as on The Pass.
struct FoodIdentityBlock<Score: View>: View {
    var eyebrow: String? = nil
    let title: String
    var subtitle: String? = nil
    var titleIdentifier = "dish-title"
    var subtitleIdentifier = "detail-cook-name"
    @ViewBuilder var score: Score
    var body: some View {
        HStack(alignment: .top, spacing: SGTheme.Space.small) {
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                if let eyebrow { SGEyebrow(text: eyebrow) }
                Text(title).font(SGTheme.TypeRole.page).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleIdentifier)
                if let subtitle {
                    Text(subtitle).font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(subtitleIdentifier)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            score
        }
    }
}

/// A score medallion with the rank under it ("#3 in Grub Rank", "#3 of 41"). `text` nil means locked.
struct FoodScoreMark: View {
    let text: String?
    var rank: String? = nil
    var rankIdentifier: String? = nil
    /// Spoken instead of the rank when it means something else ("Rank at sharing: #3 of 41").
    var rankLabel: String? = nil
    var body: some View {
        VStack(alignment: .trailing, spacing: SGTheme.Space.xSmall) {
            SGScore(text: text, role: .medallion)
            if let rank {
                Text(rank).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).monospacedDigit()
                    .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(rankLabel ?? rank).accessibilityIdentifier(rankIdentifier ?? "food-rank")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Main · Italian · Dec 9, 2026": the facts that used to be separate labelled rows, on one quiet line.
struct FoodMetaLine: View {
    let parts: [String]
    var identifier = "food-meta"
    var body: some View {
        let shown = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !shown.isEmpty {
            Text(shown.joined(separator: " · ")).font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(identifier)
        }
    }
}

/// One statistic: a number and its label ("4 Your Cooks"), with an optional shorter label ("Avg. Score" for
/// "Average Score") used only when the full labels don't fit on one line.
struct SGStat: Identifiable, Equatable {
    let value: String
    let label: String
    var shortLabel: String? = nil
    var accessibilityLabel: String? = nil
    var identifier: String
    var id: String { identifier }
}

/// Statistics as unboxed number + label pairs (December 10, 2026: never truncated). The first layout that fits
/// is used: one row with full labels, one row with short labels, two columns, then one per line, where a long
/// label wraps instead of being clipped. No cards, no shrinking text: the numbers carry the weight.
struct SGStatLine: View {
    let stats: [SGStat]
    var body: some View {
        // A real container, so hosts can attach `.task` even before any statistic is known.
        VStack(alignment: .leading, spacing: 0) {
            if !stats.isEmpty {
                ViewThatFits(in: .horizontal) {
                    row(short: false)
                    row(short: true)
                    columns
                    VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                        ForEach(stats) { SGStatItem(stat: $0, wraps: true) }
                    }
                }
            }
        }
    }
    private func row(short: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SGTheme.Space.large) {
            ForEach(stats) { SGStatItem(stat: $0, short: short).fixedSize() }
        }
    }
    private var columns: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: SGTheme.Space.large, verticalSpacing: SGTheme.Space.xSmall) {
            ForEach(Array(stride(from: 0, to: stats.count, by: 2)), id: \.self) { index in
                GridRow {
                    SGStatItem(stat: stats[index]).fixedSize()
                    if index + 1 < stats.count { SGStatItem(stat: stats[index + 1]).fixedSize() }
                }
            }
        }
    }
}

struct SGStatItem: View {
    let stat: SGStat
    var short = false
    /// Only in the one-per-line layout: a label longer than the screen wraps rather than being clipped.
    var wraps = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(stat.value).font(.headline.weight(.bold)).monospacedDigit()
            Text(short ? stat.shortLabel ?? stat.label : stat.label).font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                .fixedSize(horizontal: !wraps, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stat.accessibilityLabel ?? "\(stat.value) \(stat.label)")
        .accessibilityIdentifier(stat.identifier)
    }
}

/// The shared statistics line for a Dish, a Recipe and a post (December 10, 2026): the caller's local
/// statistics plus the server's Sous Remakes count for `remakes`, placed second ("2 Your Cooks · 3 Sous
/// Remakes · 8.7 Average Score"). The count is left out when it can't be read; it is never estimated.
struct FoodStatsLine: View {
    let stats: [SGStat]
    var remakes: SousRemakeScope? = nil
    /// Whether a known count of zero is shown (your own Dish or Recipe) or hidden (another person's post).
    var showsZeroRemakes = true
    @Environment(\.socialRequest) private var request
    @State private var count: Int?
    private var all: [SGStat] {
        guard let count, count > 0 || showsZeroRemakes else { return stats }
        var all = stats
        all.insert(SGStat(value: "\(count)", label: count == 1 ? "Sous Remake" : "Sous Remakes",
                          accessibilityLabel: SousRemakesLabel.text(count), identifier: "sous-remakes"), at: min(1, all.count))
        return all
    }
    var body: some View {
        SGStatLine(stats: all)
            .task(id: remakes) { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load(fresh: true) } }
    }
    private func load(fresh: Bool = false) async {
        guard let remakes else { count = nil; return }
        if fresh { SousRemakeCache.clear() }
        count = await SousRemakeCount.load(remakes, request: request)
    }
}

/// "Contains: Milk, Egg" — the allergens themselves, near the end of a page, without repeated explanation
/// (the food-safety note lives in the Community Guidelines, owner decision November 24, 2026).
struct ContainsLine: View {
    let label: String
    let items: [String]
    var identifier = "detail-contains"
    init(_ label: String = "Contains", items: [String], identifier: String = "detail-contains") {
        self.label = label; self.items = items; self.identifier = identifier
    }
    var body: some View {
        if !items.isEmpty {
            (Text("\(label) ").font(SGTheme.TypeRole.body.weight(.semibold)) + Text(items.joined(separator: ", ")).font(SGTheme.TypeRole.body))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("\(label): \(items.joined(separator: ", "))").accessibilityIdentifier(identifier)
        }
    }
}

/// A quiet private-note block ("Personal Notes · private").
struct FoodNote: View {
    let title: String
    let text: String
    var identifier: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
            Text(title.uppercased()).font(.caption2.bold()).tracking(0.8).foregroundStyle(.secondary)
            Text(text).font(SGTheme.TypeRole.reading).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier ?? "food-note")
        }.accessibilityElement(children: .combine)
    }
}
