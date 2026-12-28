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
    /// The food the Ticket is about (December 28, 2026): the post's photo, or the Recipe's. Nil when there is
    /// none, or from an older server.
    var photoPath: String? = nil
    var photoID: UUID? = nil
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
        case "invited": dish.map { "tagged you in \($0)" } ?? "tagged you in a shared cook"
        case "joined": dish.map { "ranked \($0) with you" } ?? "joined your shared cook"
        case "recreated": dish.map { "was inspired by your \($0)" } ?? "was inspired by your cooking"
        case "like": dish.map { "gave your \($0) Hands 🙌" } ?? "gave your cooking Hands 🙌"
        case "comment": dish.map { "commented on \($0)" } ?? "commented on your cooking"
        case "recipe_shared": tagged == true ? "tagged you in the Recipe \(dish ?? "they shared")" : dish.map { "sent you the Recipe \($0)" } ?? "sent you a Recipe"
        case "post_shared": dish.map { "sent you \($0)" } ?? "sent you a shared cook"
        default: "shared cooking activity"
        }
    }
    private var dish: String? { title.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } }
    /// The small mark on the avatar that says what happened at a glance. Hands keep their own 🙌.
    var symbol: String? {
        switch kind {
        case "like": nil
        case "request": "person.badge.plus"
        case "accepted": "checkmark"
        case "invited", "joined": "person.2.fill"
        case "recreated": "frying.pan.fill"
        case "comment": "bubble.left.fill"
        case "recipe_shared": "book.closed.fill"
        case "post_shared": "paperplane.fill"
        default: "bell.fill"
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

/// Tickets, in The Pass's language (owner request, December 28, 2026): who did it, what they did and the food
/// it is about, new ones first. A Ticket opens what it's about; the avatar opens that person's Kitchen.
struct SocialNotificationsView: View {
    @Environment(\.socialActivity) private var activity
    @Environment(\.socialRequest) private var request
    @Environment(\.scenePhase) private var phase
    @State private var notifications: [SocialNotification] = []
    /// Tickets that were new at any point during this visit. Opening the page marks them read on the server,
    /// so the New section is remembered here instead of emptying at the next refresh.
    @State private var newIDs: Set<UUID> = []
    /// Opened during this visit: the row stays where it is and loses its dot.
    @State private var openedIDs: Set<UUID> = []
    @State private var hasMore = false
    @State private var busy = false
    @State private var failed = false
    @State private var route: SocialNotification?
    @State private var person: SocialPerson?
    @State private var generation = UUID()
    @State private var ranking = TaggedRankingModel()
    private var fresh: [SocialNotification] { notifications.filter { newIDs.contains($0.id) } }
    private var earlier: [SocialNotification] { notifications.filter { !newIDs.contains($0.id) } }
    var body: some View {
        SGEditorialList {
            if busy && notifications.isEmpty { SGLoadingState(label: "Loading Tickets").listRowSeparator(.hidden) }
            if failed {
                if notifications.isEmpty {
                    SGContentState(title: "Couldn’t load Tickets", symbol: "wifi.exclamationmark", message: "Check your connection and try again.") {
                        Button("Retry") { Task { await load() } }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("tickets-retry")
                    }.listRowSeparator(.hidden)
                } else {
                    SGLoadFailure("Tickets couldn’t refresh. Check your connection and retry.", identifier: "tickets") { Task { await load() } }
                        .listRowSeparator(.hidden)
                }
            } else if !busy && notifications.isEmpty {
                SGContentState(title: "You’re all caught up", symbol: "bell", message: "Sous Chef requests, Hands, comments and tags appear here.")
                    .listRowSeparator(.hidden)
            }
            if !fresh.isEmpty {
                SGSectionHeader(title: fresh.count == 1 ? "1 New Ticket" : "\(fresh.count) New Tickets")
                    .padding(.top, SGTheme.Space.small).listRowSeparator(.hidden).accessibilityIdentifier("notifications-unread")
                ForEach(fresh) { row($0) }
            }
            if !earlier.isEmpty {
                if !fresh.isEmpty {
                    SGSectionHeader(title: "Earlier").padding(.top, SGTheme.Space.medium).listRowSeparator(.hidden)
                        .accessibilityIdentifier("notifications-earlier")
                }
                ForEach(earlier) { row($0) }
            }
            if hasMore { SGLoadMore(loading: busy, identifier: "tickets-more") { Task { await load(more: true) } } }
        }.navigationTitle("Tickets").navigationBarTitleDisplayMode(.inline)
            .safeAreaPadding(.bottom, SGTheme.Space.medium)
            .task { await load() }.refreshable { await load() }
            .onSocialRefresh { if !busy { await load() } }
            // Coming back keeps what is shown and refreshes behind it, like The Pass.
            .onChange(of: phase) { _, next in generation = UUID(); busy = false; if next == .active { Task { await load() } } }
            .onDisappear { generation = UUID(); busy = false }
            .personSheet($person) { Task { await load() } }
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
    private func row(_ notice: SocialNotification) -> some View {
        TicketRow(notice: notice, isNew: newIDs.contains(notice.id) && !openedIDs.contains(notice.id), ranking: ranking,
                  open: { open(notice) }, showPerson: { person = notice.actor }) { await load() }
            .listRowSeparatorTint(SGTheme.ColorToken.separator)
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
            newIDs.formUnion(next.notifications.filter { !$0.read }.map(\.id))
            if more { let ids = Set(notifications.map(\.id)); notifications += next.notifications.filter { !ids.contains($0.id) } } else { notifications = next.notifications }; hasMore = next.notifications.count == 25
            activity?.acceptUnread(next.unread)
            NotificationCenter.default.post(name: .socialNotificationsRead, object: nil)
            if next.unread > 0 { await markAllRead(token) }
        } catch is CancellationError { } catch {
            // A failed refresh keeps the Tickets already shown.
            if token == generation { failed = true }
        }
    }
    /// Keeps the loaded rows (and the New section) for this visit; only the badge changes.
    /// A failure leaves the Tickets unread for the next visit; it never blanks the list.
    private func markAllRead(_ token: UUID) async {
        guard let request else { return }
        guard let next = try? JSONDecoder().decode(SocialNotificationsPage.self, from: await request("social_notifications", "readAll", .init())),
              !Task.isCancelled, token == generation else { return }
        activity?.acceptUnread(next.unread)
        NotificationCenter.default.post(name: .socialNotificationsRead, object: nil)
    }
    /// Opens at once. The page already marked its Tickets read; the destination checks access itself.
    private func open(_ notice: SocialNotification) {
        openedIDs.insert(notice.id); route = notice
    }
}

/// One Ticket: avatar with what happened, one sentence with its age, and the food on the right. The one thing
/// it asks for (Rank It, Accept) sits under the sentence.
struct TicketRow: View {
    let notice: SocialNotification
    let isNew: Bool
    let ranking: TaggedRankingModel
    var open: () -> Void
    var showPerson: () -> Void
    var changed: () async -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .caption) private var badge: CGFloat = 20
    private static let avatar: CGFloat = 44
    private var sentence: Text { Text(notice.actor.displayName).fontWeight(.semibold) + Text(" ") + Text(notice.message) }
    var body: some View {
        HStack(alignment: .top, spacing: SGTheme.Space.stack) {
            Button(action: showPerson) { portrait }.buttonStyle(.plain)
                .accessibilityLabel("\(notice.actor.displayName)’s Kitchen").accessibilityIdentifier("notification-person-\(notice.id)")
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                Button(action: open) { summary }.buttonStyle(SGRowButtonStyle())
                    .accessibilityValue(isNew ? "New" : "").accessibilityIdentifier("notification-\(notice.id)")
                if let tag = notice.rankable {
                    RankItButton(tag: tag, creator: notice.actor, model: ranking, compact: true)
                        .accessibilityIdentifier("notification-rank-\(notice.id)")
                } else if notice.kind == "request", notice.actor.relationship == .incoming {
                    SousChefButton(person: notice.actor, style: .row, identifier: { "notification-\($0)-\(notice.id)" }) { _, _ in await changed() }
                }
            }
        }
        .padding(.vertical, SGTheme.Space.xSmall)
        // Every divider starts at the same edge, whatever the row holds.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
    private var portrait: some View {
        SocialAvatar(name: notice.actor.displayName, path: notice.actor.avatarPath, size: Self.avatar)
            .overlay(alignment: .bottomTrailing) {
                Group {
                    if let symbol = notice.symbol { Image(systemName: symbol).font(.system(size: 10, weight: .bold)) }
                    else { Text("🙌").font(.system(size: 11)) }
                }
                .frame(width: min(badge, 24), height: min(badge, 24))
                .background(SGTheme.ColorToken.elevatedSurface, in: Circle())
                .overlay(Circle().stroke(SGTheme.ColorToken.background, lineWidth: 2))
                .foregroundStyle(SGTheme.ColorToken.primaryText)
                .offset(x: 5, y: 4).accessibilityHidden(true)
            }.contentShape(Circle())
    }
    @ViewBuilder private var summary: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: SGTheme.Space.small) { words; food }
        } else {
            HStack(alignment: .top, spacing: SGTheme.Space.stack) { words; food }
        }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
            sentence.font(SGTheme.TypeRole.body).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: SGTheme.Space.xSmall) {
                if isNew { Circle().fill(SGTheme.ColorToken.accent).frame(width: 7, height: 7).accessibilityHidden(true) }
                Text(SocialPostPresentation.timestamp(notice.date)).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            }
        }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading)
    }
    /// No empty frame when there is no photo: the sentence takes the width, as on The Pass.
    @ViewBuilder private var food: some View {
        if let path = notice.photoPath { SocialPhoto(path: path).sgPhotoFrame(.ticket).accessibilityHidden(true) }
        else if let id = notice.photoID { RecipePhoto(id: id, name: notice.title ?? "Recipe", role: .ticket).sgPhotoFrame(.ticket).accessibilityHidden(true) }
    }
}
extension Notification.Name { static let socialNotificationsRead = Notification.Name("StayGrubby.socialNotificationsRead") }
