import SwiftUI
import SwiftData

/// Rank It from a tag (owner request, December 23, 2026): one tap on a "tagged you" Ticket, on the post it
/// opens, or on the Cooked Together page goes straight to the ranking form with everything the tagger shared
/// already filled in: photo, title, cook name, description, date, details, source and Recipe. All of it stays
/// editable. Private Notes are never sent and always start empty.
nonisolated enum TaggedCook: Hashable, Sendable {
    case cook(eventID: UUID)
    /// A Recipe tag. `reservation` is the Ticket's own id, so tapping twice never starts two cooks.
    case recipe(id: UUID, reservation: UUID)
    /// Make My Version of someone's post: straight to the form, with the credit recorded (owner request,
    /// December 29, 2026). Only the post's shared details fill in, never its photo, description or score.
    case remake(postID: UUID)
}

/// The tag behind a post opened from its Ticket.
nonisolated struct PostTag: Hashable, Sendable {
    let eventID: UUID
    var canRank: Bool
}

/// The filled-in form for one tagged cook.
struct TaggedPrefill: Identifiable {
    var id: UUID { claim.id }
    let claim: SocialCookingClaim
    let draft: CookingDraft
    let list: RankingList
    let creatorName: String
    /// The tagger's Recipe, ready to save as the ranker's own copy. Nil when the cook has none.
    let recipe: RecipeContent?
    var sourceRecipeID: UUID? = nil
    /// The cook had a photo, but it couldn't be loaded: the form still opens and says so.
    let photoUnavailable: Bool

    /// The tagger keeps the credit: a copy names the Recipe's original creator, or the tagger when it has none.
    /// The Recipe's own photo belongs to its creator and isn't copied.
    static func copy(of recipe: RecipeContent, creatorName: String) -> RecipeContent {
        var value = recipe
        value.photoID = nil
        if value.originalCreator?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false { value.originalCreator = creatorName }
        return value
    }
    /// A tag from an older build carries no details; its post still shows a cook name and description.
    static func draft(claim: SocialCookingClaim, post: SocialPost?) -> CookingDraft {
        var value = claim.draft()
        if claim.details == nil, let post {
            value.versionTitle = post.cookName ?? ""
            value.publicDescription = post.postDescription ?? ""
        }
        value.privateNotes = ""
        return value
    }
}

@MainActor @Observable final class TaggedRankingModel {
    enum Presentation: Identifiable {
        case rank(TaggedPrefill), remake(SocialCookingClaim, RankingList), saved(CookingAttempt)
        var id: UUID { switch self { case .rank(let prefill): prefill.id; case .remake(let claim, _): claim.id; case .saved(let cook): cook.id } }
    }
    var presentation: Presentation?
    var message: String?
    private(set) var messageTitle = "Rank It"
    private(set) var working: TaggedCook?
    /// The ranked item of the last tag opened, so a page can tell whether it has been ranked since.
    private(set) var lastItemID: UUID?

    func rank(_ tag: TaggedCook, creator: SocialPerson, context: ModelContext, request: SocialRequest?,
              media: SocialMediaRequest?, sharedCooking: SharedCookingCoordinator?) async {
        guard let request, working == nil else { return }
        working = tag; message = nil
        messageTitle = if case .remake = tag { "Make My Version" } else { "Rank It" }
        defer { working = nil }
        do {
            let claim = switch tag {
            case .cook(let eventID): try JSONDecoder().decode(SocialCookingClaim.self, from: await request("social_cooking", "claim", .init(eventID: eventID)))
            case .recipe(let id, let reservation): try await RecipeService.begin(id: id, reservation: reservation, request: request)
            case .remake(let postID): try JSONDecoder().decode(SocialCookingClaim.self, from: await request("social_cooking", "recreate", .init(postID: postID)))
            }
            try Task.checkCancellation(); lastItemID = claim.itemID
            let saved = try context.fetch(FetchDescriptor<CookingAttempt>()).first { $0.rankedItemID == claim.itemID }
            if let saved {
                if !claim.completed {
                    try sharedCooking?.record(itemID: claim.itemID, participants: [], originID: claim.kind == "recipe" ? nil : claim.id, recipeOriginID: claim.recipeOriginID)
                    sharedCooking?.retry()
                }
                presentation = .saved(saved); return
            }
            if claim.completed { message = "You already ranked this. It appears once your account finishes restoring."; return }
            if case .remake = tag { presentation = .remake(claim, try CookingStore.globalRanking(context: context)); return }
            // The photo and post only fill in the form; ranking never waits on them succeeding.
            let post = await Self.post(claim.postID, request: request)
            let photo = await Self.photo(claim: claim, post: post, request: request, media: media)
            try Task.checkCancellation()
            let source: UUID? = if case .recipe(let id, _) = tag { id } else { claim.recipeID }
            var draft = TaggedPrefill.draft(claim: claim, post: post)
            draft.pendingPhoto = photo.prepared
            presentation = .rank(.init(claim: claim, draft: draft, list: try CookingStore.globalRanking(context: context),
                                       creatorName: creator.displayName,
                                       recipe: claim.recipeSnapshot.map { TaggedPrefill.copy(of: $0, creatorName: creator.displayName) },
                                       sourceRecipeID: source,
                                       photoUnavailable: photo.expected && photo.prepared == nil))
        } catch is CancellationError {} catch {
            message = "Couldn’t open this cook. It may have been removed, or the connection was interrupted."
        }
    }
    private static func post(_ id: UUID?, request: SocialRequest) async -> SocialPost? {
        guard let id, let data = try? await request("social_feed", "post", .init(postID: id)) else { return nil }
        return try? JSONDecoder().decode(SocialPostsPage.self, from: data).posts.first
    }
    /// The posted photo of the cook, or the Recipe's own photo when there is no posted one.
    private static func photo(claim: SocialCookingClaim, post: SocialPost?, request: SocialRequest, media: SocialMediaRequest?) async -> (prepared: PreparedCookingPhoto?, expected: Bool) {
        guard post?.photoPath != nil || claim.recipeSnapshot?.photoID != nil else { return (nil, false) }
        guard let media else { return (nil, true) }
        var bytes: Data?
        if let path = post?.photoPath { bytes = try? await media(.download(path: path)) }
        else if let id = claim.recipeSnapshot?.photoID { bytes = try? await RecipePhotoService.download(id, request: request, media: media) }
        guard let bytes else { return (nil, true) }
        // Decoding and re-encoding stay off the main thread.
        return (try? await Task.detached(priority: .userInitiated) { try LocalPhotoStore.prepare(data: bytes) }.value, true)
    }
}

/// The one Rank It button, on the Ticket, the post and the Cooked Together page.
struct RankItButton: View {
    let tag: TaggedCook
    let creator: SocialPerson
    let model: TaggedRankingModel
    var title = "Rank It"
    var compact = false
    @Environment(\.modelContext) private var context
    @Environment(\.socialRequest) private var request
    @Environment(\.socialMedia) private var media
    @Environment(\.sharedCooking) private var sharedCooking
    var body: some View {
        Button {
            Task { await model.rank(tag, creator: creator, context: context, request: request, media: media, sharedCooking: sharedCooking) }
        } label: {
            HStack(spacing: SGTheme.Space.small) {
                if model.working == tag { ProgressView().tint(SGTheme.ColorToken.onAccent) } else { Image(systemName: "list.number") }
                Text(title)
            }.padding(.horizontal, compact ? SGTheme.Space.small : 0).frame(maxWidth: compact ? nil : .infinity)
        }
        .buttonStyle(SGButtonStyle(prominent: true, compact: compact, prominentColor: SGTheme.ColorToken.buttonAccent))
        .disabled(model.working != nil)
        .accessibilityLabel(model.working == tag ? "Opening" : title)
        .accessibilityHint("Opens ranking with \(creator.displayName)’s photo, details and Recipe filled in")
    }
}

private struct TaggedRankingPresentation: ViewModifier {
    @Bindable var model: TaggedRankingModel
    let finished: () -> Void
    func body(content: Content) -> some View {
        content
            .sheet(item: $model.presentation, onDismiss: finished) { presentation in
                switch presentation {
                case .rank(let prefill): AddCookingView(list: prefill.list, origin: prefill.claim, tagged: prefill)
                case .remake(let claim, let list): AddCookingView(list: list, origin: claim)
                case .saved(let cook):
                    NavigationStack {
                        AttemptDetailView(attempt: cook)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { model.presentation = nil } } }
                    }
                }
            }
            .alert(model.messageTitle, isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(model.message ?? "") }
    }
}
extension View {
    func taggedRanking(_ model: TaggedRankingModel, finished: @escaping () -> Void) -> some View {
        modifier(TaggedRankingPresentation(model: model, finished: finished))
    }
}

/// Ranking form section: the Recipe that came with the tag. It becomes the ranker's own copy on their Dish,
/// with the credit kept. It is shared like their other Recipes, so their post offers View Recipe (owner
/// request, December 29, 2026), and can be edited there like any Recipe.
struct TaggedRecipeField: View {
    let recipe: RecipeContent
    @Binding var included: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            NavigationLink {
                FoodPage { RecipeCopyPage(content: recipe) }.navigationTitle("Recipe").navigationBarTitleDisplayMode(.inline)
            } label: {
                SocialPostLinkLabel(title: recipe.title.isEmpty ? "View Recipe" : recipe.title,
                                    subtitle: recipe.originalCreator.map { "By \($0)" } ?? "View Recipe", symbol: "book.closed")
            }.buttonStyle(.plain).accessibilityIdentifier("tagged-recipe")
            Toggle("Add this Recipe to my Dish", isOn: $included).frame(minHeight: SGTheme.Size.minimumTap)
                .accessibilityIdentifier("tagged-recipe-include")
            Text("You get your own copy, with the creator’s credit. It’s shared like your other Recipes, so your post can show View Recipe. Change that anytime in Edit Recipe.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
        }
    }
}
