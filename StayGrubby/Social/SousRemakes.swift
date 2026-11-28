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
    @Environment(\.socialRequest) private var request
    @State private var count: Int?
    static func text(_ value: Int) -> String { value == 1 ? "1 Sous Remake" : "\(value) Sous Remakes" }
    var body: some View {
        Group {
            if let count, count > 0 {
                Label(Self.text(count), systemImage: "arrow.triangle.2.circlepath")
                    .font(SGTheme.TypeRole.secondary.weight(.medium)).foregroundStyle(.secondary)
                    .accessibilityIdentifier("sous-remakes")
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
