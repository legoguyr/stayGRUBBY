import SwiftUI

/// Sous Chefs tagged in a Recipe (owner request, December 23, 2026). A cook tag belongs to a cook; a Recipe can
/// be tagged before anyone cooks it, so it keeps its own list on the server (`api.recipe_tags`). Only the owner
/// tags, only current Sous Chefs, only while the Recipe is shared.
nonisolated struct RecipeTagsPage: Codable, Sendable { let people: [SocialPerson] }

@MainActor enum RecipeTags {
    static func load(_ recipeID: UUID, request: SocialRequest) async throws -> [SocialPerson] {
        try JSONDecoder().decode(RecipeTagsPage.self, from: await request("recipe_tags", "get", .init(recipeID: recipeID))).people
    }
    static func save(_ people: Set<UUID>, recipeID: UUID, request: SocialRequest) async throws {
        var payload = SocialPayload(confirmed: true)
        payload.recipeID = recipeID; payload.participantIDs = people.sorted { $0.uuidString < $1.uuidString }
        _ = try await request("recipe_tags", "set", payload)
    }
    static func line(_ people: [SocialPerson]) -> String? {
        people.isEmpty ? nil : "With " + ListFormatter.localizedString(byJoining: people.map(\.displayName))
    }
}

/// The Recipe page's quiet "With Alex and Sam" line. Nothing shows without tags or if they can't load.
struct RecipeTaggedLine: View {
    let recipe: Recipe
    @Environment(\.socialRequest) private var request
    @State private var people: [SocialPerson] = []
    @State private var person: SocialPerson?
    var body: some View {
        // A container that always exists, so the load runs before there is anything to show.
        VStack(alignment: .leading, spacing: 0) {
            if let line = RecipeTags.line(people) {
                Menu {
                    ForEach(people) { tagged in Button(tagged.displayName) { person = tagged } }
                } label: {
                    Label(line, systemImage: "person.2").font(SGTheme.TypeRole.body).multilineTextAlignment(.leading)
                        .frame(minHeight: SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
                }.foregroundStyle(SGTheme.ColorToken.primaryText).accessibilityIdentifier("recipe-tagged")
            } else { Color.clear.frame(height: 0).accessibilityHidden(true) }
        }
        .task(id: "\(recipe.id)/\(recipe.revision)/\(recipe.visibility)") { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await load() } }
        .sheet(item: $person) { person in
            NavigationStack {
                FriendProfileView(person: person) {}
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { self.person = nil } } }
            }
        }
    }
    private func load() async {
        guard let request, recipe.visibility == "friends" else { people = []; return }
        guard let next = try? await RecipeTags.load(recipe.id, request: request), !Task.isCancelled else { return }
        people = next
    }
}
