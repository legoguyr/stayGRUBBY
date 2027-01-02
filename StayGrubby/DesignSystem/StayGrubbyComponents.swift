import SwiftUI
import UIKit

struct DishPhoto: View {
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @Environment(\.sgReduceMotion) private var reduceMotion
    var media: CookingMedia?
    var prepared: PreparedCookingPhoto?
    var thumbnail = false
    var name = "Dish"
    @State private var loadedImage: UIImage?
    /// Which photo `loadedImage` is, so a changed photo never shows the previous one while it loads.
    @State private var loadedKey: String?
    @State private var fileRevision = 0

    private struct ImageRequest: Equatable {
        let mediaID: UUID?
        let filename: String?
        let thumbnail: Bool
        let preparedData: Data?
        let fileRevision: Int
    }

    private var request: ImageRequest {
        ImageRequest(mediaID: media?.id, filename: thumbnail ? media?.thumbnailFilename : media?.displayFilename,
                     thumbnail: thumbnail, preparedData: prepared.map { thumbnail ? $0.thumbnailData : $0.displayData }, fileRevision: fileRevision)
    }

    /// The photo's key in `LocalPhotoCache` (nil = no photo).
    private var cacheKey: String? {
        if let prepared { return LocalPhotoCache.key(prepared: prepared, thumbnail: thumbnail) }
        guard let media else { return nil }
        return LocalPhotoCache.key(root: mediaRoot, filename: thumbnail ? media.thumbnailFilename : media.displayFilename)
    }
    /// Already decoded: shown in the first frame, with no placeholder or fade.
    private var instant: UIImage? { cacheKey.flatMap { LocalPhotoCache.shared.image($0) } }

    var body: some View {
        let shown = instant ?? (loadedKey == cacheKey ? loadedImage : nil)
        GeometryReader { geometry in
            Group {
                if let shown {
                    Image(uiImage: shown).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                } else {
                    SGPhotoPlaceholder()
                }
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }
        .clipped()
        .animation(reduceMotion ? nil : SGTheme.Motion.quick, value: shown != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown == nil ? "No photo for \(name)" : "Photo of \(name)")
        .onReceive(NotificationCenter.default.publisher(for: .cookingPhotoFilesRestored)) { notification in
            if let root = notification.object as? URL, root == mediaRoot,
               notification.userInfo?["mediaID"] as? UUID == media?.id { fileRevision += 1 }
        }
        .task(id: request) {
            // Retain the decoded photo through query/filter re-renders. Only a changed photo source or
            // size reads the file, and the read and decode run off the main thread (LocalPhotoCache).
            guard let key = cacheKey else { loadedImage = nil; loadedKey = nil; return }
            if let hit = LocalPhotoCache.shared.image(key) { loadedImage = hit; loadedKey = key; return }
            let preparedData = request.preparedData
            let file = media.flatMap { LocalPhotoStore.fileURL(for: $0, thumbnail: thumbnail, rootURL: mediaRoot) }
            let image = await LocalPhotoCache.shared.load(key) {
                preparedData ?? file.flatMap { try? Data(contentsOf: $0, options: [.mappedIfSafe]) }
            }
            guard !Task.isCancelled else { return }
            loadedImage = image; loadedKey = key
        }
    }
}

/// Gated score for a local ranked item: applies the unlock policy, then `SGScore`.
struct ScoreBadge: View {
    let score: Double
    @Environment(\.scoreUnlockState) private var scores
    var body: some View {
        if let text = scores.scoreText(score) {
            SGScore(text: text).padding(SGTheme.Space.xSmall)
        } else { LockedScoreIndicator() }
    }
}

struct TagChip: View {
    let title: String
    var emphasis = false
    var body: some View {
        Text(title).font(SGTheme.TypeRole.secondary.weight(.medium))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, SGTheme.Space.small).padding(.vertical, SGTheme.Space.xSmall)
            .foregroundStyle(emphasis ? SGTheme.ColorToken.accent : SGTheme.ColorToken.primaryText)
            .background(emphasis ? SGTheme.ColorToken.selected : SGTheme.ColorToken.elevatedSurface, in: Capsule())
    }
}

/// The one Source line, on your Dish, a shared post and a Recipe. It opens what it names: the book's Recipes, the
/// web page or the Sous Chef's Kitchen.
struct SourceSummary: View {
    let source: FoodSource
    var identifier = "food-source"
    @State private var shownPerson: SocialPerson?
    init(source: FoodSource, identifier: String = "food-source") { self.source = source; self.identifier = identifier }
    init(source: DishSource) { self.init(source: FoodSource(source)) }
    private var label: String { [source.sentence, source.detail].compactMap { $0 }.joined(separator: ", ") }
    var body: some View {
        Group {
            switch source.target {
            case .book(let book): NavigationLink { SourceBookView(book: book) } label: { line }.accessibilityHint("Opens your Recipes from this book")
            case .web(let link): Link(destination: link) { line }.accessibilityHint("Opens the original")
            case .person(let person): Button { shownPerson = person } label: { line }.accessibilityHint("Opens their Kitchen")
            case nil: line.accessibilityElement(children: .ignore)
            }
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier(identifier).personSheet($shownPerson)
    }
    private var line: some View {
        HStack(spacing: SGTheme.Space.stack) {
            Image(systemName: source.choice.symbol).font(.system(size: 20)).foregroundStyle(SGTheme.ColorToken.accent)
                .frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                (Text(source.lead.map { $0 + " " } ?? "") + Text(source.name).fontWeight(.semibold)).font(SGTheme.TypeRole.reading)
                    .foregroundStyle(SGTheme.ColorToken.primaryText)
                if let detail = source.detail { Text(detail).font(SGTheme.TypeRole.body).foregroundStyle(.secondary) }
            }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if source.target != nil { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true) }
        }.frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
    }
}

struct RankedDishRow: View {
    let attempt: CookingAttempt
    let rank: Int
    @Environment(\.dynamicTypeSize) private var textSize

    private var identity: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
            if rank == 1 { SGEyebrow(text: "Signature Dish") }
            else if rank <= 3 { Text("Signature Dish").font(SGTheme.TypeRole.secondary).foregroundStyle(SGTheme.ColorToken.accent) }
            Text(attempt.dish?.name ?? attempt.displayName)
                .font(SGTheme.TypeRole.dish).lineLimit(textSize.isAccessibilitySize ? nil : 2)
            if let version = attempt.meaningfulVersionLabel { Text(version).font(SGTheme.TypeRole.body)
                .foregroundStyle(.secondary).lineLimit(textSize.isAccessibilitySize ? nil : 2) }
            Text([attempt.category.label, attempt.otherCookCountLabel].compactMap { $0 }.joined(separator: " · "))
                .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var photo: some View {
        DishPhoto(media: attempt.primaryImage, thumbnail: true, name: attempt.dish?.name ?? attempt.displayName)
            .sgPhotoFrame(.thumbnail)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            HStack(alignment: .center, spacing: SGTheme.Space.small) {
                Text(String(format: "%02d", rank)).font(SGTheme.TypeRole.rank).foregroundStyle(rank == 1 ? SGTheme.ColorToken.accent : .secondary)
                    .frame(minWidth: SGTheme.Size.rankWidth)
                photo
                if !textSize.isAccessibilitySize { identity }
                if let item = attempt.rankedItem { ScoreBadge(score: item.score) }
            }
            if textSize.isAccessibilitySize { identity }
        }
        .padding(.vertical, SGTheme.Space.small)
        .contentShape(Rectangle())
    }
}

/// Section title rule: headline weight, header trait, no container. An optional
/// trailing view holds one compact action (e.g. share, New Version).
struct SGSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        SGWrapStack(alignment: .firstTextBaseline) {
            Text(title).font(SGTheme.TypeRole.section).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
    }
}
extension SGSectionHeader where Trailing == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

/// Keep action symbols centered beside their title instead of using label baselines.
struct SGCenteredActionLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .headline) private var symbolSize: CGFloat = 20
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: SGTheme.Space.xSmall) {
            configuration.icon.frame(width: symbolSize, height: symbolSize, alignment: .center)
            configuration.title
        }
    }
}

/// A cook's hero photo with the shared fade (`SGHeroFade`); shorter when there is no photo.
struct SGHeroMedia: View {
    let media: CookingMedia?
    let name: String
    /// Dish page only: tap opens the full-screen viewer. Off inside rows and links, which own their tap.
    var opensViewer = false
    var body: some View {
        if opensViewer, let media {
            hero.sgOpensPhotoViewer({ (media.attempt?.orderedImages ?? [media]).map { SGPhotoViewerItem.local($0, label: name) } },
                                    start: media.id.uuidString)
        } else { hero }
    }
    private var hero: some View {
        DishPhoto(media: media, name: name)
            .frame(maxWidth: .infinity)
            .frame(height: media == nil ? SGTheme.Size.placeholderHeight : SGTheme.Size.heroHeight)
            .clipShape(RoundedRectangle(cornerRadius: SGPhotoRole.hero.cornerRadius, style: .continuous))
            .overlay { if media != nil { SGHeroFade() } }
            .accessibilityIdentifier(media == nil ? "hero-placeholder" : "hero-photo")
    }
}

/// The one StayGrubby search field for library screens (Grub Rank, Food Bible, New Version
/// Dish choice): magnifier, plain field, clear button, search return key. Pickers and people
/// lists inside navigation use native `.searchable` instead.
struct SGSearchField: View {
    let placeholder: String
    @Binding var text: String
    let identifier: String
    var clearIdentifier: String? = nil
    var accessibilityLabel: String? = nil
    /// Focus when shown (e.g. after tapping a search button).
    var autoFocus = false
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: SGTheme.Space.small) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .font(SGTheme.TypeRole.body)
                .focused($focused).submitLabel(.search).onSubmit { focused = false }
                .autocorrectionDisabled()
                .accessibilityLabel(accessibilityLabel ?? placeholder)
                .accessibilityIdentifier(identifier)
            // The same X control as active filters (`SGIconButton`): appears while text exists,
            // clears on tap, disappears when empty. Borderless so it never competes with the field.
            if !text.isEmpty {
                SGIconButton(title: "Clear search", symbol: "xmark") { text = "" }
                    .buttonStyle(.borderless).contentShape(Rectangle())
                    .accessibilityIdentifier(clearIdentifier ?? "\(identifier)-clear")
            }
        }
        .padding(.leading, SGTheme.Space.small)
        .frame(minHeight: SGTheme.Size.minimumTap)
        .background(SGTheme.ColorToken.elevatedSurface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field))
        .onAppear { if autoFocus { focused = true } }
    }
}

struct SignatureRankHero: View {
    let attempt: CookingAttempt
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
            SGHeroMedia(media: attempt.primaryImage, name: attempt.dish?.name ?? attempt.displayName)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    SGEyebrow(text: "01 · Signature Dish")
                    Text(attempt.dish?.name ?? attempt.displayName).font(SGTheme.TypeRole.title).fixedSize(horizontal: false, vertical: true)
                    if let version = attempt.meaningfulVersionLabel { Text(version).font(SGTheme.TypeRole.body).foregroundStyle(.secondary) }
                    if let count = attempt.otherCookCountLabel { Text(count).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
                }
                Spacer(minLength: SGTheme.Space.small)
                if let item = attempt.rankedItem { ScoreBadge(score: item.score) }
            }
        }.padding(.vertical, SGTheme.Space.medium).contentShape(Rectangle())
    }
}

/// The one StayGrubby toast: a short line at the bottom of the screen with an optional action
/// (Combine Dishes Undo; The Pass "Dish posted" / "Not posted · Retry"). No card, no modal.
/// VoiceOver announces the text when the toast appears; the action keeps a 44 pt target.
struct SGToast: View {
    let text: String
    var systemImage: String? = nil
    var actionTitle: String? = nil
    var actionIdentifier = "toast-action"
    var busy = false
    var identifier = "sg-toast"
    var action: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: SGTheme.Space.small) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(SGTheme.ColorToken.accent).accessibilityHidden(true)
            }
            Text(text).font(SGTheme.TypeRole.body).foregroundStyle(SGTheme.ColorToken.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(action: action) {
                    if busy { ProgressView() } else { Text(actionTitle).font(SGTheme.TypeRole.headline) }
                }
                .foregroundStyle(SGTheme.ColorToken.accent).disabled(busy)
                .frame(minWidth: SGTheme.Size.minimumTap, minHeight: SGTheme.Size.minimumTap)
                .accessibilityIdentifier(actionIdentifier)
            }
        }
        .frame(minHeight: SGTheme.Size.minimumTap)
        .padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.xSmall)
        .background(SGTheme.ColorToken.elevatedSurface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: SGTheme.Radius.card).stroke(SGTheme.ColorToken.border))
        .shadow(color: SGTheme.ColorToken.shadow, radius: 8, y: 2)
        .frame(maxWidth: SGTheme.Size.contentMaximum)
        .padding(.horizontal, SGTheme.Space.medium).padding(.bottom, SGTheme.Space.small)
        .accessibilityElement(children: .contain).accessibilityIdentifier(identifier)
        .onAppear { AccessibilityNotification.Announcement(text).post() }
    }
}
