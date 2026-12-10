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

/// Statistics as unboxed columns — the number over its label — sharing the line equally (final UI consolidation,
/// December 10, 2026; replaces one inline row whose labels ellipsized, "Remak…", on smaller iPhones). Labels
/// never truncate or shrink: a long label wraps inside its column, and accessibility text sizes stack the
/// statistics as full-width lines. No cards or callouts: the numbers carry the weight.
struct SGStatLine<Trailing: View>: View {
    let stats: [SGStat]
    /// A statistic loaded separately (Sous Remakes), placed after the others; it takes a column only once shown.
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: SGTheme.Space.xSmall))
                                              : AnyLayout(SGStatColumnsLayout(spacing: SGTheme.Space.medium))
        layout {
            ForEach(stats) { SGStatItem(stat: $0) }
            trailing
        }
    }
}
extension SGStatLine where Trailing == EmptyView {
    init(stats: [SGStat]) { self.init(stats: stats) { EmptyView() } }
}

/// Equal-width, leading-aligned columns for the statistics that are showing. A statistic with nothing to show
/// (an unread Sous Remakes count) measures zero and takes no column, so no gap is left for it.
struct SGStatColumnsLayout: Layout {
    var spacing: CGFloat
    /// The width of each column when `count` columns share `available` points.
    static func columnWidth(available: CGFloat, count: Int, spacing: CGFloat) -> CGFloat {
        guard count > 0 else { return 0 }
        return max(0, (available - spacing * CGFloat(count - 1)) / CGFloat(count))
    }
    /// Indices of the subviews that have something to show.
    private func visible(_ subviews: Subviews) -> [Int] {
        subviews.indices.filter { let ideal = subviews[$0].sizeThatFits(.unspecified); return ideal.width > 0 && ideal.height > 0 }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let shown = visible(subviews)
        guard !shown.isEmpty else { return .zero }
        guard let width = proposal.width, width.isFinite else {
            let ideal = shown.map { subviews[$0].sizeThatFits(.unspecified) }
            return CGSize(width: ideal.map(\.width).reduce(0, +) + spacing * CGFloat(shown.count - 1), height: ideal.map(\.height).max() ?? 0)
        }
        let column = Self.columnWidth(available: width, count: shown.count, spacing: spacing)
        let height = shown.map { subviews[$0].sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let shown = Set(visible(subviews))
        let column = Self.columnWidth(available: bounds.width, count: shown.count, spacing: spacing)
        var x = bounds.minX
        for index in subviews.indices {
            guard shown.contains(index) else {
                subviews[index].place(at: bounds.origin, proposal: .zero); continue
            }
            subviews[index].place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: column, height: nil))
            x += column + spacing
        }
    }
}

/// One statistic: the number over a short label in columns; number and label on one line when stacked at
/// accessibility text sizes. The label wraps rather than truncates.
struct SGStatItem: View {
    let stat: SGStat
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: SGTheme.Space.xSmall))
                                              : AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
        layout {
            Text(stat.value).font(SGTheme.TypeRole.dish).monospacedDigit().lineLimit(1)
            Text(stat.label).font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
