import SwiftUI
import SwiftData
import Supabase

struct SocialShareAction: View {
    let attempt: CookingAttempt
    @Environment(\.socialRequest) private var request
    @State private var showing = false
    var body: some View {
        if request != nil {
            Button { showing = true } label: { Label("Post to The Pass", systemImage: "person.2").frame(maxWidth: .infinity) }
                .buttonStyle(SGButtonStyle()).accessibilityIdentifier("share-with-friends")
                .accessibilityHint("Review and explicitly publish a separate friends-only cooking post.")
                .sheet(isPresented: $showing) { SocialPostComposer(attempt: attempt, close: { showing = false }) }
        }
    }
}
struct SocialPostComposer: View {
    let attempt: CookingAttempt
    let close: () -> Void
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @Environment(\.socialRequest) private var request
    @Environment(\.socialMedia) private var media
    @Environment(\.socialPublication) private var publication
    @Query private var bindings: [SyncStoreBinding]
    @State private var lookupGeneration = 0
    @State private var alreadyShared = false
    @State private var checkingPost = true
    @State private var publicationError: String?
    @State private var identity: SocialIdentity?
    @State private var editingIdentity = false
    @State private var includePhoto = false
    @State private var postDescription = ""
    @State private var descriptionInitialized = false
    /// The text the composer opened with: this cook's own description, or (legacy cook) its fallback.
    @State private var initialDescription = ""
    /// Post was tapped after a description change: wait for this cook to sync, then publish.
    @State private var publishWhenSynced = false
    @State private var attachment = RecipeAttachmentModel()
    @Environment(\.accountContentCache) private var cache
    @Environment(\.modelContext) private var context
    private var sharedRecipe: Recipe? { attachment.selection }
    @State private var addingRecipe = false
    @State private var postID = UUID()
    @State private var originalPostID: UUID?
    @State private var savedPost: SocialPost?
    @State private var busy = false
    @State private var failed = false
    @State private var attemptedShare = false
    @State private var didPublish = false
    private var model: ShareCardModel { .make(for: attempt) }
    private var preservedExistingDescription: Bool {
        didPublish && (savedPost?.postDescription ?? "") != postDescription.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r"))
    }
    private var preservedExistingRecipe: Bool {
        guard didPublish, let sharedRecipe else { return false }
        return savedPost?.recipeID != sharedRecipe.id || savedPost?.recipeRevision != sharedRecipe.revision
    }
    private var revision: Int? {
        CookPublicationReadiness.revision(for: attempt, binding: bindings.first)
    }
    private var cookAccepted: Bool {
        CookPublicationReadiness.revision(for: attempt, binding: bindings.first, requireCurrent: false) != nil
    }
    private var photo: Data? {
        attempt.primaryImage.flatMap { LocalPhotoStore.data(for: $0, thumbnail: false, rootURL: mediaRoot) }
    }
    private var lookup: String {
        "\(attempt.id):\(cookAccepted):\(lookupGeneration):\(publication?.status(attempt.rankedItemID) == .shared)"
    }
    // Audience copy follows the account's Public / Sous Chefs only setting (wording only; who can see posts is server-enforced).
    private var sharesPublicly: Bool { identity?.isPublic ?? true }
    private var audienceLine: String {
        sharesPublicly
            ? "Your Sous Chefs see posts on The Pass. Your sharing is Public, so anyone with a link can see them too. Your other cooks stay private."
            : "Only your Sous Chefs see posts. Your other cooks stay private."
    }
    private var postedAudienceLine: String {
        sharesPublicly
            ? "Your Sous Chefs see this post on The Pass, and anyone with the link can open it. Your private cook and ranking are unchanged."
            : "Your Sous Chefs can see this post. Your private cook and ranking are unchanged."
    }
    private func postingAsLine(_ identity: SocialIdentity) -> String {
        identity.isPublic
            ? "Posting as \(identity.handle). Anyone with the link can open the post; it shows on The Pass once you have Sous Chefs."
            : "Posting as \(identity.handle). Until you have Sous Chefs, only you can see the post."
    }
    var body: some View {
        NavigationStack {
            SGEditorialList {
                if didPublish {
                    Section {
                        Label(alreadyShared ? "Already on The Pass" : "Posted to The Pass", systemImage: "checkmark.circle.fill").accessibilityIdentifier("social-share-success")
                        Text(postedAudienceLine)
                        if preservedExistingDescription {
                            Text("This cook was already shared. Its description was kept. To change it, use Edit Post in the post’s menu in My Kitchen.").accessibilityIdentifier("social-existing-description-preserved")
                        }
                        if preservedExistingRecipe {
                            Text("This cook was already shared. Its Recipe attachment was kept. Use Recipe Sharing in the post’s menu to change it.").accessibilityIdentifier("social-existing-recipe-preserved")
                        }
                        // A Recipe linked after posting can join the same post (no duplicate post).
                        if let savedPost, savedPost.recipeAttachmentPresent != true, savedPost.recipeID == nil {
                            Button("Add Recipe to This Post", systemImage: "book.closed") { addingRecipe = true }
                                .accessibilityIdentifier("social-add-recipe-to-post")
                        }
                        if let savedPost {
                            NavigationLink("View Post") { SocialPostDestination(route: .post(savedPost.id)) }
                            SocialLinkShareAction(url: AppRoute.postURL(savedPost.id), title: "Share Post Link")
                        }
                        Button("Done", action: close).accessibilityIdentifier("social-share-done")
                    }
                } else {
                // Plain copy, said once (UX pass, November 29, 2026); the title already says Post to The Pass.
                Section {
                    Text(audienceLine)
                    Text(model.title).font(SGTheme.TypeRole.headline)
                    if let version = model.versionSubtitle { Text(version).foregroundStyle(.secondary) }
                    if let score = model.scoreText { SGScore(text: score, role: .outOfTen) }
                    else { Text("Your score is locked and will not be shared.").accessibilityIdentifier("social-share-score-locked") }
                    if attempt.primaryImage != nil { Toggle("Include this food photo", isOn: $includePhoto).accessibilityIdentifier("social-share-photo") }
                    Text("Also shows Course, Cuisine and the public source. Private notes, tags, allergens and comparisons stay private.")
                        .font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                }
                RecipeShareChoice(model: attachment) { Task { await resolveRecipe() } }
                Section("Description · optional") {
                    TextField("Tell your Sous Chefs about this cook", text: $postDescription, axis: .vertical)
                        .lineLimit(3...8).accessibilityIdentifier("post-description-input")
                    Text("Shown as the caption and saved on this cook. You can edit it later from the post’s menu.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                }
                if let identity {
                    if !identity.isConfigured {
                        Button("Set up Profile") { editingIdentity = true }.accessibilityIdentifier("social-share-setup")
                    } else {
                        Text(postingAsLine(identity))
                        if revision == nil { Text(publishWhenSynced ? "Saving this cook’s description, then posting…" : "Waiting for this cook to sync.").accessibilityIdentifier("social-share-waiting-for-cook") }
                        else if checkingPost { ProgressView("Checking for an existing post") }
                        if let publicationError {
                            Text(publicationError).accessibilityIdentifier("social-share-error")
                            Button("Check again") { checkingPost = true; lookupGeneration += 1 }
                        }
                        Button(busy ? "Posting…" : "Post to The Pass") { Task { await publish() } }
                            .disabled(busy || checkingPost || attachment.checking || revision == nil || postDescription.unicodeScalars.count > 2000).accessibilityIdentifier("social-share-publish")
                    }
                } else {
                    if failed { Button("Retry identity") { Task { await load() } } }
                    else { ProgressView("Loading profile") }
                }
                if failed { Text("Couldn’t share. Check your connection and cooking sync, then retry. You can cancel a pending draft and try again.").accessibilityIdentifier("social-share-error") }
                }
            }
            .navigationTitle("Post to The Pass").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { if !didPublish { Button("Cancel") { Task { await cancel() } }.disabled(busy) } } }
            .interactiveDismissDisabled(busy).task { await load() }
            .onChange(of: revision) { _, next in
                guard publishWhenSynced, next != nil else { return }
                publishWhenSynced = false; Task { await publish() }
            }
            .task { await resolveRecipe() }
            .task(id: lookup) { await reconcile() }
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in lookupGeneration += 1 }
            .sheet(isPresented: $addingRecipe, onDismiss: { Task { await refreshSavedPost() } }) {
                if let savedPost { RecipePostSharingEditor(post: savedPost, dish: attempt.dish) }
            }
            .sheet(isPresented: $editingIdentity) {
                if let identity { SocialIdentityEditor(identity: identity) { self.identity = $0 } }
            }
        }
    }
    private func load() async {
        if !descriptionInitialized {
            // This cook's own description; a legacy cook (nil) starts from its fallback, shown but not saved.
            postDescription = attempt.publicDescription ?? attempt.dish?.publicDescription ?? ""
            initialDescription = postDescription
            // Posting a cook that has a photo includes it by default (owner decision, Nov 11 2026); the toggle
            // stays visible to post without it. Off when the display bytes aren't on this device.
            includePhoto = photo.map(SocialMediaRules.validJPEG) == true
            descriptionInitialized = true
        }
        guard let request else { return }
        if attempt.publicDescription == nil, let legacy = try? await CookDescriptionService.load(attempt.id, request: request),
           legacy.publicDescription == nil, postDescription == initialDescription {
            postDescription = legacy.effectiveDescription ?? ""; initialDescription = postDescription
        }
        do { identity = try JSONDecoder().decode(SocialIdentity.self, from: await request("social_identity", "get", .init())) }
        catch is CancellationError { } catch { failed = true }
    }
    /// Cook descriptions (November 21, 2026): a changed description is saved on this exact cook through the
    /// cooking journal (never the Dish, never other posts). Returns true when the cook changed, so the post
    /// waits for that cook to sync and then reads the caption from it.
    private func saveCookDescription() -> Bool {
        let text = CookDescriptionPolicy.normalized(postDescription)
        let unchangedLegacy = attempt.publicDescription == nil && text == CookDescriptionPolicy.normalized(initialDescription)
        guard !unchangedLegacy, attempt.publicDescription != text else { return false }
        do { try CookingStore.editCookDescription(attempt, publicDescription: text, context: context); return true }
        catch { publicationError = "Couldn’t save this cook’s description. Try again."; return false }
    }
    private func resolveRecipe() async {
        await attachment.resolve(attemptID: attempt.id, postID: nil, dish: attempt.dish, request: request, cache: cache)
    }
    /// After Add Recipe to This Post: re-read the same post so the confirmation reflects its Recipe.
    private func refreshSavedPost() async {
        guard let request, let post = try? await SocialPostPublisher.existing(attemptID: attempt.id, request: request) else { return }
        savedPost = post
    }
    private func reconcile() async {
        guard !didPublish, let request, cookAccepted else { return }
        let current = lookup
        checkingPost = true
        defer { if current == lookup && !Task.isCancelled { checkingPost = false } }
        do {
            let existing = try await SocialPostPublisher.existing(attemptID: attempt.id, request: request)
            guard !Task.isCancelled, current == lookup, !didPublish else { return }
            publicationError = nil
            if let existing { savedPost = existing; alreadyShared = true; didPublish = true }
        } catch is CancellationError {} catch {
            if current == lookup, !Task.isCancelled { publicationError = "Couldn’t check the existing post. Try again." }
        }
    }
    private func publish() async {
        // Save the description on the cook first; if that cook now has to sync, publish once it has.
        if saveCookDescription(), revision == nil { publishWhenSynced = true; return }
        if publicationError != nil { return }
        guard let request, let revision, !checkingPost, !didPublish else { return }
        busy = true; failed = false; publicationError = nil
        defer { busy = false }
        do {
            let bytes = includePhoto ? photo : nil
            if includePhoto && (media == nil || bytes.map(SocialMediaRules.validJPEG) != true) {
                publicationError = "The selected photo isn’t available. Retry the photo or turn off Include this food photo."
                return
            }
            attemptedShare = true
            if originalPostID == nil { originalPostID = postID }
            func send(_ revision: Int) async throws -> SocialPost {
                try await SocialPostPublisher.publish(attemptID: attempt.id, postID: postID, revision: revision,
                    includePhoto: includePhoto, photo: bytes, request: request, media: media,
                    // The caption is read from the cook. Only an untouched legacy caption is passed, which the
                    // server adopts for a cook that has no description of its own yet.
                    postDescription: attempt.publicDescription == nil ? postDescription : nil, sharedRecipe: sharedRecipe, scoreLocked: model.scoreText == nil, prepared: { post in
                        savedPost = post; postID = post.id
                    })
            }
            let post: SocialPost
            do { post = try await send(revision) }
            catch where StayGrubbyConflict.matches(error) {
                // Right after ranking, follow-up sync operations can advance the account revision
                // between readiness and prepare. Retry once with the newer accepted revision.
                guard let newer = self.revision, newer != revision else { throw error }
                post = try await send(newer)
            }
            savedPost = post
            alreadyShared = post.id != originalPostID
            didPublish = true
            publication?.sharedManually(attempt.rankedItemID)
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
        } catch is CancellationError {} catch {
            await reconcile()
            if !didPublish {
                publicationError = StayGrubbyConflict.matches(error)
                    ? "Your cooking is still syncing. Wait a moment, then publish again."
                    : "Couldn’t publish this post. Check your connection and retry."
            }
        }
    }
    private func cancel() async {
        if attemptedShare && !didPublish, let request, let originalPostID {
            _ = try? await request("social_content", "cancelDraft", .init(postID: originalPostID))
            await SocialPhotoCleanup.run(request: request, media: media, afterRetirement: true)
        }
        close()
    }
}
extension Notification.Name { static let socialContentChanged = Notification.Name("StayGrubby.socialContentChanged") }
