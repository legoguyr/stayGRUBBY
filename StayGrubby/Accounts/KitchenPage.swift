import SwiftUI

/// The one Kitchen page (owner decision, December 25, 2026: "We have one profile page only"). My Kitchen and
/// every other person's Kitchen are this layout; only the data and the actions differ.
struct KitchenPage<Identity: View, Content: View>: View {
    @ViewBuilder let identity: Identity
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                VStack(spacing: 0) { identity }.frame(maxWidth: .infinity)
                content
            }
            .frame(maxWidth: SGTheme.Size.contentMaximum)
            .padding(SGTheme.Space.medium).padding(.bottom, SGTheme.Space.large)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .accessibilityIdentifier("kitchen-scroll")
        .background(SGTheme.ColorToken.background)
    }
}

/// "11 Sous Chefs ›" under the name, on every Kitchen.
struct KitchenSousChefsLabel: View {
    let count: Int?
    var hasMore = false
    var body: some View {
        HStack(spacing: SGTheme.Space.xSmall) {
            if let count { Text("\(count)" + (hasMore ? "+" : "")).fontWeight(.semibold).monospacedDigit() }
            Text(count == 1 && !hasMore ? "Sous Chef" : "Sous Chefs")
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
        }.font(SGTheme.TypeRole.body).frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
    }
}

/// "11 Sous Chefs ›   28 Sous Remakes" under the name, on every Kitchen (owner request, January 1, 2027): the
/// people, then how often other people made their own version of this person's Dishes and Recipes.
/// Larger text stacks the two.
struct KitchenCounts<SousChefs: View>: View {
    /// nil while unknown: nothing is shown, never an estimate.
    let remakes: Int?
    @ViewBuilder let sousChefs: SousChefs
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        let layout = textSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: SGTheme.Space.large))
        layout {
            sousChefs
            if let remakes {
                HStack(spacing: SGTheme.Space.xSmall) {
                    Text(remakes, format: .number).fontWeight(.semibold).monospacedDigit()
                    Text(remakes == 1 ? "Sous Remake" : "Sous Remakes")
                }
                .font(SGTheme.TypeRole.body).frame(minHeight: SGTheme.Size.minimumTap)
                .accessibilityElement(children: .ignore).accessibilityLabel(SousRemakesLabel.text(remakes))
                .accessibilityHint("Times other people made their own version of these Dishes and Recipes")
                .accessibilityIdentifier("sous-remakes")
            }
        }
    }
}

/// One Dish or cook as a Kitchen shows it: from the local library (yours) or from a shared post (theirs).
struct KitchenFood: Identifiable {
    let id: UUID
    let title: String
    let rank: Int?
    let scoreText: String?
    /// Your own locked score shows the lock; a post shared without a score shows nothing.
    var showsLock = false
    let dateText: String
    let photo: SGCookPhotoSource
    let accessibilityLabel: String

    @MainActor init(_ food: ProfileSnapshot.Food) {
        id = food.id; title = food.title; rank = food.rank; scoreText = food.scoreText; showsLock = true
        dateText = food.attempt.cookedAt?.formatted(date: .abbreviated, time: .omitted) ?? "Date unknown"
        photo = .cook(food.attempt.primaryImage); accessibilityLabel = food.accessibilityLabel
    }
    /// `rank` is the place among the person's shared Signature Dishes, or the rank they chose to share with a cook.
    init(_ post: SocialPost, rank: Int?) {
        id = post.id; title = post.title; self.rank = rank; scoreText = post.scoreText
        dateText = post.date.formatted(date: .abbreviated, time: .omitted); photo = .shared(post.photoPath)
        accessibilityLabel = [rank.map { "Rank \($0)" }, post.title, post.cookName, post.scoreText.map { "score \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// Opens one food. Yours pushes the Dish through the tab's own navigation; theirs opens the shared post.
private struct KitchenFoodLink<Label: View>: View {
    let food: KitchenFood
    let open: ((UUID) -> Void)?
    @ViewBuilder let label: Label
    var body: some View {
        if let open { Button { open(food.id) } label: { label }.buttonStyle(.plain) }
        else { NavigationLink(value: food.id) { label }.buttonStyle(.plain) }
    }
}

/// Signature Dishes: up to three square photos with aligned scores.
struct KitchenSignatureRow: View {
    let foods: [KitchenFood]
    var open: ((UUID) -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var titleHeight: CGFloat = 0
    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: SGTheme.Space.small) { ForEach(foods) { food in tile(food).frame(width: 220) } }
                }.accessibilityIdentifier("signature-dishes-row")
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: SGTheme.Space.small, alignment: .topLeading), count: 3), alignment: .leading, spacing: SGTheme.Space.small) {
                    ForEach(foods) { food in tile(food) }
                }.accessibilityIdentifier("signature-dishes-row")
            }
        }.onPreferenceChange(SignatureTitleHeightKey.self) { titleHeight = $0 }
    }
    private func tile(_ food: KitchenFood) -> some View {
        KitchenFoodLink(food: food, open: open) { KitchenSignatureTile(food: food, titleHeight: titleHeight) }
            .accessibilityElement(children: .ignore).accessibilityLabel(food.accessibilityLabel)
            .accessibilityHint(open == nil ? "Opens Dish Details" : "Opens shared post details")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("profile-top-food-\(food.rank ?? 0)")
    }
}

private struct KitchenSignatureTile: View {
    let food: KitchenFood
    let titleHeight: CGFloat
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            SGCookPhoto(photo: food.photo, name: food.title, role: .tile)
                .overlay(alignment: .topLeading) {
                    if let rank = food.rank {
                        Text("#\(rank)").font(.subheadline.bold()).monospacedDigit()
                            .padding(SGTheme.Space.xSmall)
                            .foregroundStyle(SGTheme.ColorToken.primaryText)
                            .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.chip))
                            .padding(SGTheme.Space.xSmall)
                    }
                }.accessibilityHidden(true)
            Text(food.title).font(SGTheme.TypeRole.secondary.weight(.semibold))
                .lineLimit(textSize.isAccessibilitySize ? nil : 2).fixedSize(horizontal: false, vertical: true)
                .background { GeometryReader { geometry in Color.clear.preference(key: SignatureTitleHeightKey.self, value: geometry.size.height) } }
                .frame(height: titleHeight > 0 ? titleHeight : nil, alignment: .top)
            if food.scoreText != nil || food.showsLock { SGScore(text: food.scoreText, identifier: "profile-score-\(food.rank ?? 0)") }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

private struct SignatureTitleHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// One statistic tile. Yours open Grub Rank; someone else's are plain numbers.
struct KitchenStatistic: View {
    let count: Int
    let title: String
    let identifier: String
    var hint = ""
    var open: (() -> Void)? = nil
    var body: some View {
        Group {
            if let open { Button(action: open) { tile }.buttonStyle(.plain) }
            else { tile }
        }
        .foregroundStyle(SGTheme.ColorToken.primaryText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) \((count == 1 ? title.replacingOccurrences(of: "Dishes", with: "Dish").replacingOccurrences(of: "Cooks", with: "Cook") : title).lowercased())")
        .accessibilityHint(hint).accessibilityAddTraits(open == nil ? [] : .isButton)
        .accessibilityIdentifier(identifier)
    }
    private var tile: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
            Text(count, format: .number).font(SGTheme.TypeRole.title).monospacedDigit()
            Text(title).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading)
            .padding(SGTheme.Space.small)
            .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// Recent Cooks: the newest cooks, each opening its Dish (yours) or post (theirs).
struct KitchenRecentCooks: View {
    let foods: [KitchenFood]
    var open: ((UUID) -> Void)? = nil
    var body: some View {
        if !foods.isEmpty {
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                SGSectionHeader(title: "Recent Cooks")
                ForEach(foods) { food in
                    KitchenFoodLink(food: food, open: open) {
                        SGCookRow(photo: food.photo, title: food.title, detail: food.dateText, rank: food.rank,
                                  score: food.scoreText != nil || food.showsLock ? .gated(food.scoreText) : .hidden,
                                  scoreIdentifier: "profile-recent-score-\(food.id)")
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(food.accessibilityLabel)
                    .accessibilityHint(open == nil ? "Opens the Dish" : "Opens shared post details")
                    .accessibilityAddTraits(.isButton).accessibilityIdentifier("profile-recent-cook-\(food.id)")
                }
            }
        }
    }
}
