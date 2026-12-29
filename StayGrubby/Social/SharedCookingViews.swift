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
    /// Most-tagged Sous Chefs first (owner request, December 19, 2026). The server applies the same Sous Chef
    /// eligibility to both lists.
    @State private var model = SousChefPickerModel(sharesEligibility: true)
    @State private var choosing = false
    @State private var query = ""
    private var previewPeople: [SocialPerson] {
        let tagged = existingPeople.filter { selected.contains($0.id) }
        let ids = Set(tagged.map(\.id))
        return tagged + model.ordered.filter { !ids.contains($0.id) }
    }
    @ScaledMetric(relativeTo: .subheadline) private var personWidth: CGFloat = 76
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
                                    Text(person.displayName).font(SGTheme.TypeRole.secondary).sgLineLimit(1)
                                }.frame(width: personWidth).padding(.vertical, SGTheme.Space.xSmall).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(inRecipe ? "Tag \(person.displayName)" : "Cooked with \(person.displayName)")
                                .accessibilityValue(selected.contains(person.id) ? "Selected" : "Not selected")
                                .accessibilityIdentifier("cooked-with-\(person.id)")
                        }
                    }
                }
            }
            if model.failed { Text("Sous Chefs unavailable. Open to retry.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary) }
        }
        .animation(reduceMotion ? nil : SGTheme.Motion.quick, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
        .task(id: editing ? query : "") { await load() }
        .sheet(isPresented: $choosing) {
            SousChefPicker(title: "Tag a Sous Chef", model: model, query: $query, rowIdentifier: "sous-chef-selection", doneIdentifier: "cooked-with-done",
                           isSelected: { selected.contains($0.id) }, toggle: toggle, load: { await load(after: $0) }, done: { choosing = false }) {
                Section {
                    Text(inRecipe ? "Tag up to eight Sous Chefs in this Recipe. New tags are sent when you save." : editing ? "Add or remove up to eight Sous Chefs. New invitations are sent when you save." : "Invite up to eight Sous Chefs after ranking. They choose whether to add their own cook.")
                        .font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                    DisclosureGroup(inRecipe ? "What tags share" : "What invitations share") {
                        Text(inRecipe ? "They get a Ticket that opens this Recipe and can rank it with the Recipe filled in, keeping its credit. Anyone who can open the Recipe sees the people they already know in it. Your cooks, scores and Private Notes are never shared." : "The people you tag can rank this cook with your details filled in: Dish and Cook Name, description, date, course, cuisine, diet, allergens, tags and source. They also get your photo if you post this cook, and their own copy of its Recipe if you share it; the copy keeps the creator’s credit and can show on their post. Private Notes are never shared. Tagging does not post to The Pass.")
                            .font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("\(selected.count) of 8 selected").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                    .padding().frame(maxWidth: .infinity).background(SGTheme.ColorToken.background)
            }
        }
    }
    private func toggle(_ person: SocialPerson) {
        if selected.contains(person.id) { selected.remove(person.id) }
        else if selected.count < 8 { selected.insert(person.id) }
    }
    private func load(after: String? = nil) async {
        guard let request else { return }
        await model.load(after: after, request: request) { cursor in
            try JSONDecoder().decode(SocialPeoplePage.self, from: await request(editing ? "social_cooking" : "social_people",
                                                                                editing ? "eligible_selection" : "friends",
                                                                                .init(query: editing ? String(query.prefix(50)) : nil, afterUsername: cursor)))
        }
    }
}

/// A tag's own page: for the tagger, who was tagged; for the person tagged, Rank It when the cook isn't posted.
struct SharedCookingEntryView: View {
    let eventID: UUID
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @State private var event: SharedCookingEvent?
    @State private var busy = false
    @State private var failed = false
    @State private var declined = false
    @State private var generation = UUID()
    @State private var ranking = TaggedRankingModel()
    @State private var ranked = false
    @State private var shownPerson: SocialPerson?
    var body: some View {
        Group {
            if failed {
                FoodPage {
                    SGContentState(title: "Cooking activity unavailable", symbol: "wifi.exclamationmark", message: "Your access may have changed or the connection was interrupted.") {
                        Button("Retry") { Task { await load() } }.buttonStyle(SGButtonStyle())
                    }
                }
            } else if declined {
                FoodPage { SGContentState(title: "Tag declined", symbol: "person.2.slash", message: "Nothing was added to your cooking history.") }
            } else if let event { if event.isOwner { ownerPage(event) } else { taggedPage(event) } }
            else { FoodPage { SGLoadingState(label: "Loading cooking activity") } }
        }.navigationTitle("Cooked Together").navigationBarTitleDisplayMode(.inline)
            .task { await load() }.refreshable { await load() }
            .onSocialRefresh { if !busy { await load() } }
            .onChange(of: phase) { _, next in generation = UUID(); event = nil; if next == .active { Task { await load() } } }
            .onDisappear { generation = UUID() }
            // On the container, so a refresh while ranking never closes the form.
            .taggedRanking(ranking) { ranked = hasRanked; Task { await load() } }
            .personSheet($shownPerson)
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
    }

    /// The person a page is about, tappable to their Kitchen.
    @ViewBuilder private func personLine(_ person: SocialPerson, title: String, detail: String, opens: Bool = true) -> some View {
        let line = HStack(spacing: SGTheme.Space.small) {
            SocialAvatar(name: person.displayName, path: person.avatarPath, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(SGTheme.TypeRole.headline).foregroundStyle(SGTheme.ColorToken.primaryText)
                Text(detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            }.multilineTextAlignment(.leading)
        }.frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle()).accessibilityElement(children: .combine)
        if opens { Button { shownPerson = person } label: { line }.buttonStyle(.plain).accessibilityHint("Opens \(person.displayName)’s Kitchen") }
        else { line }
    }

    /// Tagged in a cook that isn't on The Pass (or that this viewer can't open): the same page language as a
    /// post, with Rank It filling in everything the tagger shared (December 23, 2026).
    private func taggedPage(_ event: SharedCookingEvent) -> some View {
        let done = ranked || event.canRank == false
        return FoodPage {
            personLine(event.owner, title: "\(event.owner.displayName) tagged you", detail: "This cook isn’t posted to The Pass")
            eventIdentity(event)
            FoodSummary(facts: facts(event.metadata)) { EmptyView() } actions: {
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
            if let source = FoodSource(event.metadata.source) { SourceSummary(source: source) }
        }
    }
    private func eventIdentity(_ event: SharedCookingEvent) -> some View {
        FoodIdentityBlock(eyebrow: "Cooked Together", title: event.metadata.title ?? "Shared cook", titleIdentifier: "tagged-title") { EmptyView() }
    }
    private func facts(_ metadata: SharedCookingMetadata) -> [String] {
        [metadata.course.flatMap { DishCategory(rawValue: $0)?.label }, metadata.cuisine?.label].compactMap { $0 }
    }
    /// Your own cook, opened from a Ticket: who you tagged and where each invitation stands.
    private func ownerPage(_ event: SharedCookingEvent) -> some View {
        FoodPage {
            eventIdentity(event)
            FoodMetaLine(parts: facts(event.metadata))
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                SGSectionHeader(title: "Cooked with")
                ForEach(event.participants) { participant in
                    Button { shownPerson = participant.person } label: { SocialPersonLabel(person: participant.person, detail: participant.stateLabel) }.buttonStyle(.plain)
                    if participant.canRemove {
                        Button("Remove invitation for \(participant.person.displayName)", role: .destructive) { Task { await remove(participant.person.id) } }
                            .buttonStyle(SGButtonStyle())
                    }
                }
            }
        }
    }
    private var hasRanked: Bool {
        guard let item = ranking.lastItemID else { return false }
        return ((try? context.fetch(FetchDescriptor<CookingAttempt>())) ?? []).contains { $0.rankedItemID == item }
    }

    private func load() async {
        guard !declined else { return }
        guard let request else { return }; let token = UUID(); generation = token; busy = true; failed = false; event = nil
        defer { if generation == token { busy = false } }
        do {
            let next = try JSONDecoder().decode(SharedCookingEvent.self, from: await request("social_cooking", "event", .init(eventID: eventID)))
            guard !Task.isCancelled, generation == token else { return }; event = next
        } catch is CancellationError { } catch { if generation == token { event = nil; failed = true } }
    }
    private func decline() async {
        guard let request else { return }
        do { _ = try await request("social_cooking", "decline", .init(eventID: eventID)); try Task.checkCancellation(); declined = true; NotificationCenter.default.post(name: .socialContentChanged, object: nil) }
        catch is CancellationError { } catch { failed = true }
    }
    private func remove(_ peer: UUID) async {
        guard let request else { return }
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
    @State private var creditPost: ShownPost?
    @State private var removeFailed = false
    var body: some View {
        if request != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let page {
                    ForEach(page.origins) { origin in
                        // Tappable credit to the person it was made from and the first creator.
                        let credits = SocialPostPresentation.remakeCredits(creator: origin.creator, original: origin.original)
                        if origin.kind == "recreated", !credits.isEmpty {
                            RemakeCreditLine(credits: credits, identifierPrefix: "cook", openPost: { creditPost = .init(id: $0) }) { creditPerson = $0 }
                        } else {
                            if origin.kind != "recreated", let creator = origin.creator {
                                CookedWithLine(line: "Cooked with \(creator.displayName)", people: [creator], identifier: "cook-together-with", showPerson: { creditPerson = $0 })
                                    .font(SGTheme.TypeRole.body)
                            } else {
                                Text(origin.kind == "recreated" ? "Original cooking activity unavailable" : "Cooked Together · original activity unavailable")
                                    .font(SGTheme.TypeRole.body)
                            }
                        }
                    }
                    ForEach(page.events.filter { !$0.active.isEmpty }) { event in
                        // The same tappable names as a post and a Recipe; your pending invitations can be taken back here.
                        CookedWithLine(line: SharedCookingEvent.collaboratorLine(event), people: event.active.map(\.person), identifier: "cook-collaborators",
                                       states: Dictionary(uniqueKeysWithValues: event.active.map { ($0.id, $0.stateLabel) }),
                                       remove: { person in Task { await remove(person, from: event) } },
                                       removable: event.isOwner ? Set(event.active.filter(\.canRemove).map(\.id)) : [],
                                       showPerson: { creditPerson = $0 }).font(SGTheme.TypeRole.body)
                    }
                }
                if failed { SGLoadFailure("Couldn’t load who you cooked with.", identifier: "cook-provenance") { Task { await load() } } }
                if includesRecipe { RecipeCookingProvenance(itemID: itemID) }
                SharedCookingPending(itemID: itemID)
            }.task(id: itemID) { await load() }
                .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
                .onChange(of: phase) { _, next in generation = UUID(); page = nil; if next == .active { Task { await load() } } }
                .onDisappear { generation = UUID() }
                .personSheet($creditPerson)
                .postSheet($creditPost)
                .alert("Couldn’t remove the invitation", isPresented: $removeFailed) { Button("OK", role: .cancel) {} } message: { Text("Check your connection and try again.") }
        }
    }
    private func remove(_ person: SocialPerson, from event: SharedCookingEvent) async {
        guard let request else { return }
        do { _ = try await request("social_cooking", "remove", .init(peerID: person.id, eventID: event.id)); await load() }
        catch is CancellationError {} catch { removeFailed = true }
    }
    private func load() async {
        guard let request else { return }; let token = UUID(); generation = token; page = nil; failed = false
        do { let next = try JSONDecoder().decode(CookingProvenancePage.self, from: await request("social_cooking", "own", .init(targetID: itemID))); guard !Task.isCancelled, generation == token else { return }; page = next }
        catch is CancellationError { } catch { if generation == token { failed = true } }
    }
}
