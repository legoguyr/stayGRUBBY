import SwiftUI

// Shared people and post controls (owner request, December 26, 2026): one connect button, one Block flow, one
// "Cooked with" line, one Hands button and one Sous Chef picker, wherever each appears.

/// Connect with someone: **Request**, **Accept**, or where things stand. `.row` sits beside a person in a list;
/// `.page` is the profile and an unopenable link, where Decline, Cancel Request and Unblock are offered too.
/// Every action is the existing mutual Sous Chef request; the server decides what is allowed.
struct SousChefButton: View {
    enum Style { case row, page }
    let person: SocialPerson
    var style: Style = .page
    var identifier: (_ action: String) -> String = { "friend-action-\($0)" }
    /// After a successful action, with the person as the server now returns them.
    var changed: (_ action: String, SocialPerson?) async -> Void
    /// After a failure (the button has already said so): refresh what is shown.
    var failed: () async -> Void = {}
    @Environment(\.socialRequest) private var request
    @State private var busy = false
    @State private var error = false
    var body: some View {
        Group {
            switch style {
            case .row: row
            case .page:
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: SGTheme.Space.small) { page }
                    VStack(spacing: SGTheme.Space.small) { page }
                }
            }
        }
        .disabled(busy)
        .alert("Couldn’t update your Sous Chefs", isPresented: $error) { Button("OK", role: .cancel) {} } message: { Text("Check your connection and try again.") }
    }
    @ViewBuilder private var row: some View {
        switch person.relationship {
        case .none: button("Request", "request")
        case .incoming: button("Accept", "accept")
        case .outgoing, .friends, .blocked: SousChefStatus(text: person.relationship.label)
        }
    }
    @ViewBuilder private var page: some View {
        switch person.relationship {
        case .none: button("Request", "request")
        case .incoming: button("Accept", "accept"); button("Decline", "decline")
        case .outgoing: button("Cancel Request", "cancel")
        case .friends: EmptyView()
        case .blocked: button("Unblock", "unblock")
        }
    }
    private func button(_ title: String, _ action: String) -> some View {
        Button(title) { Task { await send(action) } }
            .buttonStyle(SGButtonStyle(prominent: ["request", "accept"].contains(action))).fixedSize()
            .accessibilityLabel("\(title) \(person.displayName)")
            .accessibilityHint(action == "request" ? "Asks to be Sous Chefs" : "")
            .accessibilityIdentifier(identifier(action))
    }
    private func send(_ action: String) async {
        guard let request, !busy else { return }
        busy = true; defer { busy = false }
        do {
            let response = try await request("social_people", action, .init(peerID: person.id))
            // A request you sent changes nothing you can see yet; everything else changes The Pass or Tickets.
            if action != "request" { NotificationCenter.default.post(name: .socialContentChanged, object: nil) }
            await changed(action, (try? JSONDecoder().decode(SocialPeoplePage.self, from: response))?.people.first)
        } catch is CancellationError {} catch { self.error = true; await failed() }
    }
}

/// "Requested", "Sous Chef" or "You" where a button would be.
struct SousChefStatus: View {
    let text: String
    var body: some View { Text(text).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize() }
}

/// A person in a list with the connect button beside them. Tapping the person opens their Kitchen.
struct SousChefRow: View {
    let person: SocialPerson
    var isYou = false
    var identifier: String
    var actionIdentifier: (_ action: String) -> String
    var open: () -> Void
    var changed: (_ action: String, SocialPerson?) async -> Void
    var body: some View {
        SGWrapStack(spacing: SGTheme.Space.small) {
            Button(action: open) { SocialPersonLabel(person: person) }
                .buttonStyle(.plain).disabled(isYou).accessibilityIdentifier(identifier)
            if isYou { SousChefStatus(text: "You") }
            else { SousChefButton(person: person, style: .row, identifier: actionIdentifier, changed: changed) }
        }.padding(.vertical, SGTheme.Space.xSmall)
            // Every divider starts at the same edge, whatever the row holds.
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

/// Block, with the same words from a profile and from a post.
private struct BlockPersonModifier: ViewModifier {
    @Binding var isPresented: Bool
    let person: SocialPerson
    let blocked: () -> Void
    @Environment(\.socialRequest) private var request
    @State private var failed = false
    @State private var done = false
    /// Off when the host closes itself after blocking.
    let confirms: Bool
    func body(content: Content) -> some View {
        content
            .confirmationDialog("Block \(person.displayName)?", isPresented: $isPresented, titleVisibility: .visible) {
                Button("Block Person", role: .destructive) { Task { await block() } }
            } message: { Text("You won’t see each other’s posts, Recipes or Kitchens. Your private cooking and rankings are unchanged. Unblock anytime in Settings › Blocked Accounts.") }
            .alert("Couldn’t block \(person.displayName)", isPresented: $failed) { Button("OK", role: .cancel) {} } message: { Text("Check your connection and try again.") }
            // The refresh that hides their content runs when this closes, so the card isn't removed out from under it.
            .alert("\(person.displayName) is blocked", isPresented: $done) {
                Button("OK", role: .cancel) { finish() }
            } message: { Text("Unblock anytime in Settings › Blocked Accounts.") }
    }
    private func finish() { NotificationCenter.default.post(name: .socialContentChanged, object: nil); blocked() }
    private func block() async {
        guard let request else { return }
        do {
            _ = try await request("social_people", "block", .init(peerID: person.id))
            if confirms { done = true } else { finish() }
        } catch is CancellationError {} catch { failed = true }
    }
}
struct ShownPost: Identifiable, Hashable { let id: UUID }
extension View {
    func blockPerson(_ person: SocialPerson, isPresented: Binding<Bool>, confirms: Bool = true, blocked: @escaping () -> Void = {}) -> some View {
        modifier(BlockPersonModifier(isPresented: isPresented, person: person, blocked: blocked, confirms: confirms))
    }
    func deletePostConfirmation(isPresented: Binding<Bool>, delete: @escaping () -> Void) -> some View {
        confirmationDialog("Delete this Post?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Delete Post", role: .destructive, action: delete)
        } message: { Text("This removes the shared post and can’t be undone. Your private cook, photo and ranking stay intact.") }
    }
    /// Someone's post in a sheet, opened from a credit on your own cook.
    func postSheet(_ post: Binding<ShownPost?>) -> some View {
        sheet(item: post) { shown in
            NavigationStack {
                SocialPostDetailView(postID: shown.id)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { post.wrappedValue = nil } } }
            }
        }
    }
    /// Someone's Kitchen in a sheet, opened from their name anywhere.
    func personSheet(_ person: Binding<SocialPerson?>, changed: @escaping () -> Void = {}) -> some View {
        sheet(item: person, onDismiss: changed) { shown in
            NavigationStack {
                FriendProfileView(person: shown, onChange: changed)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { person.wrappedValue = nil } } }
            }
        }
    }
}
/// The menu button that starts `blockPerson`.
struct BlockPersonButton: View {
    var action: () -> Void
    var body: some View { Button("Block", systemImage: "person.crop.circle.badge.xmark", role: .destructive, action: action) }
}

/// "with Alex and Sam" on a post, "Cooked with Alex and Sam" on a cook and a Recipe: tapping opens the person, or, with
/// several, a sheet that slides up from the bottom (owner, December 28, 2026). On your own cook a short menu also
/// takes pending invitations back. Fonts and color come from the host.
struct CookedWithLine: View {
    let line: AttributedString
    let people: [SocialPerson]
    var identifier: String
    /// A post shows up to three small photos before the names.
    var showsAvatars = false
    /// Where an invitation stands, for your own cook ("Invited").
    var states: [UUID: String] = [:]
    var remove: ((SocialPerson) -> Void)? = nil
    var removable: Set<UUID> = []
    var showPerson: (SocialPerson) -> Void
    @Environment(\.accountContentCache) private var cache
    @State private var listing = false
    /// Chosen in the sheet; opened once it has closed, because two sheets can't be up at the same time.
    @State private var chosen: SocialPerson?
    init(line: AttributedString, people: [SocialPerson], identifier: String, showsAvatars: Bool = false, states: [UUID: String] = [:],
         remove: ((SocialPerson) -> Void)? = nil, removable: Set<UUID> = [], showPerson: @escaping (SocialPerson) -> Void) {
        self.line = line; self.people = people; self.identifier = identifier; self.showsAvatars = showsAvatars
        self.states = states; self.remove = remove; self.removable = removable; self.showPerson = showPerson
    }
    init(line: String, people: [SocialPerson], identifier: String, states: [UUID: String] = [:],
         remove: ((SocialPerson) -> Void)? = nil, removable: Set<UUID> = [], showPerson: @escaping (SocialPerson) -> Void) {
        self.init(line: AttributedString(line), people: people, identifier: identifier, states: states, remove: remove, removable: removable, showPerson: showPerson)
    }
    /// Everyone but you: your own name has no Sous Chef page to open.
    private var others: [SocialPerson] {
        let own = cache?.pass.value?.identity.username
        return people.filter { $0.username != own }
    }
    var body: some View {
        if others.isEmpty { label.accessibilityIdentifier(identifier) }
        else if others.count == 1, removable.isEmpty, let person = others.first {
            Button { showPerson(person) } label: { label }.buttonStyle(.plain)
                .accessibilityHint("Opens \(person.displayName)’s Kitchen").accessibilityIdentifier(identifier)
        } else if removable.isEmpty {
            Button { listing = true } label: { label }.buttonStyle(.plain)
                .accessibilityHint("Shows everyone").accessibilityIdentifier(identifier)
                .sheet(isPresented: $listing, onDismiss: {
                    if let person = chosen { chosen = nil; showPerson(person) }
                }) {
                    CookedWithSheet(people: people, ownUsername: cache?.pass.value?.identity.username) { chosen = $0; listing = false }
                }
        } else {
            Menu {
                ForEach(others) { person in
                    if let remove, removable.contains(person.id) {
                        Section(states[person.id] ?? "") {
                            Button(person.displayName, systemImage: "person") { showPerson(person) }
                            Button("Remove invitation for \(person.displayName)", systemImage: "xmark", role: .destructive) { remove(person) }
                        }
                    } else { Button(person.displayName, systemImage: "person") { showPerson(person) } }
                }
            } label: { label }.buttonStyle(.plain).accessibilityIdentifier(identifier)
        }
    }
    private var label: some View {
        Group {
            if showsAvatars {
                SGWrapStack(spacing: SGTheme.Space.xSmall) {
                    HStack(spacing: -SGTheme.Space.xSmall) {
                        ForEach(people.prefix(3)) { person in
                            SocialAvatar(name: person.displayName, path: person.avatarPath, size: 22)
                                .background(SGTheme.ColorToken.background, in: Circle())
                        }
                    }
                    // The whole width, so names wrap where they were measured to and never spill over their neighbors.
                    Text(line).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else { Label { Text(line) } icon: { Image(systemName: "person.2") } }
        }.multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            // On a post the tap area grows downward only, so it never takes the creator's name's taps.
            .padding(.top, showsAvatars ? SGTheme.Space.hairline : 0).padding(.bottom, showsAvatars ? SGTheme.Space.stack : 0)
            .frame(minHeight: showsAvatars ? nil : SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
    }
}

/// Everyone tagged, in a half-height sheet. The same rows as every Sous Chefs list: tap someone to open their
/// Kitchen, or connect with them.
private struct CookedWithSheet: View {
    @State var people: [SocialPerson]
    let ownUsername: String?
    var open: (SocialPerson) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List(people) { person in
                SousChefRow(person: person, isYou: person.username == ownUsername, identifier: "cooked-with-person-\(person.username)",
                            actionIdentifier: { "cooked-with-\($0)-\(person.username)" }, open: { open(person) }) { _, latest in
                    guard let latest, let index = people.firstIndex(where: { $0.id == person.id }) else { return }
                    people[index].relationship = latest.relationship
                }
            }
            .listStyle(.plain).navigationTitle("Cooked with").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("cooked-with-list-done") } }
        }
        // The line's own small gray text must not carry into the sheet.
        .font(SGTheme.TypeRole.reading).foregroundStyle(SGTheme.ColorToken.primaryText)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}

/// 🙌 with its count, on a post and in its comments.
struct HandsButton: View {
    let post: SocialPost
    var identifier: String
    var action: () -> Void
    @Environment(\.sgReduceMotion) private var reduceMotion
    var body: some View {
        let given = post.liked == true, count = post.likeCount ?? 0
        Button(action: action) {
            HStack(spacing: 6) {
                Text("🙌").scaleEffect(given && !reduceMotion ? 1.12 : 1)
                Text(given || count > 0 ? SocialHands.count(count) : "Give Hands").fixedSize()
            }.font(SGTheme.TypeRole.body.weight(.semibold)).frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
        }
        .accessibilityLabel(given ? "Remove Hands, unlike post" : "Give Hands, like this cook")
        .accessibilityValue(SocialHands.count(count)).accessibilityIdentifier(identifier)
    }
}
