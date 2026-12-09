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
    var body: some View {
        VStack(alignment: .trailing, spacing: SGTheme.Space.xSmall) {
            SGScore(text: text, role: .medallion)
            if let rank {
                Text(rank).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).monospacedDigit()
                    .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(rankIdentifier ?? "food-rank")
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

/// One statistic: a number and a short label ("4 Your Cooks").
struct SGStat: Identifiable {
    let value: String
    let label: String
    var accessibilityLabel: String? = nil
    var identifier: String
    var id: String { identifier }
}

/// Statistics as one unboxed line of number + label pairs, wrapping to a column at large text sizes.
/// No cards or callouts: the numbers carry the weight.
struct SGStatLine<Trailing: View>: View {
    let stats: [SGStat]
    /// A statistic loaded separately (Sous Remakes), placed after the others.
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: SGTheme.Space.xSmall))
                                              : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: SGTheme.Space.large))
        layout {
            ForEach(stats) { SGStatItem(stat: $0) }
            trailing
        }
    }
}
extension SGStatLine where Trailing == EmptyView {
    init(stats: [SGStat]) { self.init(stats: stats) { EmptyView() } }
}

struct SGStatItem: View {
    let stat: SGStat
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(stat.value).font(.headline.weight(.bold)).monospacedDigit()
            Text(stat.label).font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
        }
        .lineLimit(1).minimumScaleFactor(0.85)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stat.accessibilityLabel ?? "\(stat.value) \(stat.label)")
        .accessibilityIdentifier(stat.identifier)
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
