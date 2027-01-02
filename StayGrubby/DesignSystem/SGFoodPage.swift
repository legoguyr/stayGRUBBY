import SwiftUI

// One Dish page, one cook row, one Source block (owner request, December 26, 2026: "Lego system"). Your own
// Dish, a post on The Pass, Make My Version and a tagged cook are the same page in the same order: photo,
// who made it (someone else's cook), name with score, facts, description, statistics, actions, Source, then
// the other cooks. Each host supplies only its data and actions. Presentation only: no score policy here.

extension View {
    /// The one food-page column: width, side margins and bottom room for Dish, post and Recipe pages.
    func foodPageColumn() -> some View {
        frame(maxWidth: SGTheme.Size.contentMaximum, alignment: .leading)
            .padding(.horizontal, SGTheme.Space.medium).padding(.bottom, SGTheme.Space.xLarge)
            .frame(maxWidth: .infinity)
    }
}

/// The food page itself, for hosts without a pinned header (the Dish page keeps its own pinned slider).
struct FoodPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: SGTheme.Space.large) { content }.padding(.top, SGTheme.Space.small).foodPageColumn() }
            .background(SGTheme.ColorToken.background)
    }
}

/// The page's top photo: one frame and fade, and tapping it always opens the zoomable viewer.
struct FoodHero: View {
    enum Photo {
        case cook(CookingMedia?)
        case post(path: String)
        case recipe(RecipePhoto)
    }
    let photo: Photo
    let name: String
    var identifier = "post-hero-photo"
    var body: some View {
        switch photo {
        case .cook(let media): SGHeroMedia(media: media, name: name, opensViewer: true)
        case .post(let path):
            SocialPhoto(path: path).sgPhotoFrame(.hero)
                .sgOpensPhotoViewer { [.post(path, label: name)] }.accessibilityIdentifier(identifier)
        case .recipe(let photo): photo.openingViewer().sgPhotoFrame(.hero).accessibilityIdentifier(identifier)
        }
    }
}

/// Everything under the name, in one order: facts, diet tags, description, statistics, actions.
struct FoodSummary<Stats: View, Actions: View>: View {
    var facts: [String] = []
    var tags: [String] = []
    var story: String? = nil
    var factsIdentifier = "food-meta"
    var storyIdentifier = "food-story"
    @ViewBuilder var stats: Stats
    @ViewBuilder var actions: Actions
    @ScaledMetric(relativeTo: .caption) private var tagColumnWidth = SGTheme.Size.tagColumnWidth
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
            FoodMetaLine(parts: facts, identifier: factsIdentifier)
            if !tags.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: SGTheme.Space.xSmall) { ForEach(tags, id: \.self) { TagChip(title: $0) } }
                        .fixedSize(horizontal: true, vertical: false)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tagColumnWidth), alignment: .leading)], alignment: .leading, spacing: SGTheme.Space.xSmall) {
                        ForEach(tags, id: \.self) { TagChip(title: $0) }
                    }
                }
            }
            if let story { FoodStory(text: story, identifier: storyIdentifier) }
            stats
            actions
        }
    }
}

/// A Dish's description on a page; nothing when it is blank.
struct FoodStory: View {
    let text: String
    var identifier = "food-story"
    var body: some View {
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(text).font(SGTheme.TypeRole.reading).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
        }
    }
}

/// Where a Dish, a shared post or a Recipe came from, as one line for `SourceSummary`: "From **Zahav**", with
/// "Author · page 112" under it. An outside source is never the remake credit and never counts as one.
struct FoodSource {
    enum Target { case web(URL), book(SourceBook), person(SocialPerson) }
    let choice: SourceChoice
    /// "From", "Adapted from", "Inspired by", or nothing.
    var lead: String? = nil
    var name: String
    var detail: String? = nil
    var target: Target? = nil
    var sentence: String { [lead, name].compactMap { $0 }.joined(separator: " ") }

    init(_ source: DishSource) { self.init(DishSourceDraft(source: source), subject: "Dish") }
    /// A post carries only the attribution its creator shared.
    init?(_ source: SharedCookingMetadata.Attribution?) {
        guard let source, [source.name, source.author, source.recipe, source.page].contains(where: { CookingDraft.optional($0 ?? "") != nil }) else { return nil }
        var draft = DishSourceDraft(type: DishSourceType(rawValue: source.type) ?? .other)
        let name = source.name ?? "", recipe = source.recipe ?? ""
        switch draft.type {
        case .original: return nil
        case .cookbook: draft.cookbookTitle = name; draft.cookbookAuthors = source.author ?? ""; draft.cookbookPage = source.page ?? ""; draft.cookbookRecipeName = recipe
        case .restaurant: draft.restaurantName = name; draft.restaurantDishName = recipe
        case .onlineRecipe: draft.onlineWebsite = name; draft.onlineRecipeName = recipe
        case .socialMedia: draft.socialCreator = name; draft.socialDishName = recipe
        case .friendFamily: break // Someone's family name is theirs.
        case .other: draft.otherName = name
        }
        self.init(draft, subject: "Dish")
    }
    /// "My own Recipe" is only said to the person it belongs to.
    init?(_ content: RecipeContent, isMine: Bool) {
        guard let source = RecipeSource.draft(content), isMine || source.type != .original else { return nil }
        self.init(source, subject: "Recipe")
    }
    private init(_ source: DishSourceDraft, subject: String) {
        func text(_ value: String) -> String? { CookingDraft.optional(value) }
        func joined(_ values: String?...) -> String? { let values = values.compactMap { $0 }; return values.isEmpty ? nil : values.joined(separator: " · ") }
        choice = source.choice; lead = source.changed ? "Adapted from" : "From"
        switch source.choice {
        case .myOwn: lead = nil; name = "My own \(subject)"
        case .cookbook:
            name = text(source.cookbookTitle) ?? "a cookbook"
            detail = joined(text(source.cookbookAuthors), text(source.cookbookPage).map { "page \($0)" }, text(source.cookbookRecipeName))
            target = SourceBook(title: source.cookbookTitle, author: source.cookbookAuthors).map(Target.book)
        case .online:
            let social = source.type == .socialMedia, link = social ? source.socialURL : source.onlineURL
            name = text(social ? source.socialCreator : source.onlineWebsite) ?? RecipeSource.host(link) ?? "an online Recipe"
            detail = joined(text(social ? source.socialDishName : source.onlineRecipeName), social ? text(source.socialPlatform) : nil)
            target = RecipeSource.secureLink(link).flatMap(URL.init(string:)).map(Target.web)
        case .restaurant:
            lead = "Inspired by"; name = text(source.restaurantName) ?? "a restaurant"
            detail = joined(text(source.restaurantDishName), text(source.restaurantLocation))
        case .friendFamily:
            if let person = text(source.friendName) { name = person } else { lead = nil; name = "A family Recipe" }
            detail = text(source.friendNote)
        case .sousChef:
            name = source.person?.handle ?? "a Sous Chef"; target = source.person.map(Target.person)
        case .other:
            if let other = text(source.otherName) { name = other } else { lead = nil; name = "Another source" }
            detail = text(source.otherDetails)
        }
    }
}

enum SGCookPhotoSource { case cook(CookingMedia?), shared(String?) }
enum SGCookRowScore {
    /// Nothing to show (a post shared without a score in a Kitchen).
    case hidden
    /// Already gated text; nil shows the lock.
    case gated(String?)
}

/// One cook as a row, everywhere cooks are listed: photo, name, date and tags, rank, score, then the host's
/// control (a chevron, a checkmark or a switch). Large text moves the words under the photo.
struct SGCookRow<Accessory: View>: View {
    /// Nil leaves the photo column out.
    let photo: SGCookPhotoSource?
    /// Nil when the cook has no name of its own and the page already names the Dish.
    let title: String?
    var detail: String? = nil
    var tags: [String] = []
    var rank: Int? = nil
    var score: SGCookRowScore = .hidden
    var scoreIdentifier: String? = nil
    @ViewBuilder var accessory: Accessory
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            HStack(spacing: SGTheme.Space.small) {
                if let photo { SGCookPhoto(photo: photo, name: title ?? "Dish", role: .compactThumbnail) }
                if !textSize.isAccessibilitySize { words }
                Spacer(minLength: 0)
                if let rank { Text("#\(rank)").font(SGTheme.TypeRole.secondary).monospacedDigit().foregroundStyle(.secondary) }
                if case .gated(let text) = score { SGScore(text: text, identifier: scoreIdentifier) }
                accessory
            }
            if textSize.isAccessibilitySize { words }
        }
        .frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
            if let title {
                Text(title).font(SGTheme.TypeRole.headline).foregroundStyle(SGTheme.ColorToken.primaryText)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
            }
            if let detail, !detail.isEmpty {
                Text(detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            }
            CookTags(tags: tags)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension SGCookRow where Accessory == SGRowMark {
    init(photo: SGCookPhotoSource?, title: String?, detail: String? = nil, tags: [String] = [], rank: Int? = nil,
         score: SGCookRowScore = .hidden, scoreIdentifier: String? = nil, mark: SGRowMark.Kind = .opens) {
        self.init(photo: photo, title: title, detail: detail, tags: tags, rank: rank, score: score, scoreIdentifier: scoreIdentifier) { SGRowMark(kind: mark) }
    }
}

/// The trailing mark of a row: it opens something, it is the current one, or it can be picked.
struct SGRowMark: View {
    enum Kind { case opens, current, picked(Bool) }
    var kind: Kind = .opens
    var body: some View {
        switch kind {
        case .opens: Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
        case .current: Image(systemName: "checkmark.circle.fill").foregroundStyle(SGTheme.ColorToken.accent).accessibilityHidden(true)
        case .picked(let on):
            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                .foregroundStyle(on ? SGTheme.ColorToken.accent : .secondary).accessibilityHidden(true)
        }
    }
}

/// A cook's photo from this library or from a shared post, in any frame.
struct SGCookPhoto: View {
    let photo: SGCookPhotoSource
    let name: String
    let role: SGPhotoRole
    var body: some View {
        switch photo {
        case .cook(let media): DishPhoto(media: media, thumbnail: role.usesThumbnailRendition, name: name).sgPhotoFrame(role)
        case .shared(let path): SocialPhoto(path: path).sgPhotoFrame(role)
        }
    }
}
