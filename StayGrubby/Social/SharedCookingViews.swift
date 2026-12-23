import SwiftUI
import SwiftData

struct CookedWithSelection: View {
    @Binding var selected: Set<UUID>
    var editing = false
    var existingPeople: [SocialPerson] = []
    /// Tagging in a Recipe (December 23, 2026): the same control, with what a Recipe tag does.
    var inRecipe = false
    @Environment(\.sgReduceMotion) private var reduceMotion
    @Environment(\.socialRequest) private var request
    @State private var people: [SocialPerson] = []
    /// The Sous Chefs you tag most often and most recently, best first (owner request, December 19,
    /// 2026). Empty when you've never tagged anyone or the request fails; the list is then alphabetical.
    @State private var frequent: [SocialPerson] = []
    @State private var frequentLoaded = false
    @State private var loading = false
    @State private var failed = false
    @State private var cursor: String?
    @State private var revision = 0
    @State private var choosing = false
    @State private var query = ""
    @State private var searching = false
    /// Most-tagged Sous Chefs first, then everyone else alphabetically. The server applies the same Sous Chef eligibility to both lists; frequent people show only
    /// once the main list has loaded, so loading, failure and empty states are unchanged.
    private var orderedPeople: [SocialPerson] {
        guard !people.isEmpty else { return [] }
        let ids = Set(frequent.map(\.id))
        return frequent + people.filter { !ids.contains($0.id) }
    }
    private var previewPeople: [SocialPerson] {
        let tagged = existingPeople.filter { selected.contains($0.id) }
        let ids = Set(tagged.map(\.id))
        return tagged + orderedPeople.filter { !ids.contains($0.id) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            Button { choosing = true } label: {
                HStack {
                    Label("Tag a Sous Chef", systemImage: "person.crop.circle.badge.plus")
                    Spacer()
                    if !selected.isEmpty { Text("\(selected.count)").monospacedDigit() }
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }.frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
            }.buttonStyle(SGButtonStyle()).accessibilityIdentifier("cooked-with-open")
            if !previewPeople.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: SGTheme.Space.medium) {
                        ForEach(previewPeople.prefix(8)) { person in
                            Button { toggle(person) } label: {
                                VStack(spacing: SGTheme.Space.xSmall) {
                                    SocialAvatar(name: person.displayName, path: person.avatarPath, size: 48)
                                        .overlay(alignment: .bottomTrailing) {
                                            if selected.contains(person.id) {
                                                Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                                                    .foregroundStyle(SGTheme.ColorToken.onAccent, SGTheme.ColorToken.buttonAccent)
                                            }
                                        }
                                    Text(person.displayName).font(SGTheme.TypeRole.secondary).lineLimit(1)
                                }.frame(width: 76).padding(.vertical, SGTheme.Space.xSmall).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(inRecipe ? "Tag \(person.displayName)" : "Cooked with \(person.displayName)")
                                .accessibilityValue(selected.contains(person.id) ? "Selected" : "Not selected")
                                .accessibilityIdentifier("cooked-with-\(person.id)")
                        }
                    }
                }
            }
            if failed { Text("Sous Chefs unavailable. Open to retry.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary) }
        }
        .animation(reduceMotion ? nil : SGTheme.Motion.quick, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
        .task(id: "\(revision):\(editing ? query : "")") { await load() }
        .sheet(isPresented: $choosing) {
            NavigationStack {
                SGEditorialList {
                    Section {
                        Text(inRecipe ? "Tag up to eight Sous Chefs in this Recipe. New tags are sent when you save." : editing ? "Add or remove up to eight Sous Chefs. New invitations are sent when you save." : "Invite up to eight Sous Chefs after ranking. They choose whether to add their own cook.")
                            .font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                        DisclosureGroup(inRecipe ? "What tags share" : "What invitations share") {
                            Text(inRecipe ? "They get a Ticket that opens this Recipe and can rank it with the Recipe filled in, keeping its credit. Anyone who can open the Recipe sees the people they already know in it. Your cooks, scores and Private Notes are never shared." : "The people you tag can rank this cook with your details filled in: Dish and Cook Name, description, date, course, cuisine, diet, allergens, tags and source. They also get your Recipe if you share it with them, and your photo if you post this cook. Private Notes are never shared. Tagging does not post to The Pass.")
                                .font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if loading { SGLoadingState(label: "Loading Sous Chefs") }
                    if failed { Button("Retry Sous Chefs") { revision += 1 } }
                    ForEach(orderedPeople.filter { query.isEmpty || $0.displayName.localizedCaseInsensitiveContains(query) || $0.username.localizedCaseInsensitiveContains(query) }) { person in
                        SocialPersonSelectionRow(person: person, selected: selected.contains(person.id)) { toggle(person); searching = false }
                            .accessibilityLabel(inRecipe ? "Tag \(person.displayName)" : "Cooked with \(person.displayName)")
                            .accessibilityIdentifier("sous-chef-selection-\(person.id)")
                    }
                    if let cursor { Button("More Sous Chefs") { Task { await load(after: cursor) } }.disabled(loading) }
                    if people.isEmpty && !loading && !failed { Text("Your current Sous Chefs will appear here.").foregroundStyle(.secondary) }
                }
                .searchable(text: $query, isPresented: $searching, prompt: "Search your Sous Chefs")
                .navigationTitle("Tag a Sous Chef").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { choosing = false }.accessibilityIdentifier("cooked-with-done") } }
                .safeAreaInset(edge: .bottom) { Text("\(selected.count) of 8 selected").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).padding().frame(maxWidth: .infinity).background(SGTheme.ColorToken.background) }
            }
        }
    }
    private func toggle(_ person: SocialPerson) {
        if selected.contains(person.id) { selected.remove(person.id) }
        else if selected.count < 8 { selected.insert(person.id) }
    }
    private func load(after: String? = nil) async {
        guard let request else { return }; loading = true; failed = false
        defer { loading = false }
        // Fetched alongside the first page and applied with it, so the list doesn't reorder in place.
        let ranking: Task<Void, Never>? = after == nil && !frequentLoaded ? Task { await loadFrequent() } : nil
        do {
            let response = try await request(editing ? "social_cooking" : "social_people",
                                             editing ? "eligible_selection" : "friends",
                                             .init(query: editing ? String(query.prefix(50)) : nil, afterUsername: after))
            let page = try JSONDecoder().decode(SocialPeoplePage.self, from: response)
            await ranking?.value
            try Task.checkCancellation()
            if after == nil { people = [] }
            let ids = Set(people.map(\.id)); people += page.people.filter { !ids.contains($0.id) }; cursor = page.nextCursor
        } catch is CancellationError { } catch { failed = true; if after == nil { people = [] } }
    }
    /// Ordering only: any failure (including an older server) keeps the alphabetical list.
    private func loadFrequent() async {
        guard let request,
              let data = try? await request("sous_chef_tags", "frequent", .init()),
              let page = try? JSONDecoder().decode(SocialPeoplePage.self, from: data) else { return }
        frequent = page.people; frequentLoaded = true
    }
}

struct SharedCookingEntryView: View {
    var eventID: UUID? = nil
    var postID: UUID? = nil
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @Environment(\.sharedCooking) private var sharedCooking
    @State private var event: SharedCookingEvent?
    @State private var post: SocialPost?
    @State private var claim: SocialCookingClaim?
    @State private var list: RankingList?
    @State private var existing: CookingAttempt?
    @State private var busy = false
    @State private var failed = false
    @State private var declined = false
    @State private var completed = false
    @State private var generation = UUID()
    @State private var ranking = TaggedRankingModel()
    @State private var ranked = false
    var body: some View {
        Group {
            // Make My Version from a post: the same editorial page language as the post itself (owner
            // acceptance, November 29, 2026). Cooked Together invitations keep their list.
            if postID != nil && eventID == nil && !failed { makeMyVersionPage }
            else if let event, !event.isOwner, !failed, !declined { taggedPage(event) }
            else { invitationList }
        }.navigationTitle(eventID == nil ? "Make My Version" : "Cooked Together").navigationBarTitleDisplayMode(.inline)
            .task { await load() }.refreshable { await load() }
            .onSocialRefresh { if !busy { await load() } }
            .onChange(of: phase) { _, next in generation = UUID(); event = nil; post = nil; if next == .active { Task { await load() } } }
            .onDisappear { generation = UUID() }
            .sheet(item: $claim, onDismiss: { Task { await load() } }) { claim in
                if let list { AddCookingView(list: list, origin: claim) }
            }
            // On the container, so a refresh while ranking never closes the form.
            .taggedRanking(ranking) { ranked = hasRanked; Task { await load() } }
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
    }

    @ViewBuilder private var makeMyVersionPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                if let post {
                    if let path = post.photoPath {
                        SocialPhoto(path: path).sgPhotoFrame(.hero).accessibilityIdentifier("remake-photo")
                    }
                    VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                        SGEyebrow(text: "Make My Version")
                        Text(post.title).font(SGTheme.TypeRole.title).fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader).accessibilityIdentifier("remake-title")
                        if let line = SocialPostPresentation.cookLine(post) {
                            Text(line).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        }
                    }
                    HStack(spacing: SGTheme.Space.small) {
                        SocialAvatar(name: post.author.displayName, path: post.author.avatarPath, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Inspired by \(post.author.handle)").font(SGTheme.TypeRole.headline)
                            Text("\(post.author.displayName) gets the credit on your cook").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        }
                    }.frame(minHeight: SGTheme.Size.minimumTap).accessibilityElement(children: .combine)
                    if post.recipeID != nil {
                        NavigationLink { SharedRecipeView(postID: post.id) } label: { SocialRecipeLinkLabel(subtitle: "Cook from \(post.author.displayName)’s Recipe") }
                            .buttonStyle(.plain).accessibilityIdentifier("remake-view-recipe")
                    }
                    if let existing {
                        NavigationLink { AttemptDetailView(attempt: existing) } label: {
                            Label("View My Version", systemImage: "fork.knife").frame(maxWidth: .infinity)
                        }.buttonStyle(SGButtonStyle()).accessibilityIdentifier("remake-view-mine")
                    } else if completed {
                        Text("Already added to your cooking. It appears here once your account finishes restoring.")
                            .font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                    } else if !post.isAuthor {
                        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                            remakeStep("frying.pan", "Cook it your way")
                            remakeStep("list.number", "Rank it in your own Grub Rank")
                            remakeStep("lock", "Their score, notes and photos are never copied")
                        }
                        Button { Task { await begin() } } label: {
                            Label("Make My Version", systemImage: "frying.pan").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SGButtonStyle(prominent: true, prominentColor: SGTheme.ColorToken.buttonAccent))
                        .accessibilityIdentifier("shared-begin").disabled(busy)
                    }
                } else if busy {
                    SGLoadingState(label: "Opening the post").frame(maxWidth: .infinity).padding(.top, SGTheme.Space.xLarge)
                }
            }
            .frame(maxWidth: SGTheme.Size.contentMaximum)
            .padding(.horizontal, SGTheme.Space.medium).padding(.bottom, SGTheme.Space.xLarge)
            .frame(maxWidth: .infinity)
        }
        .background(SGTheme.ColorToken.background)
    }

    /// Tagged in a cook that isn't on The Pass (or that this viewer can't open): the same page language as a
    /// post, with Rank It filling in everything the tagger shared (December 23, 2026).
    private func taggedPage(_ event: SharedCookingEvent) -> some View {
        let done = ranked || event.canRank == false
        return ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    SGEyebrow(text: "Cooked Together")
                    Text(event.metadata.title ?? "Shared cook").font(SGTheme.TypeRole.title).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("tagged-title")
                }
                HStack(spacing: SGTheme.Space.small) {
                    SocialAvatar(name: event.owner.displayName, path: event.owner.avatarPath, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(event.owner.displayName) tagged you").font(SGTheme.TypeRole.headline)
                        Text("This cook isn’t posted to The Pass").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    }
                }.frame(minHeight: SGTheme.Size.minimumTap).accessibilityElement(children: .combine)
                RankItButton(tag: .cook(eventID: event.id), creator: event.owner, model: ranking, title: done ? "View My Cook" : "Rank It")
                    .accessibilityIdentifier("shared-begin")
                if !done {
                    Text("Opens with \(event.owner.displayName)’s details filled in. Change anything you like; saving shows you two cooked together.")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    Button("Decline Tag") { Task { await decline() } }.font(SGTheme.TypeRole.secondary).buttonStyle(.borderless)
                        .frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap)
                        .accessibilityIdentifier("shared-decline").disabled(busy)
                }
            }
            .frame(maxWidth: SGTheme.Size.contentMaximum, alignment: .leading)
            .padding(SGTheme.Space.medium).frame(maxWidth: .infinity)
        }
        .background(SGTheme.ColorToken.background)
    }
    private var hasRanked: Bool {
        guard let item = ranking.lastItemID else { return false }
        return ((try? context.fetch(FetchDescriptor<CookingAttempt>())) ?? []).contains { $0.rankedItemID == item }
    }

    private func remakeStep(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).font(SGTheme.TypeRole.body) } icon: {
            Image(systemName: symbol).foregroundStyle(SGTheme.ColorToken.accent).frame(width: 24)
        }
    }

    private var invitationList: some View {
        SGEditorialList {
            if failed {
                SGContentState(title: "Cooking activity unavailable", symbol: "wifi.exclamationmark", message: "Your access may have changed or the connection was interrupted.")
                Button("Retry") { Task { await load() } }
            } else if declined { Text("Invitation declined. Nothing was added to your cooking history.") }
            else {
                if busy { SGLoadingState(label: "Loading cooking activity") }
                if let event {
                    Text(event.metadata.title ?? "Cooked Together").font(.title2.bold())
                    Label(event.owner.displayName, systemImage: "person.2")
                    ForEach(event.participants) { participant in
                        HStack {
                            SocialAvatar(name: participant.person.displayName, path: participant.person.avatarPath, size: 32)
                            Text(participant.person.displayName); Spacer(); Text(stateLabel(participant.state)).foregroundStyle(.secondary)
                        }
                        if event.isOwner && ["pending", "joining"].contains(participant.state) {
                            Button("Remove invitation for \(participant.person.displayName)", role: .destructive) { Task { await remove(participant.person.id) } }
                        }
                    }
                }
                if let post {
                    Text(post.title).font(.title2.bold()); Text("Your own version of \(post.author.displayName)’s cook")
                    if post.recipeID != nil { NavigationLink("View Recipe") { SharedRecipeView(postID: post.id) } }
                }
                if let existing {
                    NavigationLink("View my saved cook") { AttemptDetailView(attempt: existing) }
                } else if completed { Text("Already added to your cooking. Let your account finish restoring to see it here.") }
                else if event == nil && post != nil {
                    Text("Cook it your way and rank it in your own Grub Rank. \(post?.author.displayName ?? "The original cook") gets the credit; their score, notes and photos are never copied.")
                    Button("Make My Version") { Task { await begin() } }.accessibilityIdentifier("shared-begin").disabled(busy)
                }
            }
        }
    }
    private func stateLabel(_ state: String) -> String {
        switch state { case "pending": "Invited"; case "joining": "Reviewing"; case "joined": "Joined"; case "declined": "Declined"; default: "Removed" }
    }
    private func load() async {
        guard !declined else { return }
        guard let request else { return }; let token = UUID(); generation = token; busy = true; failed = false; event = nil; post = nil
        defer { if generation == token { busy = false } }
        do {
            list = try CookingStore.globalRanking(context: context)
            if let eventID {
                let next = try JSONDecoder().decode(SharedCookingEvent.self, from: await request("social_cooking", "event", .init(eventID: eventID)))
                guard !Task.isCancelled, generation == token else { return }; event = next
            } else if let postID {
                let next = try JSONDecoder().decode(SocialPostsPage.self, from: await request("social_feed", "post", .init(postID: postID))).posts.first
                guard !Task.isCancelled, generation == token else { return }; post = next
            }
        } catch is CancellationError { } catch { if generation == token { event = nil; post = nil; failed = true } }
    }
    private func begin() async {
        guard let request else { return }; busy = true
        defer { busy = false }
        do {
            let next = try JSONDecoder().decode(SocialCookingClaim.self, from: await request("social_cooking", eventID == nil ? "recreate" : "claim", .init(postID: postID, eventID: eventID)))
            try Task.checkCancellation()
            existing = try context.fetch(FetchDescriptor<CookingAttempt>()).first { $0.rankedItemID == next.itemID }
            if existing != nil || next.completed {
                completed = true
                if existing != nil && !next.completed {
                    try sharedCooking?.record(itemID: next.itemID, participants: [], originID: next.id, recipeOriginID: next.recipeOriginID)
                    sharedCooking?.retry()
                }
            }
            else { claim = next }
        } catch is CancellationError { } catch { failed = true }
    }
    private func decline() async {
        guard let request, let eventID else { return }
        do { _ = try await request("social_cooking", "decline", .init(eventID: eventID)); try Task.checkCancellation(); declined = true; NotificationCenter.default.post(name: .socialContentChanged, object: nil) }
        catch is CancellationError { } catch { failed = true }
    }
    private func remove(_ peer: UUID) async {
        guard let request, let eventID else { return }
        do { _ = try await request("social_cooking", "remove", .init(peerID: peer, eventID: eventID)); await load() }
        catch is CancellationError { } catch { failed = true }
    }
}

struct CookingProvenanceView: View {
    let itemID: UUID
    var includesRecipe = true
    @Environment(\.socialRequest) private var request
    @Environment(\.scenePhase) private var phase
    @State private var page: CookingProvenancePage?
    @State private var failed = false
    @State private var generation = UUID()
    @State private var creditPerson: SocialPerson?
    var body: some View {
        if request != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let page {
                    ForEach(page.origins) { origin in
                        // Tappable credit to the original cook (Make My Version, November 28, 2026).
                        if origin.kind == "recreated", let creator = origin.creator {
                            Button { creditPerson = creator } label: {
                                Label("Inspired by \(creator.handle)", systemImage: "person.crop.circle").font(SGTheme.TypeRole.body)
                                    .frame(minHeight: SGTheme.Size.minimumTap, alignment: .leading)
                            }.buttonStyle(.plain).foregroundStyle(SGTheme.ColorToken.accent).accessibilityIdentifier("cook-inspired-by")
                        } else {
                            Text(origin.kind == "recreated" ? "Original cooking activity unavailable" : origin.creator.map { "Cooked with \($0.displayName)" } ?? "Cooked Together · original activity unavailable")
                                .font(SGTheme.TypeRole.body)
                        }
                    }
                    ForEach(page.events) { event in
                        NavigationLink(SharedCookingEvent.collaboratorLine(event)) { SharedCookingEntryView(eventID: event.id) }
                            .accessibilityIdentifier("cook-collaborators")
                    }
                }
                if failed { Button("Retry cooking provenance") { Task { await load() } }.font(SGTheme.TypeRole.footnote) }
                if includesRecipe { RecipeCookingProvenance(itemID: itemID) }
                SharedCookingPending(itemID: itemID)
            }.task(id: itemID) { await load() }
                .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
                .onChange(of: phase) { _, next in generation = UUID(); page = nil; if next == .active { Task { await load() } } }
                .onDisappear { generation = UUID() }
                .sheet(item: $creditPerson) { person in
                    NavigationStack {
                        FriendProfileView(person: person) {}
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { creditPerson = nil } } }
                    }
                }
        }
    }
    private func load() async {
        guard let request else { return }; let token = UUID(); generation = token; page = nil; failed = false
        do { let next = try JSONDecoder().decode(CookingProvenancePage.self, from: await request("social_cooking", "own", .init(targetID: itemID))); guard !Task.isCancelled, generation == token else { return }; page = next }
        catch is CancellationError { } catch { if generation == token { failed = true } }
    }
}
