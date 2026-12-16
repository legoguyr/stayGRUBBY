import SwiftUI
import SwiftData
import Supabase

/// Stage F: one Add Recipe flow for Food Bible and Dish Detail (FOOD_ARCHITECTURE §7.1).
/// Dish and Recipe are one Dish, so every path ends with the Recipe on exactly one Dish:
/// - Food Bible: New Dish + Recipe (Paste / Add Manually, then Rank Now or Not Now), or
///   Add to a Ranked Dish (choose a ranked Dish without a Recipe, then Paste / Add Manually).
/// - Dish Detail: Paste / Add Manually, or Use a Food Bible Recipe (its uncooked Dish merges
///   into this Dish's identity). A Dish with no cooks yet also asks Rank It Now? after saving.
/// - Rank a Dish → Add a Recipe (`forCook`): Paste / Add Manually for the Dish being ranked; the saved
///   Recipe goes back to the cook form, which then ranks into that Recipe's Dish.
struct AddRecipeFlow: View {
    enum Context { case library, dish(Dish) }
    let context: Context
    var entries: [CookbookEntry] = []
    var onFinish: () -> Void = {}
    /// Rank a Dish → Add a Recipe: the name typed so far prefills a manual Recipe's title.
    var suggestedTitle = ""
    /// Rank a Dish → Add a Recipe: receives the saved Recipe instead of offering Rank Now (the cook is already being ranked).
    var forCook: ((Recipe) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.socialRequest) private var request
    @Query(sort: \Dish.name) private var dishes: [Dish]
    @State private var target: Dish?
    @State private var choosingDish = false
    @State private var mode: RecipeCreationMode?
    @State private var usingExisting = false
    @State private var saved: Recipe?
    @State private var claim: SocialCookingClaim?
    @State private var list: RankingList?
    @State private var busy = false
    @State private var failed = false
    @State private var collections: [String] = []
    @Environment(\.featureFlags) private var flags

    private var dish: Dish? { if case .dish(let value) = context { return value }; return target }
    private var isLibrary: Bool { if case .library = context { return true }; return false }
    /// Ranked Dishes that do not have a Recipe yet (a Dish has at most one Recipe).
    private var rankedWithoutRecipe: [Dish] {
        let withRecipe = Set(entries.compactMap(\.dishID))
        return dishes.filter { !$0.attempts.isEmpty && !withRecipe.contains($0.id) }
    }

    var body: some View {
        if choosingDish {
            DishSelectionView(dishes: rankedWithoutRecipe, onSelect: { target = $0; choosingDish = false }, onCancel: { choosingDish = false })
        } else {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                        if let saved { rankPrompt(saved) } else if let dish { dishSources(dish) } else { librarySources }
                        if failed { Text("Couldn’t start ranking. Try again from the Recipe.").font(SGTheme.TypeRole.footnote).accessibilityIdentifier("add-recipe-error") }
                    }.padding(SGTheme.Space.readingMargin).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(SGTheme.ColorToken.background)
                .navigationTitle(saved == nil ? "Add Recipe" : "Recipe Saved").navigationBarTitleDisplayMode(.inline)
                .navigationDestination(item: $mode) { mode in composer(mode) }
                .navigationDestination(isPresented: $usingExisting) {
                    if let dish { ExistingRecipePicker(dish: dish) { finish() } }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(saved == nil ? "Cancel" : "Done") { finish() }.disabled(busy).accessibilityIdentifier("add-recipe-done") } }
                .sheet(item: $claim, onDismiss: { finish() }) { claim in
                    if let list { AddCookingView(list: list, dish: localDish(saved), origin: claim) }
                }
            }
        }
    }

    // MARK: Steps

    @ViewBuilder private var librarySources: some View {
        // Food Bible + (Nov 18, 2026): two clear starts. Linking to a ranked Dish is optional and explicit.
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            Text(forCook == nil ? "New Recipe" : "Add a Recipe").font(SGTheme.TypeRole.title).accessibilityAddTraits(.isHeader)
            Text(forCook == nil ? "Keep a recipe, whether you’ve cooked it yet or not." : "Saved to Food Bible, then you rank this cook.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            Button { mode = .manual } label: {
                SGDestinationLabel(title: "Create Manually", subtitle: "Type the ingredients and steps yourself", symbol: "square.and.pencil")
            }.buttonStyle(.plain).accessibilityIdentifier("bible-manual")
            Button { mode = .imported } label: {
                SGDestinationLabel(title: "Create with AI", subtitle: "Paste a recipe; it’s organized for you to review", symbol: "sparkles")
            }.buttonStyle(.plain).accessibilityIdentifier("bible-import")
        }
        if forCook == nil, !rankedWithoutRecipe.isEmpty {
            Button { choosingDish = true } label: {
                Label("For a Dish you’ve ranked…", systemImage: "fork.knife").font(SGTheme.TypeRole.secondary.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(SGTheme.ColorToken.accent).accessibilityIdentifier("bible-ranked-dish")
        }
    }

    @ViewBuilder private func dishSources(_ dish: Dish) -> some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            SGEyebrow(text: "Recipe for")
            Text(dish.name).font(SGTheme.TypeRole.title).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("add-recipe-dish")
            if isLibrary {
                Button("Choose Another Dish") { target = nil; choosingDish = true }.font(SGTheme.TypeRole.body).frame(minHeight: SGTheme.Size.minimumTap)
            }
        }
        sourceButtons(importID: "dish-recipe-import", manualID: "dish-recipe-manual")
        if !isLibrary {
            Button { usingExisting = true } label: {
                SGDestinationLabel(title: "Use a Food Bible Recipe", subtitle: "One you saved but haven’t cooked yet", symbol: "book")
            }.buttonStyle(.plain).accessibilityIdentifier("dish-recipe-existing")
        }
    }

    private func sourceButtons(importID: String, manualID: String) -> some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            Button { mode = .imported } label: {
                VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    Label("Paste Recipe", systemImage: "doc.text").font(SGTheme.TypeRole.headline)
                    Text("Paste a full recipe and organize it for review.").font(SGTheme.TypeRole.body)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(SGTheme.Space.medium)
            }.buttonStyle(SGButtonStyle()).accessibilityIdentifier(importID)
            Button { mode = .manual } label: {
                Label("Add Manually", systemImage: "square.and.pencil").frame(maxWidth: .infinity, alignment: .leading).padding(SGTheme.Space.medium)
            }.buttonStyle(SGButtonStyle()).accessibilityIdentifier(manualID)
        }
    }

    @ViewBuilder private func composer(_ mode: RecipeCreationMode) -> some View {
        if mode == .imported {
            RecipeImportView(dish: dish, done: { self.mode = nil }, onSaved: { recipeSaved($0) })
        } else {
            RecipeEditor(dishID: dish?.id, title: dish?.name ?? suggestedTitle, course: dish?.defaultCategoryCode, cuisine: dish?.cuisineLabel) { recipeSaved($0) }
        }
    }

    /// New Dish + Recipe: offer to rank it now. A Recipe for an existing Dish is finished.
    private func rankPrompt(_ recipe: Recipe) -> some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
            SGEyebrow(text: "Saved to Food Bible")
            Text(localDish(recipe)?.name ?? recipe.content.title).font(SGTheme.TypeRole.title).fixedSize(horizontal: false, vertical: true)
            // Collections belong to the Dish; the Recipe's Dish exists once it's saved (never created just for this).
            if flags.isOn(.dishCollections), localDish(recipe) != nil { DishCollectionsField(labels: $collections) }
            // Owner request (December 16, 2026): every new Recipe asks whether to rank it now.
            Text("Rank it now?").font(SGTheme.TypeRole.headline).accessibilityAddTraits(.isHeader)
            Text("Cooked it already? Place it in your Grub Rank.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            Button { Task { await rankNow(recipe) } } label: { Label("Rank Now", systemImage: "fork.knife").frame(maxWidth: .infinity) }
                .buttonStyle(SGButtonStyle(prominent: true)).disabled(busy).accessibilityIdentifier("rank-prompt-rank")
            Button("Not Now") { finish() }.frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap).disabled(busy).accessibilityIdentifier("rank-prompt-not-now")
        }.accessibilityElement(children: .contain).accessibilityIdentifier("rank-prompt")
    }

    // MARK: Actions

    private func recipeSaved(_ recipe: Recipe) {
        mode = nil
        if let forCook { forCook(recipe); finish() }
        // A new Dish, or a Dish that has no cooks yet, asks Rank It Now?; a ranked Dish is finished.
        else if dish?.attempts.isEmpty ?? true { saved = recipe } else { finish() }
    }
    private func localDish(_ recipe: Recipe?) -> Dish? {
        guard let id = recipe?.dishID else { return nil }
        return dishes.first { $0.id == id }
    }
    private func rankNow(_ recipe: Recipe) async {
        guard let request else { failed = true; return }
        busy = true; defer { busy = false }
        do {
            let next = try await RecipeService.begin(id: recipe.id, reservation: UUID(), request: request)
            try Task.checkCancellation()
            saveCollections(); collections = []
            list = try CookingStore.globalRanking(context: modelContext); failed = false; claim = next
        } catch is CancellationError {} catch { failed = true }
    }
    private func finish() { saveCollections(); onFinish(); dismiss() }
    /// Applies the optional collections to the saved Recipe's Dish (no write when none were chosen).
    private func saveCollections() {
        guard flags.isOn(.dishCollections), !collections.isEmpty, let dish = localDish(saved) else { return }
        try? DishCollectionStore.set(dish.collections + collections, on: dish, context: modelContext)
    }
}

/// Dish Detail → Use a Food Bible Recipe (FOOD_ARCHITECTURE §3.4): the Recipe's Dish and this Dish are
/// the same real-world Dish, so they become one canonical Dish. The Recipe moves to this Dish's identity
/// (content and Recipe History unchanged); if its old Dish was cooked, those cooks move here too with all
/// ranking evidence, photos and provenance (`DishIdentityStore.combine`), and the old identity is removed.
struct ExistingRecipePicker: View {
    let dish: Dish
    let done: () -> Void
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var modelContext
    @Query private var dishes: [Dish]
    @State private var entries: [CookbookEntry] = []
    @State private var query = ""
    @State private var loading = true
    @State private var failure: String?
    @State private var choosing: CookbookEntry?
    @State private var busy = false

    private var candidates: [CookbookEntry] {
        let local = Dictionary(uniqueKeysWithValues: dishes.map { ($0.id, $0) })
        // Recipes on other Dishes (combine) and Recipes without a Dish (Unlinked; relink as-is).
        return entries.filter { entry in
            guard let id = entry.dishID else { return true }
            return id != dish.id && local[id] != nil
        }.filter { CookbookSearch.matches($0.searchableText, query: query) }
            .sorted { $0.recipeTitle.localizedStandardCompare($1.recipeTitle) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SGTheme.Space.small) {
                if loading { SGLoadingState(label: "Loading your Recipes") }
                if !loading && candidates.isEmpty {
                    SGContentState(title: query.isEmpty ? "No other Recipes" : "No matching Recipes", symbol: "book.closed",
                                   message: query.isEmpty ? "Your Food Bible Recipes on other Dishes, or not on a Dish, appear here." : "Try another search.") { EmptyView() }
                }
                ForEach(candidates) { entry in
                    Button { choosing = entry } label: {
                        SGDestinationLabel(title: entry.recipeTitle, subtitle: subtitle(entry), symbol: "book")
                    }.buttonStyle(.plain).disabled(busy).accessibilityIdentifier("existing-recipe-\(entry.recipeID)")
                }
                if let failure { Text(failure).font(SGTheme.TypeRole.footnote).accessibilityIdentifier("existing-recipe-error") }
            }.padding(SGTheme.Space.medium)
        }
        .safeAreaInset(edge: .top) {
            SGSearchField(placeholder: "Search Recipes", text: $query, identifier: "existing-recipe-search")
                .padding(SGTheme.Space.medium).background(SGTheme.ColorToken.background)
        }
        .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
        .navigationTitle("Use a Recipe").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .confirmationDialog("Combine with \(dish.name)?", isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }), titleVisibility: .visible) {
            Button(cooks(choosing) > 0 ? "Combine Dishes" : "Use Recipe") { if let choosing { Task { await use(choosing) } } }.accessibilityIdentifier("existing-recipe-confirm")
        } message: { Text(confirmation(choosing)) }
    }

    private func cooks(_ entry: CookbookEntry?) -> Int {
        guard let id = entry?.dishID else { return 0 }
        return dishes.first { $0.id == id }?.attempts.count ?? 0
    }
    private func subtitle(_ entry: CookbookEntry) -> String {
        let count = cooks(entry)
        let name = entry.dishID.flatMap { id in dishes.first { $0.id == id }?.name }
        if entry.dishID == nil { return "Not on a Dish" }
        return count == 0 ? "Not cooked yet" : "\(name ?? entry.dishTitle) · \(count == 1 ? "1 cook" : "\(count) cooks") — combines into this Dish"
    }
    private func confirmation(_ entry: CookbookEntry?) -> String {
        let count = cooks(entry)
        guard count > 0 else { return "It becomes this Dish’s Recipe. Its content and Recipe History stay the same." }
        return "They’re the same Dish, so they become one: the Recipe and its \(count == 1 ? "cook" : "\(count) cooks") move to \(dish.name), with their rankings, photos and history unchanged. Notes and source are kept."
    }

    private func load() async {
        guard let request else { loading = false; failure = DishRecipeService.message(for: URLError(.notConnectedToInternet)); return }
        loading = true; defer { loading = false }
        do { entries = try await CookbookIndex.load(request: request); failure = nil }
        catch is CancellationError {} catch { failure = DishRecipeService.message(for: error) }
    }
    private func use(_ entry: CookbookEntry) async {
        guard let request else { return }
        busy = true; defer { busy = false }
        do {
            var payload = SocialPayload(); payload.recipeID = entry.recipeID; payload.recipeDishID = dish.id
            let moved = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "set_dish", payload))
            guard moved.dishID == dish.id else { throw URLError(.cannotParseResponse) }
            // One canonical Dish: fold the Recipe's previous Dish identity into this one (cooks, ranking
            // evidence, photos and Dish text move; nothing is dropped), or remove it if it was never cooked.
            if let id = entry.dishID, let old = dishes.first(where: { $0.id == id }) {
                if old.attempts.isEmpty { try DishIdentityStore.removeIfUncooked(id: id, context: modelContext) }
                else { try DishIdentityStore.combine(old, into: dish, context: modelContext) }
            }
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
            done()
        } catch { failure = DishRecipeService.message(for: error) }
    }
}
