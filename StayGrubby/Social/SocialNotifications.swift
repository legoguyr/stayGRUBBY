import SwiftUI

nonisolated struct SocialNotification: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let kind: String
    let actor: SocialPerson
    let targetID: UUID
    let postID: UUID?
    let createdAt: Double
    var read: Bool
    /// Tags (December 23, 2026): the Dish or Recipe name, whether Rank It applies, and a Recipe tag (as
    /// opposed to a Recipe sent to you). Nil from an older server.
    var title: String? = nil
    var canRank: Bool? = nil
    var tagged: Bool? = nil
    /// What Rank It on this Ticket ranks, while it still can.
    var rankable: TaggedCook? {
        guard canRank == true else { return nil }
        return kind == "invited" ? .cook(eventID: targetID) : kind == "recipe_shared" && tagged == true ? .recipe(id: targetID, reservation: id) : nil
    }
    var date: Date { Date(timeIntervalSince1970: createdAt) }
    var message: String {
        switch kind {
        case "request": "sent you a Sous Chef request"
        case "accepted": "accepted your Sous Chef request"
        case "invited": title.map { "tagged you in \($0)" } ?? "tagged you in a shared cook"
        case "joined": "joined your shared cook"
        case "recreated": "was inspired by your cooking"
        case "like": "gave your cooking Hands 🙌"
        case "comment": "commented on your cooking"
        case "recipe_shared": tagged == true ? "tagged you in the Recipe \(title ?? "they shared")" : "sent you a Recipe"
        case "post_shared": "sent you a shared cook"
        default: "shared cooking activity"
        }
    }
}
nonisolated struct SocialNotificationsPage: Codable, Sendable { let notifications: [SocialNotification]; let unread: Int }

struct NotificationsLink: View {
    @Environment(\.socialRequest) private var request
    @Environment(\.socialActivity) private var activity
    var body: some View {
        if request != nil {
            let unread = activity?.unread ?? 0
            NavigationLink { SocialNotificationsView() } label: {
                Label { Text("Tickets") } icon: {
                    // Neutral bell; only the unread dot uses the accent.
                    if unread > 0 {
                        Image(systemName: "bell.badge").symbolRenderingMode(.palette)
                            .foregroundStyle(SGTheme.ColorToken.accent, SGTheme.ColorToken.primaryText)
                    } else { Image(systemName: "bell").foregroundStyle(SGTheme.ColorToken.primaryText) }
                }
                .font(.system(size: SGTheme.Size.toolbarSymbol, weight: .medium))
                .frame(minWidth: SGTheme.Size.minimumTap, minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
            }.sgUtilityTint().accessibilityLabel("Tickets")
                .accessibilityValue(activity?.failed == true ? "Refresh unavailable" : "\(unread) unread")
                .accessibilityIdentifier("notifications-open")
        }
    }
}

struct SocialNotificationsView: View {
    @Environment(\.socialActivity) private var activity
    @Environment(\.socialRequest) private var request
    @Environment(\.scenePhase) private var phase
    @State private var notifications: [SocialNotification] = []
    @State private var unread = 0
    @State private var hasMore = false
    @State private var busy = false
    @State private var failed = false
    @State private var route: SocialNotification?
    @State private var generation = UUID()
    @State private var ranking = TaggedRankingModel()
    var body: some View {
        SGEditorialList {
            if busy && notifications.isEmpty { SGLoadingState(label: "Loading Tickets") }
            if failed {
                SGLoadFailure("Tickets unavailable. Check your connection and retry.", identifier: "tickets") { Task { await load() } }
            } else if !busy && notifications.isEmpty {
                SGContentState(title: "You’re all caught up", symbol: "bell", message: "Sous Chef requests and cooking activity appear here.")
            }
            Text(unread == 1 ? "1 New Ticket" : "\(unread) New Tickets").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).accessibilityIdentifier("notifications-unread")
            ForEach(notifications) { notice in
                // The Ticket opens what it's about; Rank It goes straight to the filled-in form.
                VStack(alignment: .leading, spacing: 0) {
                Button { Task { await open(notice) } } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                            SocialPersonLabel(person: notice.actor, detail: notice.message, size: 36)
                            Text(SocialPostPresentation.timestamp(notice.date)).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        }
                        if !notice.read { Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(SGTheme.ColorToken.accent).accessibilityHidden(true) }
                    }.padding(.vertical, SGTheme.Space.small).padding(.horizontal, SGTheme.Space.xSmall).contentShape(Rectangle())
                }.buttonStyle(SGRowButtonStyle()).disabled(busy).accessibilityValue(notice.read ? "Read" : "Unread").accessibilityIdentifier("notification-\(notice.id)")
                if let tag = notice.rankable {
                    RankItButton(tag: tag, creator: notice.actor, model: ranking, compact: true)
                        .padding(.leading, 36 + SGTheme.Space.small).padding(.bottom, SGTheme.Space.small)
                        .accessibilityIdentifier("notification-rank-\(notice.id)")
                }
                }
            }
            if hasMore { SGLoadMore(loading: busy, identifier: "tickets-more") { Task { await load(more: true) } } }
        }.navigationTitle("Tickets").navigationBarTitleDisplayMode(.inline)
            .task { await load() }.refreshable { await load() }
            .onSocialRefresh { if !busy { await load() } }
            .onChange(of: phase) { _, next in generation = UUID(); notifications = []; unread = 0; busy = false; if next == .active { Task { await load() } } }
            .onDisappear { generation = UUID() }
            .taggedRanking(ranking) { Task { await load() } }
            .onChange(of: route) { _, next in if next == nil { Task { await load() } } }
            .navigationDestination(item: $route) { notice in
                switch notice.kind {
                case "request", "accepted": FriendProfileView(person: notice.actor) { Task { await load() } }
                case "invited", "joined":
                    // A tag opens the actual post (owner request, December 23, 2026). A cook that was never
                    // posted, or that this viewer can't open, keeps the Cooked Together page.
                    if let postID = notice.postID {
                        SocialPostDetailView(postID: postID, tag: notice.kind == "invited" ? .init(eventID: notice.targetID, canRank: notice.canRank == true) : nil)
                    } else { SharedCookingEntryView(eventID: notice.targetID) }
                case "recipe_shared": RecipeDetailView(id: notice.targetID)
                case "post_shared": SocialPostDetailView(postID: notice.targetID)
                default:
                    if let postID = notice.postID { SocialPostDetailView(postID: postID, comments: notice.kind == "comment") }
                    else { SGContentState(title: "Activity unavailable", symbol: "bell.slash", message: "The shared content is no longer available.") }
                }
            }
    }
    /// Opening Tickets marks every visible Ticket read (owner decision, December 16, 2026; replaces Mark All Read).
    /// The page loads first so this visit still shows which Tickets were new; `readAll` then clears the badge.
    private func load(more: Bool = false) async {
        guard let request else { failed = true; return }; let token = UUID(); generation = token
        let cursor = more ? notifications.last : nil
        if !more { hasMore = false }
        busy = true; failed = false
        defer { if generation == token { busy = false } }
        do {
            let next = try JSONDecoder().decode(SocialNotificationsPage.self, from: await request("social_notifications", "page", .init(beforeTime: cursor?.createdAt, beforeID: cursor?.id)))
            guard !Task.isCancelled, token == generation else { return }
            if more { let ids = Set(notifications.map(\.id)); notifications += next.notifications.filter { !ids.contains($0.id) } } else { notifications = next.notifications }; unread = next.unread; hasMore = next.notifications.count == 25
            activity?.acceptUnread(next.unread)
            NotificationCenter.default.post(name: .socialNotificationsRead, object: nil)
            if next.unread > 0 { await markAllRead(token) }
        } catch is CancellationError { } catch { if token == generation { notifications = []; unread = 0; hasMore = false; failed = true } }
    }
    /// Keeps the loaded rows (and their new dots) for this visit; only the unread count and badge change.
    /// A failure leaves the Tickets unread for the next visit; it never blanks the list.
    private func markAllRead(_ token: UUID) async {
        guard let request else { return }
        guard let next = try? JSONDecoder().decode(SocialNotificationsPage.self, from: await request("social_notifications", "readAll", .init())),
              !Task.isCancelled, token == generation else { return }
        activity?.acceptUnread(next.unread)
        NotificationCenter.default.post(name: .socialNotificationsRead, object: nil)
    }
    private func open(_ notice: SocialNotification) async {
        guard let request else { return }; let token = generation; busy = true
        defer { if token == generation { busy = false } }
        do {
            let next = try JSONDecoder().decode(SocialNotificationsPage.self, from: await request("social_notifications", "read", .init(targetID: notice.id))); try Task.checkCancellation()
            guard token == generation else { return }
            unread = next.unread; activity?.acceptUnread(next.unread)
            route = notice; NotificationCenter.default.post(name: .socialNotificationsRead, object: nil)
        } catch is CancellationError { } catch { if token == generation { notifications = []; unread = 0; failed = true } }
    }
}
extension Notification.Name { static let socialNotificationsRead = Notification.Name("StayGrubby.socialNotificationsRead") }
