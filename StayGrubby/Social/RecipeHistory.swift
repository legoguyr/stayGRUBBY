import SwiftUI
import Supabase
import SwiftData

nonisolated struct RecipeVersion: Codable, Identifiable, Sendable {
    var revision: Int
    var createdAt: Double
    var title: String
    var id: Int { revision }
}
nonisolated struct RecipeHistoryPage: Codable { var versions: [RecipeVersion] }
nonisolated struct RecipeRevisionContent: Codable { var content: RecipeContent; var revision: Int }

struct RecipeHistoryView: View {
    let recipe: Recipe
    let restored: (Recipe) -> Void
    @Environment(\.socialRequest) private var request
    @Environment(\.dismiss) private var dismiss
    @State private var versions: [RecipeVersion] = []
    @State private var selection: RecipeVersion?
    @State private var failed = false
    @State private var loading = false
    @State private var more = true
    /// How many of your cooks used each revision (recorded evidence only; December 10, 2026).
    @State private var cooked: [Int: Int] = [:]
    var body: some View {
        NavigationStack {
            List {
                ForEach(versions) { version in
                    Button { selection = version } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Revision \(version.revision)\(version.revision == recipe.revision ? " · Current" : "")").font(SGTheme.TypeRole.headline)
                            Text(version.title).font(SGTheme.TypeRole.body)
                            if let count = cooked[version.revision] {
                                Label(count == 1 ? "You cooked this revision" : "You cooked this revision \(count) times", systemImage: "fork.knife")
                                    .font(SGTheme.TypeRole.secondary.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent)
                                    .accessibilityIdentifier("recipe-version-cooked-\(version.revision)")
                            }
                            Text(Date(timeIntervalSince1970: version.createdAt), format: .dateTime.month().day().year()).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        }.frame(minHeight: 44)
                    }.accessibilityIdentifier("recipe-version-\(version.revision)")
                }
                if failed { SGLoadFailure("Couldn’t load Recipe History. Your Recipe is unchanged.", identifier: "recipe-history") { Task { await load() } } }
                else if more { SGLoadMore(loading: loading, identifier: "recipe-history-more") { Task { await load() } } }
            }.navigationTitle("Recipe History")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
                .task { await load() }
                .task { cooked = (await RecipeCookIndex.load(recipe.id, request: request)).map(RecipeCookIndex.cooksPerRevision) ?? [:] }
                .navigationDestination(item: $selection) { version in
                    RecipeVersionReader(recipe: recipe, version: version.revision) { next in restored(next); dismiss() }
                }
        }
    }
    private func load() async {
        guard let request, !loading else { return }; loading = true; failed = false; defer { loading = false }
        do {
            var payload = SocialPayload(); payload.recipeID = recipe.id; payload.expectedRevision = versions.last?.revision
            let page = try JSONDecoder().decode(RecipeHistoryPage.self, from: await request("recipes", "history", payload))
            try Task.checkCancellation(); let seen = Set(versions.map(\.revision)); versions += page.versions.filter { !seen.contains($0.revision) }; more = page.versions.count == 50
        } catch is CancellationError {} catch { failed = true }
    }
}
extension RecipeVersion: Hashable {}
private struct RecipeVersionReader: View {
    let recipe: Recipe
    let version: Int
    let restored: (Recipe) -> Void
    @Environment(\.socialRequest) private var request
    @State private var content: RecipeContent?
    @State private var failed = false
    @State private var busy = false
    @State private var confirming = false
    var body: some View {
        FoodPage {
            if let content {
                RecipeCopyPage(content: content, note: version == recipe.revision ? "This is the current revision." : "Revision \(version) of this Recipe. The current one is revision \(recipe.revision).") {
                    if version != recipe.revision {
                        Button { confirming = true } label: { Label("Restore as Current Revision", systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity) }
                            .buttonStyle(SGButtonStyle(prominent: true)).disabled(busy).accessibilityIdentifier("recipe-restore")
                        Text("Restoring creates a new current revision. Earlier revisions and cooked snapshots stay unchanged.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                    }
                } footer: { EmptyView() }
            } else if !failed { SGLoadingState(label: "Loading this revision") }
            if failed { SGLoadFailure("This revision is unavailable or the Recipe changed. Close Recipe History and refresh before retrying.", identifier: "recipe-revision") { Task { await load() } } }
        }.navigationTitle("Recipe").navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .confirmationDialog("Restore Revision \(version)?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Create New Current Revision") { Task { await restore() } }
            }
    }
    private func load() async {
        guard let request else { failed = true; return }; failed = false
        do { content = try JSONDecoder().decode(RecipeRevisionContent.self, from: await request("recipes", "revision", .init(expectedRevision: version, recipeID: recipe.id))).content }
        catch is CancellationError {} catch { failed = true }
    }
    private func restore() async {
        guard let request else { return }; busy = true; defer { busy = false }
        do {
            var payload = SocialPayload(); payload.recipeID = recipe.id; payload.expectedRevision = recipe.revision; payload.sourceRevision = version
            let next = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "restore", payload))
            try Task.checkCancellation(); NotificationCenter.default.post(name: .socialContentChanged, object: nil); restored(next)
        } catch is CancellationError {} catch { failed = true }
    }
}

/// Choose a Dish (Recipe menu, owner, Recipe without a Dish; FOOD_ARCHITECTURE §3.6): relinks an
/// unlinked Recipe through the one shared Dish picker. Only Dishes without a Recipe are offered; the
/// server (`recipes.set_dish`) still refuses a Dish that gained one meanwhile. Nothing is copied or moved.
struct RecipeDishChooser: View {
    let recipe: Recipe
    let linked: (Recipe) -> Void
    @Query(sort: \Dish.name) private var dishes: [Dish]
    @Environment(\.socialRequest) private var request
    @Environment(\.dismiss) private var dismiss
    @State private var taken: Set<UUID>?
    @State private var busy = false
    @State private var failure: String?
    private var available: [Dish] { dishes.filter { !(taken ?? []).contains($0.id) } }
    var body: some View {
        DishSelectionView(dishes: taken == nil ? [] : available, onSelect: { dish in Task { await link(dish) } },
                          onCancel: { dismiss() }, disabled: busy || taken == nil)
            .overlay { if taken == nil && failure == nil { SGLoadingState(label: "Loading your Dishes") } }
            .safeAreaInset(edge: .bottom) {
                if let failure {
                    Text(failure).font(SGTheme.TypeRole.footnote).padding().frame(maxWidth: .infinity)
                        .background(SGTheme.ColorToken.background).accessibilityIdentifier("recipe-choose-dish-error")
                }
            }
            .interactiveDismissDisabled(busy)
            .task { await loadTaken() }
    }
    /// Dishes that already have a Recipe (each Dish has at most one).
    private func loadTaken() async {
        guard let request else { failure = DishRecipeService.message(for: URLError(.notConnectedToInternet)); return }
        do { taken = Set(try await CookbookIndex.load(request: request).compactMap(\.dishID)); failure = nil }
        catch is CancellationError {} catch { failure = DishRecipeService.message(for: error) }
    }
    private func link(_ dish: Dish) async {
        guard let request else { return }; busy = true; defer { busy = false }
        do {
            var payload = SocialPayload(); payload.recipeID = recipe.id; payload.recipeDishID = dish.id
            let next = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "set_dish", payload))
            try Task.checkCancellation()
            guard next.dishID == dish.id else { throw URLError(.cannotParseResponse) }
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
            linked(next); dismiss()
        } catch is CancellationError {} catch {
            failure = (error as? PostgrestError)?.code == "PT409" ? "\(dish.name) already has a Recipe. Choose another Dish." : DishRecipeService.message(for: error)
            await loadTaken()
        }
    }
}
