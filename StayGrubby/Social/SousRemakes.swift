import SwiftUI

/// Sous Remakes (owner, November 28, 2026): how often other people cooked and saved their own version of
/// your creations. Counted on the server (`api.sous_remakes`) from existing provenance; only your own
/// creations are ever counted for you. `cooks` (distinct people) is kept for future analytics, not shown.
nonisolated struct SousRemakeCount: Codable, Equatable, Sendable { let remakes: Int; let cooks: Int }
nonisolated enum SousRemakeScope: Hashable, Sendable { case mine, dish(UUID), recipe(UUID) }

/// One concise line, "28 Sous Remakes", shown only for a genuine count above zero. A server without the
/// endpoint (before deployment), offline or any failure shows nothing; nothing is estimated or cached.
struct SousRemakesLabel: View {
    let scope: SousRemakeScope
    /// `.tile`: My Kitchen's statistic tile beside Dishes Ranked and Cooks Ranked (owner acceptance,
    /// November 29, 2026); `.line`: one accent line under a Cook or Recipe title.
    /// `.stat`: the Dish page's stats row, always shown ("0", or "—" when the count can't be read).
    enum Style { case line, tile, stat }
    var style: Style = .line
    @Environment(\.socialRequest) private var request
    @State private var count: Int?
    static func text(_ value: Int) -> String { value == 1 ? "1 Sous Remake" : "\(value) Sous Remakes" }
    var body: some View {
        // A real container (not Group): Group hands its modifiers to its children, so with no count yet
        // there was nothing to run `.task` on and the count never loaded (owner acceptance, Nov 29).
        VStack(alignment: .leading, spacing: 0) {
            if style == .stat {
                SGStatTile(value: count.map { "\($0)" } ?? "—", title: "Sous Remakes",
                           accessibilityLabel: count.map(Self.text) ?? "Sous Remakes not available")
                    .accessibilityHint("Times Sous Chefs cooked their own version from your creation")
                    .accessibilityIdentifier("sous-remakes")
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
        .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
    }
    private func load() async {
        guard let request else { count = nil; return }
        var payload = SocialPayload(), action = "mine"
        switch scope {
        case .mine: break
        case .dish(let id): action = "dish"; payload.dishID = id
        case .recipe(let id): action = "recipe"; payload.recipeID = id
        }
        do { count = try JSONDecoder().decode(SousRemakeCount.self, from: await request("sous_remakes", action, payload)).remakes }
        catch is CancellationError {} catch { count = nil }
    }
}
