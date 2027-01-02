import SwiftUI
import Supabase

/// Another person's Kitchen from `api.kitchen`. Everything comes from cooks they posted that you can open;
/// their private Grub Rank, its totals and unshared cooks are never sent.
nonisolated struct SharedKitchen: Codable, Sendable {
    let sousChefCount: Int
    let dishCount: Int
    let cookCount: Int
    let signature: [SocialPost]
    let recent: [SocialPost]
    /// How often other people remade their Dishes and Recipes: the total only, never who or what.
    /// Missing from a server without it.
    var sousRemakeCount: Int? = nil

    @MainActor static func load(_ id: UUID, request: SocialRequest) async throws -> SharedKitchen {
        try JSONDecoder().decode(SharedKitchen.self, from: await request("kitchen", "summary", .init(peerID: id)))
    }
    /// The server refused access (Sous Chefs only, blocked or gone), as opposed to a connection problem.
    static func isClosed(_ error: any Error) -> Bool {
        (error as? PostgrestError)?.code == "42501" || (error as? URLError)?.code == .userAuthenticationRequired
    }
}
nonisolated struct SharedSousChefsPage: Codable, Sendable {
    var people: [SocialPerson]
    var nextCursor: String?
    /// The signed-in account, so its own row reads "You".
    var selfID: UUID?
}

/// The same sections as My Kitchen, filled from shared posts.
struct SharedKitchenContent: View {
    let person: SocialPerson
    let kitchen: SharedKitchen
    let open: (UUID) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.large) {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                SGSectionHeader(title: "Signature Dishes")
                if kitchen.signature.isEmpty {
                    Text(kitchen.cookCount == 0 ? "\(person.displayName) hasn’t posted any cooks yet." : "\(person.displayName) hasn’t posted a scored cook yet.")
                        .font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).sgCard().accessibilityIdentifier("profile-empty")
                } else {
                    KitchenSignatureRow(foods: kitchen.signature.enumerated().map { KitchenFood($1, rank: $0 + 1) }, open: open)
                    Text("From the cooks \(person.displayName) posted.")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).accessibilityIdentifier("shared-kitchen-source")
                }
            }
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                SGWrapStack(alignment: .top) {
                    KitchenStatistic(count: kitchen.dishCount, title: "Dishes Posted", identifier: "profile-dish-count")
                    KitchenStatistic(count: kitchen.cookCount, title: "Cooks Posted", identifier: "profile-entry-count")
                }
                if let last = kitchen.recent.first {
                    Text("Last posted \(last.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).accessibilityIdentifier("profile-last-cooked")
                }
            }.padding(.vertical, SGTheme.Space.xSmall)
            KitchenRecentCooks(foods: kitchen.recent.map { KitchenFood($0, rank: $0.sharedRankText == nil ? nil : $0.rankAtSharing) }, open: open)
        }
    }
}

/// Someone else's Sous Chefs, each with a button to connect (owner request, December 25, 2026).
/// Requests are the existing mutual Sous Chef requests; there is no one-way follow.
struct KitchenSousChefsView: View {
    let person: SocialPerson
    @Environment(\.socialRequest) private var request
    @State private var page = SharedSousChefsPage(people: [])
    @State private var loading = false
    @State private var error: String?
    @State private var selected: SocialPerson?
    @State private var generation = UUID()
    var body: some View {
        SGEditorialList {
            if loading && page.people.isEmpty { SGLoadingState(label: "Loading Sous Chefs") }
            if let error {
                SGLoadFailure(error, identifier: "kitchen-sous-chefs") { Task { await load() } }
            } else if !loading && page.people.isEmpty {
                ContentUnavailableView("No Sous Chefs yet", systemImage: "person.2").accessibilityIdentifier("kitchen-sous-chefs-empty")
            }
            ForEach(page.people) { chef in
                SousChefRow(person: chef, isYou: chef.id == page.selfID, identifier: "kitchen-sous-chef-\(chef.username)",
                            actionIdentifier: { "kitchen-sous-chef-\($0)-\(chef.username)" }, open: { selected = chef }) { _, latest in
                    guard let latest, let index = page.people.firstIndex(where: { $0.id == chef.id }) else { await load(); return }
                    page.people[index].relationship = latest.relationship
                }
            }
            if page.nextCursor != nil { SGLoadMore(loading: loading, identifier: "kitchen-sous-chefs-more") { Task { await load(more: true) } } }
        }
        .navigationTitle("Sous Chefs").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selected) { chef in FriendProfileView(person: chef) { Task { await load() } } }
        .refreshable { await load() }
        .task { if page.people.isEmpty { await load() } }
        .onSocialRefresh { if !loading { await load() } }
    }
    private func load(more: Bool = false) async {
        guard let request else { error = "Connect your account to see Sous Chefs."; return }
        let token = UUID(); generation = token; loading = true; error = nil
        defer { if generation == token { loading = false } }
        do {
            let next = try JSONDecoder().decode(SharedSousChefsPage.self, from: await request("kitchen", "sous_chefs", .init(peerID: person.id, afterUsername: more ? page.nextCursor : nil)))
            guard !Task.isCancelled, generation == token else { return }
            if more {
                let ids = Set(page.people.map(\.id))
                page.people += next.people.filter { !ids.contains($0.id) }; page.nextCursor = next.nextCursor
            } else { page = next }
        } catch is CancellationError {} catch {
            guard generation == token, !Task.isCancelled else { return }
            if SharedKitchen.isClosed(error) { page = .init(people: []) }
            self.error = SharedKitchen.isClosed(error) ? "This list isn’t available to you." : "Couldn’t load Sous Chefs. Check your connection and retry."
        }
    }
}
