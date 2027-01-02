import SwiftUI
import SwiftData

struct SocialFeedView: View {
    var isSelected = true
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var modelContext
    @Environment(\.socialMedia) private var media
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accountContentCache) private var cache
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @Environment(\.recipeIntake) private var intake
    @State private var posts: [SocialPost] = []
    @State private var cursor: PassPage.Cursor?
    @State private var identity: SocialIdentity?
    @State private var friendCount = 0
    @State private var loading = false
    @State private var failed = false
    @State private var hasMore = false
    @State private var generation = UUID()
    @State private var revision = 0
    @State private var editingIdentity = false
    @State private var person: SocialPerson?
    @State private var deleting: SocialPost?
    @State private var confirmingDelete = false
    @State private var deletionIncomplete = false
    @State private var route: SocialPostRoute?
    /// Make My Version opens the ranking form right here (owner request, December 29, 2026).
    @State private var ranking = TaggedRankingModel()
    @Environment(\.sharedCooking) private var sharedCooking
    @Environment(\.featureFlags) private var flags
    /// Following | Discover (Discover, January 1, 2027). Remembers the side picked last; Following by default.
    @AppStorage("pass-side") private var side: PassSide = .following
    @State private var discoverRefresh = 0
    private var showsDiscover: Bool { flags.isOn(.discover) && side == .discover }
    var body: some View {
        SGEditorialList {
            if request == nil {
                SGContentState(title: "The Pass", symbol: "person.2", message: "Sign in to connect with your Sous Chefs. Your cooking library stays private.")
            } else if let identity, !identity.isConfigured {
                Section {
                    Text("Choose your profile name and username to connect. Your cooking stays private until you share it.")
                    Button("Set up Profile") { editingIdentity = true }
                }
            } else {
                if flags.isOn(.discover) {
                    // The same segmented switch as Dish | Recipe and Grub Rank's views.
                    Picker("The Pass", selection: $side) {
                        ForEach(PassSide.allCases) { Text($0.title).tag($0) }
                    }.pickerStyle(.segmented).accessibilityIdentifier("pass-sides")
                        .listRowSeparator(.hidden).listRowBackground(SGTheme.ColorToken.background)
                }
                if showsDiscover {
                    DiscoverSection(refreshToken: discoverRefresh, navigate: { route = $0 }, showPerson: { person = $0 }) { post in
                        SocialFeedCard(post: post, profile: { person = post.author }, delete: {}, navigate: { route = $0 }, showPerson: { person = $0 },
                                       openingRemake: ranking.working == .remake(postID: post.id), remake: { remake(post) })
                            .listRowSeparator(.hidden).listRowBackground(SGTheme.ColorToken.background)
                    }
                } else {
                if let identity { PublicSharingNotice(identity: identity) { self.identity = $0 }.listRowSeparator(.hidden).listRowBackground(SGTheme.ColorToken.background) }
                if loading && posts.isEmpty { SGLoadingState(label: "Loading posts") }
                // Shared empty/error states with one clear action (UI overhaul): no list chrome around them.
                if failed {
                    SGContentState(title: "Couldn’t load The Pass", symbol: "wifi.exclamationmark", message: "Check your connection and try again.") {
                        Button("Retry") { refresh() }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("feed-retry")
                    }.accessibilityElement(children: .contain).accessibilityIdentifier("feed-error")
                    .listRowSeparator(.hidden).listRowBackground(SGTheme.ColorToken.background)
                } else if !loading && posts.isEmpty {
                    SGContentState(title: "Nothing shared yet", symbol: "fork.knife",
                                   message: friendCount == 0 ? "Find a Sous Chef to see what they cook." : "Cooks from your Sous Chefs will appear here.") {
                        NavigationLink { FriendsView() } label: { Text("Find Sous Chefs") }
                            .buttonStyle(SGButtonStyle(prominent: friendCount == 0)).accessibilityIdentifier("feed-find-friends")
                    }
                    .listRowSeparator(.hidden).listRowBackground(SGTheme.ColorToken.background)
                }
                ForEach(posts) { post in
                    SocialFeedCard(post: post, profile: { person = post.author }, delete: { deleting = post; confirmingDelete = true },
                                   navigate: { route = $0 }, showPerson: { person = $0 },
                                   openingRemake: ranking.working == .remake(postID: post.id), remake: { remake(post) })
                }.listRowSeparator(.hidden).listRowBackground(SGTheme.ColorToken.background)
                if hasMore { SGLoadMore(loading: loading, identifier: "feed-more") { Task { await load(more: true) } } }
                }
            }
        }
        .accessibilityIdentifier("grub-list")
        .listStyle(.plain).background(SGTheme.ColorToken.background)
        .navigationTitle("The Pass")
        .sgTabHeader {
            SGLibraryHeader(page: "The Pass") {
                NotificationsLink().labelStyle(.iconOnly).sgHeaderAction()
                NavigationLink { FriendsView() } label: { SGToolbarIcon(asset: "SousChefs") }.sgHeaderAction().accessibilityLabel("Sous Chefs")
            }
        }
        .safeAreaPadding(.bottom, SGTheme.Space.medium)
        .navigationDestination(item: $route) { SocialPostDestination(route: $0) }
        .taggedRanking(ranking) {}
        .refreshable { if showsDiscover { discoverRefresh += 1 } else { await load() } }
        .onSocialRefresh { if isSelected { await load(poll: true) } }
        .onReceive(NotificationCenter.default.publisher(for: .socialEngagementChanged)) { notice in
            // A Hands tap or comment carries its fresh post: patch that row (and the cached first page)
            // instead of re-reading identity, Sous Chefs and the whole feed (speed pass, December 16, 2026).
            if let updated = SocialEngagementOptimism.post(from: notice), let index = posts.firstIndex(where: { $0.id == updated.id }) {
                posts[index] = updated // The cache patches its own copy (AccountContentCache.patchPass).
                return
            }
            cache?.pass.invalidate(); if isSelected { Task { await load() } }
        }
        // Read caching (MVP stabilization): leaving the tab or the app keeps the posts. Returning shows them
        // at once and refreshes in the background only when they are stale or something changed.
        .task(id: "\(isSelected):\(revision)") {
            guard isSelected else { generation = UUID(); return }
            if posts.isEmpty, identity == nil, let snapshot = cache?.pass.value { restore(snapshot) }
            // Fresh and unchanged (an empty feed counts): nothing to fetch. `refresh()` withdraws freshness.
            if cache?.pass.isFresh() == true { return }
            await load(poll: cache?.pass.hasValue == true && identity?.isConfigured == true && cache?.passRestoredFromDisk != true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && isSelected && cache?.pass.isFresh() != true { Task { await load(poll: identity?.isConfigured == true) } }
            else if phase != .active { generation = UUID() }
        }
        .onDisappear { generation = UUID() }
        .personSheet($person) { refresh() }
        .sheet(isPresented: $editingIdentity, onDismiss: { refresh() }) {
            if let identity { SocialIdentityEditor(identity: identity) { self.identity = $0; refresh() } }
        }
        .deletePostConfirmation(isPresented: $confirmingDelete, post: deleting) { scope in if let deleting { Task { await delete(deleting, scope) } } }
        .incompleteDeletionAlert(isPresented: $deletionIncomplete)
    }
    /// `poll`: the 30 s foreground refresh. It re-reads only the first feed page; identity and Sous Chefs
    /// already loaded on this screen are reused (they change through their own screens, which notify).
    private func load(more: Bool = false, poll: Bool = false) async {
        guard let request else { return }
        let token = UUID(); generation = token; loading = true; failed = false
        let cursor = more ? self.cursor : nil
        if !more { hasMore = false }
        defer { if generation == token { loading = false } }
        do {
            let reuse = (poll || more) && identity?.isConfigured == true
            let ownIdentity: SocialIdentity
            if reuse, let known = identity { ownIdentity = known }
            else { ownIdentity = try JSONDecoder().decode(SocialIdentity.self, from: await request("social_identity", "get", .init())) }
            guard !Task.isCancelled, generation == token else { return }; identity = ownIdentity
            guard ownIdentity.isConfigured else {
                // Not set up yet: remember that too, so tab switches don't re-ask until something changes.
                cache?.pass.store(PassSnapshot(posts: [], cursor: nil, hasMore: false, identity: ownIdentity, friendCount: 0)); return
            }
            // Sous Chefs and the feed page don't depend on each other: read them together (speed pass,
            // December 16, 2026), so a full load waits for two round trips instead of three.
            let feedRead = Task { try await request("social_feed", "activity_page", .init(beforeTime: cursor?.createdAt, beforeID: cursor?.id)) }
            var people: SocialPeoplePage?
            do {
                if !reuse { people = try JSONDecoder().decode(SocialPeoplePage.self, from: await request("social_people", "friends", .init())) }
            } catch { feedRead.cancel(); throw error }
            let next = try JSONDecoder().decode(PassPage.self, from: await withTaskCancellationHandler { try await feedRead.value } onCancel: { feedRead.cancel() })
            guard !Task.isCancelled, generation == token else { return }
            if let people { friendCount = people.people.count }
            // The Pass is shared Cook activity only (PassPage drops legacy Recipe items; a cook post can still offer its Recipe).
            if more { let ids = Set(posts.map(\.id)); posts += next.posts.filter { !ids.contains($0.id) } } else { posts = next.posts }
            self.cursor = next.cursor ?? self.cursor; hasMore = next.hasMore
            if !more { cache?.pass.store(PassSnapshot(posts: next.posts, cursor: next.cursor, hasMore: next.hasMore, identity: ownIdentity, friendCount: friendCount)) }
            await SocialPhotoCleanup.run(request: request, media: media)
            // Own posts whose Recipe was written after posting gain it automatically (Sous Chef Recipes only).
            // Reloads only this list; no app-wide change notice (an open composer would re-check itself).
            if !poll {
                let attached = await PostRecipeRecovery.run(posts: posts, request: request, cache: cache, dish: { PostRecipeRecovery.localDish($0, in: modelContext) })
                if !attached.isEmpty, generation == token {
                    PostRecipeRecovery.apply(attached, to: &posts)
                    if var snapshot = cache?.pass.value { PostRecipeRecovery.apply(attached, to: &snapshot.posts); cache?.pass.store(snapshot) }
                }
            }
        } catch is CancellationError { } catch {
            // A failed background refresh keeps what is already shown.
            guard generation == token else { return }; if posts.isEmpty { hasMore = false }; failed = true
        }
    }
    /// An explicit or change-driven refresh: withdraw freshness and re-run the load.
    private func refresh() { cache?.pass.invalidate(); revision += 1 }
    private func restore(_ snapshot: PassSnapshot) {
        posts = snapshot.posts; cursor = snapshot.cursor; hasMore = snapshot.hasMore
        identity = snapshot.identity; friendCount = snapshot.friendCount
    }
    private func remake(_ post: SocialPost) {
        Task { await ranking.rank(.remake(postID: post.id), creator: post.author, context: modelContext, request: request, media: media, sharedCooking: sharedCooking) }
    }
    private func delete(_ post: SocialPost, _ scope: PostDeletionScope) async {
        guard let request else { return }
        do {
            _ = try await request("social_content", "delete", .init(postID: post.id))
            posts.removeAll { $0.id == post.id }; cache?.pass.value?.posts.removeAll { $0.id == post.id }
            await SocialPhotoCleanup.run(request: request, media: media, afterRetirement: true)
        } catch is CancellationError { return } catch { posts = []; failed = true; return }
        var cooks: [UUID] = []
        do { cooks = try await DishDeletion.finish(scope, post: post, context: modelContext, mediaRoot: mediaRoot, request: request, intake: intake) }
        catch { deletionIncomplete = true }
        await DishDeletion.retirePosts(of: cooks, cache: cache, request: request, media: media)
    }
}

/// One cook on The Pass (post layout, owner decision, December 28, 2026; UI_ARCHITECTURE "The Pass"):
/// creator with the people tagged, time and ••• → photo → Dish name with the score → Cook Name · course •
/// cuisine → *Inspired by* / *Original by* → **Make My Version** and **View Recipe** → description → Hands and
/// Comments. A part with nothing to say takes no room. The post page uses the same pieces in the same order.
/// Tapping the photo or Dish name opens the post page; nothing writes until the viewer acts.
struct SocialFeedCard: View {
    let post: SocialPost
    var profile: () -> Void
    var delete: () -> Void
    var navigate: (SocialPostRoute) -> Void = { _ in }
    /// Opens another person's profile (the original creator credited on a remake).
    var showPerson: (SocialPerson) -> Void = { _ in }
    var openingRemake = false
    var remake: () -> Void = {}
    private var active: Bool { post.published && post.moderationState == "active" }
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
            SocialPostByline(post: post, profile: profile, delete: delete, showPerson: showPerson)
            VStack(alignment: .leading, spacing: 0) {
                Button { navigate(.post(post.id)) } label: { foodIdentity }
                    .buttonStyle(.plain).accessibilityLabel("Open Dish Details: \(post.title)")
                    .accessibilityValue([post.cookName, post.scoreText.map { "Score \($0)" + (post.sharedRankText.map { ", rank at sharing \($0)" } ?? "") } ?? "Score locked",
                                         post.photoPath != nil ? "Food photo" : nil].compactMap { $0 }.joined(separator: ", "))
                    .accessibilityIdentifier("post-open-\(post.id)")
                SocialPostCredit(provenance: post.provenance, openPost: { navigate(.post($0)) }, showPerson: showPerson)
            }
            if active { SocialPostCookActions(post: post, openingRemake: openingRemake, remake: remake, navigate: navigate) }
            if let description = post.postDescription, !description.isEmpty {
                SocialPostCaption(post: post, description: description)
            }
            if let achievement = post.achievement {
                Label(achievement, systemImage: "trophy").font(SGTheme.TypeRole.secondary.weight(.medium)).foregroundStyle(SGTheme.ColorToken.accent)
            }
            if !post.published { Text("Unpublished photo draft").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
            if post.moderationState != "active" { Text("Hidden by moderation").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
            if active { SocialEngagementView(post: post) }
        }
        .fixedSize(horizontal: false, vertical: true) // Its natural height: a List row can squeeze large text into overlaps.
        .padding(.top, SGTheme.Space.large).padding(.bottom, SGTheme.Space.small)
        .overlay(alignment: .bottom) { SGTheme.ColorToken.border.frame(height: SGTheme.Size.border) }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .contain).accessibilityIdentifier("feed-post-\(post.id)")
    }
    private var foodIdentity: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
            // No placeholder for a post without a photo: the Dish name leads instead of an empty frame.
            if post.photoPath != nil { SocialPhoto(path: post.photoPath).sgPhotoFrame(.card).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                HStack(alignment: .firstTextBaseline, spacing: SGTheme.Space.small) {
                    Text(post.title).font(SGTheme.TypeRole.dish).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SocialCompactScore(post: post)
                }
                if let line = SocialPostPresentation.cookLine(post) {
                    Text(line).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("post-course-cuisine")
                }
            }
        }.foregroundStyle(SGTheme.ColorToken.primaryText).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

/// The creator line shared by the card and the post page: avatar and name, the time and ••• always on the
/// right, and the tagged Sous Chefs underneath (owner decision, December 28, 2026).
struct SocialPostByline: View {
    let post: SocialPost
    var profile: () -> Void
    var delete: () -> Void
    var showPerson: (SocialPerson) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        // Beside a large name on several lines, the avatar and ••• stay level with its first line.
        let alignment: VerticalAlignment = textSize.isAccessibilitySize ? .top : .center
        HStack(alignment: alignment, spacing: SGTheme.Space.small) {
            // The name beside it is the same link, so VoiceOver reads it once.
            avatar.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: alignment, spacing: SGTheme.Space.small) {
                    if textSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) { name; time }.frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        name.frame(maxWidth: .infinity, alignment: .leading)
                        time.fixedSize()
                    }
                    SocialPostActions(post: post, delete: delete).padding(.vertical, -SGTheme.Space.small)
                }.zIndex(1) // The name and ••• keep their taps where the tagged line comes close.
                if let people = post.provenance?.people, !people.isEmpty {
                    CookedWithLine(line: SocialPostPresentation.taggedLine(people), people: people, identifier: "post-cooked-with", showsAvatars: true, showPerson: showPerson)
                        .font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).padding(.bottom, -SGTheme.Space.stack)
                }
            }
        }.frame(minHeight: SGTheme.Size.minimumTap)
    }
    @ViewBuilder private var avatar: some View {
        let picture = SocialAvatar(name: post.author.displayName, path: post.author.avatarPath, size: 40)
        if post.isAuthor { picture } else { Button(action: profile) { picture }.buttonStyle(.plain) }
    }
    @ViewBuilder private var name: some View {
        let text = Text(post.isAuthor ? "You" : post.author.displayName).font(SGTheme.TypeRole.headline)
            .foregroundStyle(SGTheme.ColorToken.primaryText).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        if post.isAuthor { text } else {
            // The tap area grows mostly upward, away from the tagged line.
            Button(action: profile) { text.padding(.top, SGTheme.Space.medium).padding(.bottom, SGTheme.Space.hairline).contentShape(Rectangle()) }.buttonStyle(.plain)
                .accessibilityLabel("View \(post.author.displayName)’s profile").padding(.top, -SGTheme.Space.medium).padding(.bottom, -SGTheme.Space.hairline)
        }
    }
    private var time: some View {
        Text(SocialPostPresentation.timestamp(post.date)).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            .accessibilityIdentifier("post-time")
    }
}

/// *Inspired by @last · Original by @first*: each opens that person's post (owner request, December 29, 2026),
/// or their Kitchen when an older server names no post. Side by side when both
/// fit, otherwise one under the other (never truncated away).
struct RemakeCreditLine: View {
    let credits: [SocialPostPresentation.RemakeCredit]
    var identifierPrefix: String
    var openPost: (UUID) -> Void
    var showPerson: (SocialPerson) -> Void
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SGTheme.Space.xSmall) { names(separated: true) }
            VStack(alignment: .leading, spacing: 0) { names(separated: false) }
        }.font(SGTheme.TypeRole.secondary.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent)
    }
    @ViewBuilder private func names(separated: Bool) -> some View {
        ForEach(Array(credits.enumerated()), id: \.element.id) { index, credit in
            if separated && index > 0 { Text("·").accessibilityHidden(true) }
            Button { if let id = credit.postID { openPost(id) } else { showPerson(credit.person) } } label: {
                HStack(spacing: SGTheme.Space.xSmall) {
                    if index == 0 { Image(systemName: "frying.pan").accessibilityHidden(true) }
                    Text(credit.text).sgLineLimit(1).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }.frame(minHeight: SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(credit.text).accessibilityHint(credit.postID == nil ? "Opens \(credit.person.displayName)’s Kitchen" : "Opens \(credit.person.displayName)’s post")
            .accessibilityIdentifier("\(identifierPrefix)-\(credit.identifier)")
        }
    }
}

/// Who a remake came from, under its Dish name. The server includes a creator only while the viewer may open
/// both posts and nobody is blocked (owner decision, December 24, 2026); otherwise nothing is shown.
struct SocialPostCredit: View {
    let provenance: SocialProvenance?
    var openPost: (UUID) -> Void
    var showPerson: (SocialPerson) -> Void
    var body: some View {
        let credits = SocialPostPresentation.remakeCredits(provenance)
        if !credits.isEmpty {
            RemakeCreditLine(credits: credits, identifierPrefix: "post", openPost: openPost, showPerson: showPerson).padding(.bottom, -SGTheme.Space.small)
        }
    }
}

/// Make My Version, then View Recipe, always labelled, on the card and the post page. Either one alone fills
/// the whole bar (owner decision, December 28, 2026). Make My Version (November 28, 2026) cooks someone else's
/// Dish yourself, ranked in your own Grub Rank with credit to them; it opens the ranking form at once, or your
/// own cook when you already made it (December 29, 2026).
struct SocialPostCookActions: View {
    let post: SocialPost
    /// Off when the post was opened from a tag: Rank It takes its place.
    var offersRemake = true
    var openingRemake = false
    var remake: () -> Void
    var navigate: (SocialPostRoute) -> Void
    var body: some View {
        if post.recipeID != nil || canRemake {
            // One under the other when large text can't fit the pair, never cut off.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: SGTheme.Space.small) { chips }
                VStack(spacing: SGTheme.Space.small) { chips }
            }
        }
    }
    private var canRemake: Bool { offersRemake && !post.isAuthor }
    @ViewBuilder private var chips: some View {
        if canRemake { SocialMakeMyVersionChip(postID: post.id, opening: openingRemake, action: remake) }
        if let recipe = post.recipeID { SocialRecipeChip(recipeID: recipe, navigate: navigate) }
    }
}

/// The card's score: a compact pill with rank at sharing, or a quiet lock. Same authorized snapshot rules
/// as `SocialPostScore`; no score policy here.
struct SocialCompactScore: View {
    let post: SocialPost
    var body: some View {
        if let score = post.scoreText {
            HStack(spacing: SGTheme.Space.xSmall) {
                if let rank = post.sharedRankText {
                    Text(rank).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).monospacedDigit()
                        .accessibilityLabel("Rank at sharing: \(rank)")
                }
                SGScore(text: score, role: .pill, identifier: "social-score")
            }
        } else {
            LockedScoreIndicator(identifier: "post-score-locked")
        }
    }
}

/// View Recipe on a card. Opens the creator's live Recipe (access-checked on every open); never a copy.
struct SocialRecipeChip: View {
    let recipeID: UUID
    var navigate: (SocialPostRoute) -> Void
    var body: some View {
        Button { navigate(.currentRecipe(recipeID)) } label: {
            SGChipLabel(title: "View Recipe", symbol: "book.closed").frame(maxWidth: .infinity)
        }
        .buttonStyle(SGButtonStyle(compact: true))
        .accessibilityLabel("View Recipe").accessibilityHint("Opens the latest version of the linked Recipe")
        .accessibilityIdentifier("post-recipe")
    }
}

struct SocialMakeMyVersionChip: View {
    let postID: UUID
    var opening = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            SGChipLabel(title: "Make My Version", symbol: "frying.pan").frame(maxWidth: .infinity)
        }
        .buttonStyle(SGButtonStyle(compact: true))
        .disabled(opening)
        .accessibilityHint("Opens ranking for your own version, with credit to the original cook")
        .accessibilityIdentifier("recreate-\(postID)")
    }
}

/// Instagram-style caption: the creator's name, then the Dish's Public Description, trimmed to two lines
/// with an in-place **more**. Expanding is local presentation only (no request, nothing stored).
struct SocialPostCaption: View {
    let post: SocialPost
    let description: String
    var collapsedLines = 2
    @State private var expanded = false
    @State private var truncated = false
    private var text: Text {
        Text(post.isAuthor ? "You" : post.author.displayName).fontWeight(.semibold) + Text(" ") + Text(description)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            text.font(SGTheme.TypeRole.body).lineLimit(expanded ? nil : collapsedLines)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    // Whether the full caption fits in the collapsed height decides if "more" is offered.
                    ViewThatFits(in: .vertical) {
                        text.font(SGTheme.TypeRole.body).fixedSize(horizontal: false, vertical: true).hidden()
                            .onAppear { truncated = false }
                        Color.clear.onAppear { truncated = true }
                    }
                }
                .accessibilityIdentifier("post-description-\(post.id)")
            if truncated && !expanded {
                // A 44-point target that sits visually tight under the caption.
                Button("more") { expanded = true }
                    .font(SGTheme.TypeRole.secondary.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(minWidth: SGTheme.Size.minimumTap, minHeight: SGTheme.Size.minimumTap, alignment: .leading)
                    .contentShape(Rectangle()).padding(.vertical, -10)
                    .accessibilityLabel("Show full description").accessibilityIdentifier("post-caption-more-\(post.id)")
            }
        }
    }
}

/// Icon and text drawn explicitly: a SwiftUI `Label` may collapse to its icon in a tight row, and these
/// post actions must always read as words (owner acceptance, November 29, 2026).
struct SGChipLabel: View {
    let title: String
    let symbol: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(SGTheme.ColorToken.accent).accessibilityHidden(true)
            Text(title).sgLineLimit(1).minimumScaleFactor(0.8)
        }.font(SGTheme.TypeRole.body.weight(.semibold))
    }
}
