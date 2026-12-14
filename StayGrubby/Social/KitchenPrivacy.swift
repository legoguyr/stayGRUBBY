import SwiftUI

/// What a visitor who isn't a Sous Chef sees instead of someone's Kitchen content (master UI milestone,
/// November 18, 2026). Only accepted Sous Chefs receive shared posts and Recipes, so this replaces an empty
/// content block and skips the request that could only return nothing. The server still enforces access;
/// this is presentation only.
///
/// Reused later by the public/private account model (`FeatureFlag.accountPrivacyFollows`, backend
/// dependency): a private account shows this to non-followers; a public account shows its public posts.
struct SGLockedKitchenNotice: View {
    let person: SocialPerson
    var body: some View {
        VStack(spacing: SGTheme.Space.small) {
            Image(systemName: "lock.fill").font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(SGTheme.TypeRole.headline).multilineTextAlignment(.center)
            Text(message).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity).padding(SGTheme.Space.large)
        .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine).accessibilityIdentifier("kitchen-locked")
    }
    private var title: String { "\(person.displayName)’s Kitchen is for Sous Chefs" }
    private var message: String {
        switch person.relationship {
        case .outgoing: "Your request is pending. Once accepted, you’ll see the cooks and Recipes they share."
        case .incoming: "Accept their request to see the cooks and Recipes they share."
        default: "Add them as a Sous Chef to see the cooks and Recipes they share. Their rankings and notes stay private."
        }
    }
}

/// Request as Sous Chef from a shared link the viewer can't open (owner request, December 13, 2026).
/// Shown under a post or Recipe "unavailable" state. `profile_link('author')` returns the author's card only
/// when their Kitchen is already findable by username and nobody is blocked; it never returns the content,
/// and the server still decides access. When the server has no answer (older backend, own link, blocked,
/// hidden author or offline) nothing is shown. The request reuses `social_people request`.
struct LinkAuthorRequest: View {
    enum Target: String { case post, recipe }
    let target: Target
    let id: UUID
    @Environment(\.socialRequest) private var request
    @State private var person: SocialPerson?
    @State private var busy = false
    @State private var failed = false
    var body: some View {
        Group {
            if let person, person.relationship != .friends, person.relationship != .blocked {
                VStack(spacing: SGTheme.Space.medium) {
                    SGLockedKitchenNotice(person: person)
                    switch person.relationship {
                    case .none: requestButton("Request as Sous Chef", "request")
                    case .incoming: requestButton("Accept Request", "accept")
                    default: EmptyView()
                    }
                    if failed { Text("This request couldn’t be sent. Check your connection and retry.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary) }
                }.accessibilityIdentifier("link-author-request")
            }
        }.task(id: id) { await load() }
    }
    private func requestButton(_ title: String, _ action: String) -> some View {
        Button(title) { Task { await mutate(action) } }.buttonStyle(SGButtonStyle()).disabled(busy)
            .accessibilityIdentifier("link-author-\(action)")
    }
    private func load() async {
        guard let request else { return }
        do {
            let page = try JSONDecoder().decode(SocialPeoplePage.self, from: await request("profile_link", "author", .init(targetType: target.rawValue, targetID: id)))
            person = page.isOwn == true ? nil : page.people.first
        } catch { person = nil }
    }
    private func mutate(_ action: String) async {
        guard let request, let person else { return }; busy = true; failed = false
        defer { busy = false }
        do {
            _ = try await request("social_people", action, .init(peerID: person.id))
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
            await load()
        } catch is CancellationError { } catch { failed = true }
    }
}

/// One-time notice for accounts that existed before public sharing (owner decision, December 13, 2026):
/// StayGrubby is public, with a one-tap switch to Sous Chefs only (also in Settings → Profile).
/// Shown at the top of The Pass until answered; the answer is remembered per account on this device.
struct PublicSharingNotice: View {
    let identity: SocialIdentity
    var changed: (SocialIdentity) -> Void
    @Environment(\.socialRequest) private var request
    @AppStorage(SocialAudience.answeredKey) private var answered = ""
    @State private var busy = false
    @State private var failed = false
    var body: some View {
        if let username = identity.username, identity.shareAudience == "public", !answered.split(separator: ",").contains(Substring(username)) {
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                Label("StayGrubby is public", systemImage: "globe").font(SGTheme.TypeRole.headline)
                Text("The cooks and Recipes you share now open for anyone on StayGrubby, so links you send just work. The Pass still shows only your Sous Chefs, and your Grub Rank, notes and private Recipes stay private.")
                    .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text("You can change this anytime in Settings → Profile.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                HStack(spacing: SGTheme.Space.small) {
                    Button("Keep Public") { remember(username) }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("public-notice-keep")
                    Button("Sous Chefs Only") { Task { await goPrivate(username) } }.buttonStyle(SGButtonStyle()).accessibilityIdentifier("public-notice-private")
                }.disabled(busy)
                if failed { Text("Couldn’t change it. Check your connection and retry.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary) }
            }
            .padding(SGTheme.Space.medium).frame(maxWidth: .infinity, alignment: .leading)
            .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card, style: .continuous))
            .accessibilityElement(children: .contain).accessibilityIdentifier("public-sharing-notice")
        }
    }
    private func remember(_ username: String) { SocialAudience.markAnswered(username) }
    private func goPrivate(_ username: String) async {
        guard let request else { return }; busy = true; failed = false; defer { busy = false }
        do {
            let next = try await SocialAudience.apply(public: false, displayName: identity.displayName, username: username, request: request)
            changed(next)
        } catch is CancellationError { } catch { failed = true }
    }
}
