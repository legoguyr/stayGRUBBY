import SwiftUI

nonisolated struct SocialComment: Codable, Identifiable, Sendable {
    let id: UUID
    let author: SocialPerson
    let body: String
    let createdAt: Double
    let canDelete: Bool
    let isAuthor: Bool
    var date: Date { Date(timeIntervalSince1970: createdAt) }
}
nonisolated struct SocialCommentsPage: Codable, Sendable { let comments: [SocialComment] }

/// Hands, comments, Share and an optional trailing accessory (the card's compact Recipe entry) on one row.
/// Reused by The Pass card and Dish Details.
///
/// Hands are optimistic (speed pass, December 16, 2026): the tap flips the state and count at once,
/// the request runs behind it, and the server's post replaces the guess. A failed request puts the
/// previous state back and says so. Taps during a request are ignored rather than queued, and the row
/// is never dimmed while a request runs.
struct SocialEngagementView<Accessory: View>: View {
    let post: SocialPost
    @ViewBuilder var accessory: Accessory
    @Environment(\.socialRequest) private var request
    @State private var latest: SocialPost?
    @State private var busy = false
    @State private var failed = false
    @State private var handsFailed = false
    @State private var showingComments = false
    @Environment(\.sgReduceMotion) private var reduceMotion
    @State private var reactionFeedback = 0
    private var current: SocialPost { latest ?? post }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: SGTheme.Space.large) {
                Button { toggleHands() } label: {
                    HStack(spacing: 6) {
                        Text("🙌").scaleEffect(current.liked == true && !reduceMotion ? 1.12 : 1)
                        Text(current.liked == true || (current.likeCount ?? 0) > 0 ? SocialHands.count(current.likeCount ?? 0) : "Give Hands")
                    }.font(SGTheme.TypeRole.body.weight(.semibold)).frame(minHeight: 44)
                }.accessibilityLabel(current.liked == true ? "Remove Hands, unlike post" : "Give Hands, like this cook")
                    .accessibilityValue(SocialHands.count(current.likeCount ?? 0)).accessibilityIdentifier("social-like-\(post.id)")
                Button { showingComments = true } label: { Label("\(current.commentCount ?? 0)", systemImage: "bubble").frame(minHeight: 44) }
                    .accessibilityLabel("Comments").accessibilityValue((current.commentCount ?? 0) == 1 ? "1 comment" : "\(current.commentCount ?? 0) comments").accessibilityIdentifier("social-comments-\(post.id)")
                // Share sits right beside Comments so it's easy to find (owner request, December 16, 2026). Only a
                // published, active post has a link worth sending; the ⋯ menu keeps Send to Sous Chefs.
                if current.published && current.moderationState == "active" {
                    SocialLinkShareAction(url: AppRoute.postURL(post.id), title: "Share Post Link", label: "Share")
                        .accessibilityIdentifier("social-share-\(post.id)")
                }
                Spacer(minLength: 0)
                accessory
            }.disabled(failed).frame(minHeight: 44)
            if handsFailed && !failed {
                Text("Couldn’t update Hands. Try again.").font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.destructive)
                    .accessibilityIdentifier("social-hands-error-\(post.id)")
            }
            if failed { Text("Post unavailable or connection interrupted.").font(SGTheme.TypeRole.footnote); Button("Refresh post") { Task { await update(nil) } } }
            // The 💬 count opens the comments sheet; no second "View all N comments" line (no repeated metadata).
        }
        .onChange(of: post.commentCount) { _, _ in if !busy { latest = nil } }
        .onChange(of: post.likeCount) { _, _ in if !busy { latest = nil } }
        .onChange(of: post.liked) { _, _ in if !busy { latest = nil } }
        .sensoryFeedback(.selection, trigger: reactionFeedback)
        .animation(reduceMotion ? nil : SGTheme.Motion.quick, value: current.liked)
        .sheet(isPresented: $showingComments, onDismiss: { Task { await update(nil) } }) { SocialCommentsView(postID: post.id) }
    }
    private func toggleHands() {
        guard !busy, request != nil else { return }
        let before = current
        latest = SocialEngagementOptimism.toggledHands(before)
        reactionFeedback += 1; handsFailed = false
        Task { await update(before.liked == true ? "unlike" : "like", revertingTo: before) }
    }
    private func update(_ action: String?, revertingTo before: SocialPost? = nil) async {
        guard let request else { return }; busy = true
        defer { busy = false }
        do {
            let response = try await request(action == nil ? "social_feed" : "social_interactions", action ?? "post", .init(postID: post.id))
            guard !Task.isCancelled else { return }
            guard let next = try JSONDecoder().decode(SocialPostsPage.self, from: response).posts.first else { failed = true; latest = nil; NotificationCenter.default.post(name: .socialContentChanged, object: nil); return }
            let shown = before ?? current
            let changed = action != nil || next.likeCount != shown.likeCount || next.commentCount != shown.commentCount || next.liked != shown.liked
            latest = next; failed = false
            // Carries the fresh post so open lists patch one row instead of reloading everything.
            if changed { NotificationCenter.default.post(name: .socialEngagementChanged, object: next) }
        } catch is CancellationError { if let before { latest = before } } catch {
            if let before { latest = before; handsFailed = true } else { failed = true }
        }
    }
}

/// Local guesses shown while a social write is in flight; the server's answer always replaces them.
nonisolated enum SocialEngagementOptimism {
    static func toggledHands(_ post: SocialPost) -> SocialPost {
        var next = post
        let liked = post.liked == true
        next.liked = !liked
        next.likeCount = max(0, (post.likeCount ?? 0) + (liked ? -1 : 1))
        return next
    }
    /// The fresh post a `socialEngagementChanged` notice carries, when it carries one.
    static func post(from notification: Notification) -> SocialPost? { notification.object as? SocialPost }
}

extension SocialEngagementView where Accessory == EmptyView {
    init(post: SocialPost) { self.init(post: post) { EmptyView() } }
}

struct SocialCommentsView: View {
    let postID: UUID
    @Environment(\.socialRequest) private var request
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var comments: [SocialComment] = []
    @State private var post: SocialPost?
    @State private var text = ""
    @FocusState private var writingComment: Bool
    @State private var commentID = UUID()
    @State private var loading = false
    @State private var busy = false
    @State private var failed = false
    @State private var hasMore = false
    @State private var generation = UUID()
    @State private var person: SocialPerson?
    @State private var deleting: SocialComment?
    @State private var confirmingDelete = false
    @State private var deletionRequest: SocialComment?
    @State private var reporting: SocialComment?
    @State private var deliveryFailed = false
    @State private var handsFailed = false
    /// Sent comments shown at once, before the server confirms them (speed pass, December 16, 2026).
    @State private var pending: [PendingComment] = []
    @State private var handsBusy = false
    @State private var deleteFailed = false
    /// The field is being refilled after a failed send: keep that comment's ID so a retry stays idempotent.
    @State private var restoringText = false
    @Environment(\.accountContentCache) private var cache
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        NavigationStack {
            SGEditorialList {
                if let post {
                    header(post).listRowSeparator(.hidden)
                    if deleteFailed {
                        Text("Couldn’t delete that comment. Try again.").font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.destructive)
                            .listRowSeparator(.hidden).accessibilityIdentifier("comments-delete-error")
                    }
                    if handsFailed {
                        Text("Couldn’t update Hands. Try again.").font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.destructive)
                            .listRowSeparator(.hidden).accessibilityIdentifier("comments-hands-error")
                    }
                }
                if loading && comments.isEmpty && pending.isEmpty { SGLoadingState(label: "Loading comments") }
                if failed {
                    Text("Comments unavailable. The post or your access may have changed, or your connection was interrupted.")
                    Button("Retry") { Task { await load() } }.accessibilityIdentifier("comments-retry")
                } else if !loading && comments.isEmpty && pending.isEmpty {
                    Text("No comments yet. Start a conversation.").foregroundStyle(.secondary).accessibilityIdentifier("comments-empty")
                }
                ForEach(pending) { comment in pendingRow(comment) }
                ForEach(comments) { comment in row(comment) }
                if hasMore { Button("Load more comments") { Task { await load(more: true) } }.disabled(loading || busy) }
            }.navigationTitle("Comments").navigationBarTitleDisplayMode(.inline)
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if post != nil && !failed { composer }
                }
                // No keyboard-accessory Done: on iOS 26 its floating pill covered Send (UI defect queue).
                // Scrolling the comments or sending dismisses the keyboard.
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .refreshable { await load() }
                .task {
                    // Reopening a sheet shows its last comments at once; a background read refreshes them.
                    if let cached = cache?.comments(postID), let value = cached.value, comments.isEmpty, post == nil {
                        post = value.post; comments = value.comments; hasMore = value.hasMore
                        if cached.isFresh() { return }
                    }
                    await load()
                }
                .onSocialRefresh { if !busy && !writingComment { await load() } }
                // Comments stay on screen while the app is briefly inactive; returning refreshes them.
                .onChange(of: scenePhase) { _, phase in
                    generation = UUID()
                    if phase == .active { Task { await load() } }
                }
                .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
                .onDisappear { generation = UUID() }
                .sheet(item: $reporting) { comment in
                    SocialReportEditor(kind: "comment", targetID: comment.id) { reporting = nil }
                }
                .sheet(item: $person, onDismiss: { Task { await load() } }) { person in
                    NavigationStack {
                        FriendProfileView(person: person) { Task { await load() } }
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.person = nil } } }
                    }
                }
                .confirmationDialog("Delete this Comment?", isPresented: $confirmingDelete, titleVisibility: .visible, presenting: deleting) { comment in
                    Button("Delete Comment", role: .destructive) {
                        deletionRequest = comment
                    }
                } message: { _ in Text("This removes your comment and can’t be undone.") }
        }
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible).presentationContentInteraction(.scrolls)
        .interactiveDismissDisabled(busy || !pending.isEmpty)
        // Keep async deletion on the mounted screen, rather than the dismissing dialog's captured view.
        .task(id: deletionRequest?.id) {
            guard let comment = deletionRequest else { return }
            await remove(comment)
            deletionRequest = nil
        }
    }
    /// What the comments are about, with Hands, so the sheet works on its own (no trip to another screen).
    private func header(_ post: SocialPost) -> some View {
        HStack(alignment: .center, spacing: SGTheme.Space.small) {
            if post.photoPath != nil { SocialPhoto(path: post.photoPath).sgPhotoFrame(.compactThumbnail) }
            VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                Text(post.title).font(SGTheme.TypeRole.headline).lineLimit(2)
                Text(post.isAuthor ? "Your cook" : post.author.displayName).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { Task { await hands(post) } } label: {
                HStack(spacing: 4) {
                    Text("🙌")
                    Text("\(post.likeCount ?? 0)").monospacedDigit()
                }.font(SGTheme.TypeRole.body.weight(.semibold)).padding(.horizontal, SGTheme.Space.small)
                    .frame(minHeight: SGTheme.Size.minimumTap)
                    .background(post.liked == true ? SGTheme.ColorToken.selected : SGTheme.ColorToken.surface, in: Capsule())
            }.buttonStyle(.plain)
                .accessibilityLabel(post.liked == true ? "Remove Hands" : "Give Hands").accessibilityValue(SocialHands.count(post.likeCount ?? 0))
                .accessibilityIdentifier("comments-hands")
        }.padding(.vertical, SGTheme.Space.xSmall)
    }
    /// Row: avatar, the name on its own line, the comment directly under it, then time and quiet actions.
    private func row(_ comment: SocialComment) -> some View {
        HStack(alignment: .top, spacing: SGTheme.Space.small) {
            if comment.isAuthor { SocialAvatar(name: comment.author.displayName, path: comment.author.avatarPath, size: 32) }
            else {
                Button { person = comment.author } label: { SocialAvatar(name: comment.author.displayName, path: comment.author.avatarPath, size: 32) }
                    .buttonStyle(.plain).accessibilityLabel("View \(comment.author.displayName)’s profile")
            }
            VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                Text(comment.isAuthor ? "You" : comment.author.displayName)
                    .font(SGTheme.TypeRole.secondary.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("comment-author")
                Text(comment.body)
                    .font(SGTheme.TypeRole.body).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: SGTheme.Space.medium) {
                    Text(SocialPostPresentation.timestamp(comment.date)).foregroundStyle(.secondary)
                    if comment.canDelete {
                        Button("Delete") { deleting = comment; confirmingDelete = true }
                            .accessibilityLabel("Delete Comment").accessibilityIdentifier("comment-delete-\(comment.id)")
                    }
                    if !comment.isAuthor {
                        Button("Report") { reporting = comment }
                            .accessibilityLabel("Report comment").accessibilityIdentifier("social-report-comment")
                    }
                }.font(.caption.weight(.medium)).foregroundStyle(.secondary).frame(minHeight: SGTheme.Size.minimumTap)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.borderless).padding(.vertical, SGTheme.Space.xSmall)
        .accessibilityElement(children: .contain).accessibilityIdentifier("social-comment-\(comment.id)")
    }
    /// Optimistic: the count flips at once and the server's post replaces it; a failure restores it.
    private func hands(_ current: SocialPost) async {
        guard let request, !handsBusy else { return }; handsBusy = true; handsFailed = false
        defer { handsBusy = false }
        post = SocialEngagementOptimism.toggledHands(current)
        do {
            let response = try await request("social_interactions", current.liked == true ? "unlike" : "like", .init(postID: postID))
            if let next = try JSONDecoder().decode(SocialPostsPage.self, from: response).posts.first { post = next; remember() }
            NotificationCenter.default.post(name: .socialEngagementChanged, object: post)
        } catch is CancellationError { post = current } catch {
            // Hands didn't change: the button returns to its state, and the comments stay readable.
            post = current; handsFailed = true
        }
    }
    /// A sent comment waiting for the server: shown as yours, slightly dimmed, until it is confirmed.
    private func pendingRow(_ comment: PendingComment) -> some View {
        HStack(alignment: .top, spacing: SGTheme.Space.small) {
            SocialAvatar(name: cache?.pass.value?.identity.displayName ?? "You", path: cache?.pass.value?.identity.avatarPath, size: 32)
            VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                Text("You").font(SGTheme.TypeRole.secondary.weight(.semibold))
                Text(comment.body).font(SGTheme.TypeRole.body).fixedSize(horizontal: false, vertical: true)
                Text("Sending…").font(.caption.weight(.medium)).foregroundStyle(.secondary).frame(minHeight: SGTheme.Size.minimumTap, alignment: .leading)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .opacity(0.6).padding(.vertical, SGTheme.Space.xSmall)
        // One quiet element until confirmed; the confirmed row then carries the text, author and actions.
        .accessibilityElement(children: .ignore).accessibilityLabel("Sending your comment").accessibilityIdentifier("social-comment-pending")
    }
    private func remember() {
        guard let post else { return }
        cache?.storeComments(CommentsSnapshot(post: post, comments: comments, hasMore: hasMore), for: postID)
    }
    private var composer: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            if deliveryFailed { Text("Couldn’t send. Your comment is still here.").font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.destructive).accessibilityIdentifier("comment-send-error") }
            HStack(alignment: .bottom, spacing: SGTheme.Space.small) {
                TextField("Add a comment…", text: $text, axis: .vertical).lineLimit(1...4)
                    .focused($writingComment).accessibilityIdentifier("comment-body").sgField()
                    .onChange(of: text) { _, _ in
                        if restoringText { restoringText = false } else if !busy { commentID = UUID(); deliveryFailed = false }
                    }
                Button { Task { await send() } } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.title2).frame(width: 44, height: 44)
                }.accessibilityLabel("Send comment").accessibilityIdentifier("comment-send")
                    .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.unicodeScalars.count > 1000)
            }
            if text.unicodeScalars.count > 900 { Text("\(text.unicodeScalars.count) / 1000").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
        }.padding(SGTheme.Space.small).background(SGTheme.ColorToken.background)
    }
    /// The post and its comments are read together (one round trip of wait instead of two).
    private func load(more: Bool = false) async {
        guard let request else { failed = true; return }
        let token = UUID(); generation = token; let cursor = more ? comments.last : nil
        loading = true; failed = false
        defer { if generation == token { loading = false } }
        do {
            let pageRead = Task { try await request("social_interactions", "comments", .init(postID: postID, beforeTime: cursor?.createdAt, beforeID: cursor?.id)) }
            let snapshot: SocialPostsPage
            do { snapshot = try JSONDecoder().decode(SocialPostsPage.self, from: await request("social_feed", "post", .init(postID: postID))) }
            catch { pageRead.cancel(); throw error }
            let page = try JSONDecoder().decode(SocialCommentsPage.self, from: await withTaskCancellationHandler { try await pageRead.value } onCancel: { pageRead.cancel() })
            guard !Task.isCancelled, generation == token else { return }
            guard let latest = snapshot.posts.first else { post = nil; comments = []; failed = true; cache?.removeComments(postID); return }
            post = latest
            if more { let ids = Set(comments.map(\.id)); comments += page.comments.filter { !ids.contains($0.id) } }
            else { comments = page.comments; hasMore = page.comments.count == 25 }
            if more { hasMore = page.comments.count == 25 }
            // A pending comment the server now returns is confirmed.
            let confirmed = Set(comments.map(\.id)); pending.removeAll { confirmed.contains($0.id) }
            if !more { remember() }
        } catch is CancellationError { } catch {
            guard generation == token else { return }
            // A failed background refresh keeps what is shown; only an empty sheet shows the error.
            if comments.isEmpty && post == nil { failed = true }
        }
    }
    /// Optimistic: the comment appears at once and the field clears; the request runs behind it.
    /// The comment ID is chosen here, so a retry can never post it twice. A failure takes the comment
    /// back out and puts its text back in the field.
    private func send() async {
        guard let request else { return }
        let body = text, id = commentID, token = generation
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        deliveryFailed = false
        pending.insert(PendingComment(id: id, body: body), at: 0)
        text = ""; writingComment = false
        do {
            _ = try await request("social_interactions", "comment", .init(postID: postID, commentID: id, body: body))
            // Sent: a fresh read replaces the pending row with the confirmed comment.
            await load()
            NotificationCenter.default.post(name: .socialEngagementChanged, object: post)
        } catch is CancellationError { pending.removeAll { $0.id == id } } catch {
            pending.removeAll { $0.id == id }
            if generation == token {
                deliveryFailed = true
                if text.isEmpty { restoringText = true; text = body; commentID = id }
            }
        }
    }
    /// Optimistic: the comment leaves the list at once; a failure puts it back.
    private func remove(_ comment: SocialComment) async {
        guard let request else { return }; handsFailed = false; deleteFailed = false
        let index = comments.firstIndex { $0.id == comment.id }
        comments.removeAll { $0.id == comment.id }
        do {
            _ = try await request("social_interactions", "deleteComment", .init(postID: postID, commentID: comment.id))
            await load(); NotificationCenter.default.post(name: .socialEngagementChanged, object: post)
        } catch is CancellationError { } catch {
            if let index, !comments.contains(where: { $0.id == comment.id }) { comments.insert(comment, at: min(index, comments.count)) }
            deleteFailed = true
        }
    }
}

/// A comment sent from this sheet that the server hasn't confirmed yet.
nonisolated struct PendingComment: Identifiable, Equatable, Sendable {
    let id: UUID
    let body: String
}

/// "1 Hand" / "3 Hands": the count reads naturally (November 28, 2026). The action stays "Give Hands".
nonisolated enum SocialHands {
    static func count(_ value: Int) -> String { value == 1 ? "1 Hand" : "\(value) Hands" }
}
