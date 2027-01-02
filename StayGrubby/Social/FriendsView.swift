import SwiftUI

enum FriendsSection: String, CaseIterable, Identifiable {
    case friends, incoming, outgoing, search, blocked
    var id: String { rawValue }
    var title: String {
        switch self { case .friends: "Sous Chefs"; case .incoming: "Requests"; case .outgoing: "Sent Requests"; case .search: "Find Sous Chefs"; case .blocked: "Blocked Accounts" }
    }
}

struct FriendsView: View {
    @Environment(\.socialRequest) private var request
    let administrative: FriendsSection?
    @State private var section: FriendsSection
    init(section: FriendsSection = .friends) {
        administrative = [.outgoing, .blocked].contains(section) ? section : nil
        _section = State(initialValue: section)
    }
    @State private var query = ""
    @State private var identity: SocialIdentity?
    @State private var page = SocialPeoplePage(people: [])
    @State private var loading = false
    @State private var error: String?
    @State private var editingIdentity = false
    @State private var selectedPerson: SocialPerson?
    @State private var revision = 0
    @State private var requestGeneration = UUID()
    private var taskKey: String { section.rawValue + ":" + query + ":\(revision)" }
    /// The normalized handle the server searched for (lowercased, without "@"), once it is long enough
    /// to search. Lets an empty result say "no one found" instead of asking for more characters.
    private var searchHandle: String? {
        var handle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if handle.hasPrefix("@") { handle.removeFirst() }
        return (2...50).contains(handle.count) ? handle : nil
    }
    var body: some View {
        SGEditorialList {
            if let identity, !identity.isConfigured {
                Section {
                    Text("Your cooking stays private. Set up your profile when you’re ready to connect.")
                    Button("Set up Profile") { editingIdentity = true }.accessibilityIdentifier("friends-setup")
                }
            } else {
                if administrative == nil {
                    Picker("Show", selection: $section) {
                        ForEach([FriendsSection.friends, .search, .incoming]) { Text($0.title).tag($0) }
                    }.pickerStyle(.segmented).accessibilityIdentifier("friends-section")
                }
                if section == .incoming && !loading {
                    Text(page.people.count == 1 ? "1 request shown" : "\(page.people.count) requests shown").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                }
                if section == .search {
                    SGSearchField(placeholder: "Search @username", text: $query, identifier: "friends-search").textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Search by username.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                }
                if loading && page.people.isEmpty { SGLoadingState(label: "Loading people") }
                if let error {
                    SGLoadFailure(error, identifier: "friends") { revision += 1 }
                }
                if !loading && error == nil && page.people.isEmpty {
                    if section == .search, let handle = searchHandle {
                        ContentUnavailableView("No one found for @\(handle)", systemImage: "person.crop.circle.badge.questionmark",
                            description: Text("Check the spelling, or ask them to send you their Kitchen link."))
                            .accessibilityIdentifier("friends-search-empty")
                    } else {
                        ContentUnavailableView(section == .search ? "Find Sous Chefs" : "No \(section.title.lowercased()) yet", systemImage: "person.2",
                            description: Text(section == .search ? "Enter at least two username characters." : "Requests appear here when you connect."))
                    }
                    if section == .friends { Button("Find Sous Chefs") { section = .search }.accessibilityIdentifier("friends-find") }
                }
                ForEach(page.people) { person in
                    SousChefRow(person: person, identifier: "friend-person-\(person.username)", actionIdentifier: { "friend-row-\($0)-\(person.username)" },
                                open: { selectedPerson = person }) { _, latest in update(person, to: latest) }
                }
                if page.nextCursor != nil { SGLoadMore(loading: loading, identifier: "friends-more") { Task { await load(more: true) } } }
            }
        }
        .navigationTitle(administrative?.title ?? "Sous Chefs").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        .toolbar { if administrative == nil { ToolbarItem(placement: .topBarTrailing) { ShareMyKitchen(compact: true) }.sgIndependentToolbarBackground() } }
        .scrollDismissesKeyboard(.interactively).refreshable { await load() }
        .onSocialRefresh { if !loading && section != .search { await load() } }
        .task(id: taskKey) {
            page = .init(people: []); error = nil
            if section == .search { do { try await Task.sleep(for: .milliseconds(300)) } catch { return } }
            await load()
        }
        .personSheet($selectedPerson) { revision += 1 }
        .sheet(isPresented: $editingIdentity) {
            if let identity { SocialIdentityEditor(identity: identity) { self.identity = $0; revision += 1 } }
        }
    }
    /// Answered requests leave the list; elsewhere the row shows where things now stand.
    private func update(_ person: SocialPerson, to latest: SocialPerson?) {
        guard section != .incoming, let latest, let index = page.people.firstIndex(where: { $0.id == person.id }) else { revision += 1; return }
        page.people[index].relationship = latest.relationship
    }
    private func load(more: Bool = false) async {
        guard let request else { error = "Connect your account to use Sous Chefs."; return }
        let token = UUID(); requestGeneration = token; loading = true; error = nil
        defer { if requestGeneration == token { loading = false } }
        do {
            let own = try JSONDecoder().decode(SocialIdentity.self, from: await request("social_identity", "get", .init()))
            guard !Task.isCancelled, requestGeneration == token else { return }; identity = own
            guard own.isConfigured else { page = .init(people: []); return }
            let response = try await request("social_people", section.rawValue, .init(query: query, afterUsername: more ? page.nextCursor : nil))
            let next = try JSONDecoder().decode(SocialPeoplePage.self, from: response)
            guard !Task.isCancelled, requestGeneration == token else { return }
            if more {
                let ids = Set(page.people.map(\.id)); page.people += next.people.filter { !ids.contains($0.id) }; page.nextCursor = next.nextCursor
            } else { page = next }
        } catch is CancellationError { } catch {
            guard requestGeneration == token else { return }
            page = .init(people: []); self.error = "Couldn’t load Sous Chefs. Check your connection and retry."
        }
    }
}

struct FriendProfileView: View {
    @Environment(\.scenePhase) private var phase
    @State private var generation = UUID()
    @Environment(\.socialRequest) private var request
    @Environment(\.dismiss) private var dismiss
    @State var person: SocialPerson
    var onChange: () -> Void
    @State private var busy = false
    @State private var error = false
    @State private var unavailable = false
    @State private var removing = false
    @State private var blocking = false
    @State private var socialRoute: SocialPostRoute?
    /// Pushed from the page, not from inside it, so a refresh never closes the list.
    @State private var showingSousChefs = false
    @State private var kitchen: SharedKitchen?
    /// The server says this Kitchen is for Sous Chefs only.
    @State private var closed = false
    @State private var kitchenFailed = false
    var body: some View {
        KitchenPage {
            if unavailable { SGContentState(title: "Person unavailable", symbol: "person.crop.circle.badge.xmark", message: "Their privacy or relationship may have changed.") }
            else {
                KitchenIdentityPresentation(name: person.displayName, username: person.username, avatarPath: person.avatarPath)
                if let kitchen {
                    KitchenCounts(remakes: kitchen.sousRemakeCount.flatMap { $0 > 0 ? $0 : nil }) {
                        Button { showingSousChefs = true } label: { KitchenSousChefsLabel(count: kitchen.sousChefCount) }
                            .buttonStyle(.plain).accessibilityIdentifier("kitchen-sous-chefs-open")
                    }
                }
                // Already Sous Chefs: nothing here, like My Kitchen (Remove Sous Chef is in the ••• menu).
                if person.relationship != .friends {
                    SousChefButton(person: person, changed: { action, _ in await connected(action) }, failed: { await refresh() })
                        .disabled(busy).padding(.top, SGTheme.Space.small)
                }
            }
        } content: {
            if !unavailable {
                if let kitchen { SharedKitchenContent(person: person, kitchen: kitchen) { socialRoute = .post($0) } }
                else if closed && person.relationship != .blocked { SGLockedKitchenNotice(person: person) }
                else if kitchenFailed {
                    SGLoadFailure("Couldn’t load this Kitchen. Check your connection and retry.", identifier: "shared-kitchen") { Task { await refresh() } }
                } else if person.relationship != .blocked { SGLoadingState(label: "Loading Kitchen") }
                if kitchen != nil { KitchenSharedContent(personID: person.id, open: { socialRoute = .post($0) }) { EmptyView() } }
                if person.relationship != .blocked {
                    SocialReportButton(kind: "profile", targetID: person.id)
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).frame(minHeight: SGTheme.Size.minimumTap)
                }
            }
            if error {
                SGLoadFailure("That didn’t go through. Check your connection and retry.", identifier: "friend-action") { Task { await refresh() } }
            }
        }
        .navigationTitle("Kitchen").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if person.relationship != .blocked && !unavailable {
                Menu {
                    if person.relationship == .friends { Button("Remove Sous Chef", systemImage: "person.badge.minus", role: .destructive) { removing = true } }
                    BlockPersonButton { blocking = true }
                } label: { SGToolbarIcon(symbol: "ellipsis") }
                    .sgUtilityTint()
                    .accessibilityLabel("Sous Chef actions").accessibilityIdentifier("friend-profile-actions")
                    .disabled(busy)
                }
            }
        }
        .navigationDestination(item: $socialRoute) { SocialPostDestination(route: $0) }
        .navigationDestination(isPresented: $showingSousChefs) { KitchenSousChefsView(person: person) }
        .refreshable { await refresh() }.task { if person.relationship != .blocked { await refresh() } }
        .onSocialRefresh { if !busy && person.relationship != .blocked { await refresh() } }
        .onChange(of: phase) { _, next in generation = UUID(); unavailable = true; if next == .active { Task { await refresh() } } }
        .onDisappear { generation = UUID() }
        .confirmationDialog("Remove this Sous Chef?", isPresented: $removing, titleVisibility: .visible) {
            Button("Remove Sous Chef", role: .destructive) { Task { await remove() } }
        } message: { Text("This changes your social relationship only. Private cooking and rankings are unchanged.") }
        .blockPerson(person, isPresented: $blocking, confirms: false) { onChange(); dismiss() }
    }
    private func refresh() async {
        guard let request else { unavailable = true; return }; let token = UUID(); generation = token
        do {
            let page = try JSONDecoder().decode(SocialPeoplePage.self, from: await request("social_people", "profile", .init(peerID: person.id)))
            guard !Task.isCancelled, generation == token else { return }
            guard let latest = page.people.first else { unavailable = true; return }; person = latest; error = false; unavailable = false
            await loadKitchen(token, request)
        } catch is CancellationError { } catch { if generation == token { unavailable = true; self.error = true; onChange() } }
    }
    /// Their Kitchen opens for Sous Chefs, and for anyone while it is Public; the server decides.
    private func loadKitchen(_ token: UUID, _ request: SocialRequest) async {
        do {
            let next = try await SharedKitchen.load(person.id, request: request)
            guard !Task.isCancelled, generation == token else { return }
            kitchen = next; closed = false; kitchenFailed = false
        } catch is CancellationError {} catch {
            guard !Task.isCancelled, generation == token else { return }
            closed = SharedKitchen.isClosed(error); kitchenFailed = !closed
            if closed { kitchen = nil } // A connection problem keeps what was already shown.
        }
    }
    /// After Request, Accept, Decline, Cancel Request or Unblock.
    private func connected(_ action: String) async {
        onChange()
        if ["unblock", "decline", "cancel"].contains(action) { dismiss() } else { await refresh() }
    }
    private func remove() async {
        guard let request else { return }; busy = true; error = false
        defer { busy = false }
        do {
            _ = try await request("social_people", "remove", .init(peerID: person.id))
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
            onChange(); dismiss()
        } catch is CancellationError { } catch { self.error = true; await refresh() }
    }
}

struct SocialFriendsLink: View {
    @Environment(\.socialRequest) private var request
    @Environment(\.scenePhase) private var phase
    @State private var count: Int?
    @State private var hasMore = false
    @State private var generation = UUID()
    var body: some View {
        if request != nil {
            NavigationLink { FriendsView() } label: {
                KitchenSousChefsLabel(count: count, hasMore: hasMore)
            }.buttonStyle(.plain).accessibilityIdentifier("friends-open")
                .task { await load() }.onSocialRefresh { await load() }
                .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
                .onChange(of: phase) { _, next in
                    generation = UUID(); count = nil
                    if next == .active { Task { await load() } }
                }
                .onDisappear { generation = UUID() }
        }
    }
    private func load() async {
        guard let request else { return }; let token = UUID(); generation = token
        do {
            let page = try JSONDecoder().decode(SocialPeoplePage.self, from: await request("social_people", "friends", .init()))
            guard !Task.isCancelled, generation == token else { return }
            count = page.people.count; hasMore = page.nextCursor != nil
        } catch { if generation == token { count = nil } }
    }
}
