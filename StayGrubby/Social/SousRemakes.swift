import SwiftUI

/// Sous Remakes (owner, November 28, 2026): how often other people cooked and saved their own version of
/// your creations. Counted on the server (`api.sous_remakes`) from existing provenance; only your own
/// creations are ever counted for you. `cooks` (distinct people) is kept for future analytics, not shown.
nonisolated struct SousRemakeCount: Codable, Equatable, Sendable { let remakes: Int; let cooks: Int }
/// `.post`: any post you can see on The Pass — the creator's Sous Remakes of that post's Dish (community
/// count; needs the `post` action, which a server without it rejects, so nothing is shown).
nonisolated enum SousRemakeScope: Hashable, Sendable { case mine, dish(UUID), recipe(UUID), post(UUID) }

/// Recently read counts, kept in memory for one minute so moving between a Dish, its Recipe and a post doesn't
/// re-ask the server (December 9, 2026). Never persisted; any content change clears it.
@MainActor enum SousRemakeCache {
    static let maximumAge: TimeInterval = 60
    private static var values: [SousRemakeScope: (count: Int, at: Date)] = [:]
    static func value(_ scope: SousRemakeScope) -> Int? {
        guard let entry = values[scope], Date().timeIntervalSince(entry.at) < maximumAge else { return nil }
        return entry.count
    }
    static func store(_ count: Int, for scope: SousRemakeScope) { values[scope] = (count, Date()) }
    static func clear() { values.removeAll() }
}

/// One concise line, "28 Sous Remakes", shown only for a genuine count above zero. A server without the
/// endpoint (before deployment), offline or any failure shows nothing; nothing is estimated or stored.
struct SousRemakesLabel: View {
    let scope: SousRemakeScope
    /// `.tile`: My Kitchen's statistic tile beside Dishes Ranked and Cooks Ranked (owner acceptance,
    /// November 29, 2026); `.line`: one accent line under a Cook or Recipe title.
    /// `.stat`: one item in an `SGStatLine` (Dish page, a post on The Pass), shown whenever the count is known.
    enum Style { case line, tile, stat }
    var style: Style = .line
    /// `.stat` only: whether a known count of zero is shown ("0 Sous Remakes" on your own Dish) or hidden (The Pass).
    var showsZero = true
    @Environment(\.socialRequest) private var request
    @State private var count: Int?
    static func text(_ value: Int) -> String { value == 1 ? "1 Sous Remake" : "\(value) Sous Remakes" }
    var body: some View {
        // A real container (not Group): Group hands its modifiers to its children, so with no count yet
        // there was nothing to run `.task` on and the count never loaded (owner acceptance, Nov 29).
        VStack(alignment: .leading, spacing: 0) {
            if style == .stat {
                // An unboxed statistic beside the others; hidden when the count can't be read.
                if let count, count > 0 || showsZero {
                    SGStatItem(stat: SGStat(value: "\(count)", label: count == 1 ? "Sous Remake" : "Sous Remakes",
                                            accessibilityLabel: Self.text(count), identifier: "sous-remakes"))
                        .accessibilityHint("Times Sous Chefs cooked their own version from this creation")
                }
            } else if let count, count > 0 {
                switch style {
                case .line:
                    Label(Self.text(count), systemImage: "frying.pan")
                        .font(SGTheme.TypeRole.secondary.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent)
                        .accessibilityIdentifier("sous-remakes")
                case .tile:
                    VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                        Text(count, format: .number).font(SGTheme.TypeRole.title).monospacedDigit()
                        Text(count == 1 ? "Sous Remake" : "Sous Remakes").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading)
                        .padding(SGTheme.Space.small)
                        .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field, style: .continuous))
                        .accessibilityElement(children: .ignore).accessibilityLabel(Self.text(count))
                        .accessibilityHint("Times Sous Chefs cooked their own version of your Dishes and Recipes")
                        .accessibilityIdentifier("sous-remakes")
                        .padding(.leading, SGTheme.Space.small) // its own gap, so no gap remains when hidden
                case .stat: EmptyView()
                }
            }
        }
        .task(id: scope) { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in SousRemakeCache.clear(); Task { await load() } }
    }
    private func load() async {
        guard let request else { count = nil; return }
        if let cached = SousRemakeCache.value(scope) { count = cached; return }
        var payload = SocialPayload(), action = "mine"
        switch scope {
        case .mine: break
        case .dish(let id): action = "dish"; payload.dishID = id
        case .recipe(let id): action = "recipe"; payload.recipeID = id
        case .post(let id): action = "post"; payload.postID = id
        }
        do {
            let value = try JSONDecoder().decode(SousRemakeCount.self, from: await request("sous_remakes", action, payload)).remakes
            SousRemakeCache.store(value, for: scope); count = value
        }
        catch is CancellationError {} catch { count = nil }
    }
}
