import SwiftUI
import SwiftData

/// Reads the server-authorized social profile page. Only for the account's own posts does it read the local
/// cooking graph, to find a Cook's Dish for `PostRecipeRecovery`.
struct SocialProfilePosts: View {
    var open: (UUID) -> Void
    var personID: UUID? = nil // nil is the authenticated account, resolved by the server.
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accountContentCache) private var cache
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var posts: [SocialPost] = []
    @State private var loading = false
    @State private var failed = false
    @State private var more = false
    @State private var generation = UUID()
    @State private var revision = 0
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: SGTheme.Space.small, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 3) }
    var body: some View {
        if request != nil {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                Text("Posted to The Pass").font(SGTheme.TypeRole.title).accessibilityAddTraits(.isHeader)
                if loading && posts.isEmpty { SGLoadingState(label: "Loading posts") }
                if failed {
                    Text("Posts unavailable. Check your connection or refresh.")
                    Button("Retry posts") { revision += 1 }.accessibilityIdentifier("profile-posts-retry")
                } else if !loading && posts.isEmpty {
                    Text(personID == nil ? "Nothing shared yet. Share a cook with your Sous Chefs when you’re ready." : "No shared posts available to you.").foregroundStyle(.secondary).accessibilityIdentifier("profile-posts-empty")
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: SGTheme.Space.medium) {
                    ForEach(posts) { post in
                        Button { open(post.id) } label: {
                            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                                SocialPhoto(path: post.photoPath).sgPhotoFrame(.tile).accessibilityHidden(true)
                                Text(post.title).font(SGTheme.TypeRole.secondary.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }.frame(maxWidth: .infinity, alignment: .topLeading).contentShape(Rectangle())
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel([post.title, post.cookName].compactMap { $0 }.joined(separator: ", "))
                        }.buttonStyle(.plain).accessibilityHint("Opens shared post details")
                            .accessibilityIdentifier("profile-post-\(post.id)")
                    }
                }
                if more { Button("More posts") { Task { await load(nextPage: true) } }.disabled(loading) }
            }.frame(maxWidth: .infinity, alignment: .leading)
                .task(id: revision) { await load() }
                .onSocialRefresh { await load() }
                .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in posts = []; revision += 1 }
                .onChange(of: phase) { _, next in generation = UUID(); posts = []; if next == .active { revision += 1 } }
                .onDisappear { generation = UUID() }
        }
    }
    private func load(nextPage: Bool = false) async {
        guard let request else { return }; let token = UUID(); generation = token
        let cursor = nextPage ? posts.last : nil
        if !nextPage { more = false }
        loading = true; failed = false; defer { if token == generation { loading = false } }
        do {
            let page = try JSONDecoder().decode(SocialPostsPage.self, from: await request("social_feed", "profile", .init(peerID: personID, beforeTime: cursor?.createdAt, beforeID: cursor?.id)))
            guard !Task.isCancelled, token == generation else { return }
            if nextPage { let ids = Set(posts.map(\.id)); posts += page.posts.filter { !ids.contains($0.id) } } else { posts = page.posts }; more = page.posts.count == 25
            // My Kitchen: attach Sous Chef Recipes to the author's own older posts (`PostRecipeRecovery`).
            if personID == nil {
                let attached = await PostRecipeRecovery.run(posts: page.posts, request: request, cache: cache, dish: { PostRecipeRecovery.localDish($0, in: modelContext) })
                if !attached.isEmpty, token == generation { PostRecipeRecovery.apply(attached, to: &posts) }
            }
        } catch is CancellationError {} catch { if token == generation { posts = []; more = false; failed = true } }
    }
}
