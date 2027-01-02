import SwiftUI
import SwiftData

/// The two lenses of one Dish (FOOD_ARCHITECTURE §3; Connected UI Phase 1, November 15, 2026). `ranking` is
/// the Dish: the shown cook, statistics, actions, every cook and Variations (final pre-release consolidation,
/// December 10, 2026: the short-lived Cooks tab is folded back in). `recipe` is the shared Recipe reader and
/// appears only when there is a Recipe.
enum DishTab: String, CaseIterable, Identifiable, Hashable {
    case ranking, recipe
    var id: String { rawValue }
    var title: String { switch self { case .ranking: "Dish"; case .recipe: "Recipe" } }
    var navigationTitle: String { switch self { case .ranking: "Dish Details"; case .recipe: "Recipe" } }
}

/// The canonical Dish page: one header (photo, Dish name, score and rank) over **Dish & Ranking** and
/// **Recipe** tabs. Both tabs read state the page already holds, so switching is immediate and makes
/// no request; the Dish's Recipe is fetched once per page (and on explicit refresh/changes).
/// Works for a cooked Dish (opened from a cook) and a Recipe-only Dish (opened from Food Bible).
struct DishView: View {
    let dish: Dish?
    var cook: CookingAttempt? = nil
    @State private var tab: DishTab
    @Environment(\.recipeIntake) private var intake
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @Environment(\.socialRequest) private var request
    @Environment(\.scenePhase) private var phase
    @Environment(\.returnToRankings) private var returnToRankings
    @Environment(\.accountContentCache) private var cache
    @Environment(\.socialMedia) private var media
    @Environment(\.featureFlags) private var flags
    @State private var recipe = RecipeReaderModel()
    @State private var separating = false
    @State private var separated = false
    @State private var combining: CombineDishesRequest?
    @State private var editingCollections = false
    @State private var sharingSocial = false
    @State private var editing = false
    @State private var editingDishText = false
    @State private var reranking = false
    @State private var addingVersion = false
    @State private var versionFinalized = false
    @State private var addingRecipe = false
    @State private var deleting = false
    @State private var deletingDish = false
    @State private var dishDeletionFailed = false
    @State private var working = false
    /// The cook or Dish is gone and this page is closing: nothing here may read it again.
    @State private var removed = false
    @State private var error: String?

    init(dish: Dish?, cook: CookingAttempt? = nil, tab: DishTab = .ranking) {
        self.dish = dish ?? cook?.dish; self.cook = cook
        _tab = State(initialValue: tab)
    }
    /// The cook shown on Dish & Ranking: the one opened, else the Dish's best-ranked cook.
    private var shownCook: CookingAttempt? {
        if let cook { return cook }
        guard let attempts = dish?.attempts, !attempts.isEmpty else { return nil }
        // Opened from a Recipe (Food Bible): lead with the cook made from that Recipe, never another
        // cook's photo and name, so the Recipe reads as this Dish's (Nov 18 owner report).
        if let linked = recipe.recipe?.linkedAttemptID, let made = attempts.first(where: { $0.id == linked }) { return made }
        func position(_ attempt: CookingAttempt) -> Int {
            guard let item = attempt.rankedItem, let ordered = item.list?.orderedItems else { return .max }
            return ordered.firstIndex { $0.id == item.id } ?? .max
        }
        return attempts.min { position($0) < position($1) }
    }
    private var dishName: String { dish?.name ?? cook?.displayName ?? "Dish" }
    /// Recipe appears once there is a Recipe to read (UX pass, November 29, 2026): a Dish without one shows a
    /// single Add Recipe row instead of an empty tab, and no slider.
    private var tabs: [DishTab] {
        recipe.recipe != nil || recipe.failed || tab == .recipe ? [.ranking, .recipe] : [.ranking]
    }

    var body: some View {
        ScrollView {
            // The Dish | Recipe slider sits directly under the photo and pins under the navigation bar once the
            // page scrolls (owner steer, December 10, 2026; replaces the December 9 slider pinned from the start).
            LazyVStack(alignment: .leading, spacing: SGTheme.Space.large, pinnedViews: [.sectionHeaders]) {
                heroPhoto
                Section {
                    identity
                    // Rank a Dish → Recipe box: a Recipe not reviewed yet, or text still to finish (December 16, 2026).
                    if let dish, let pending = intake?.pending(dishID: dish.id) { RecipeIntakeCard(id: pending.id, onDishPage: true) }
                    switch tab {
                    case .ranking: DishOverviewTab(dish: dish, cook: shownCook, recipe: recipe,
                                                   addRecipe: { addingRecipe = true }, cookAgain: { addingVersion = true },
                                                   separateCooks: (dish?.attempts.count ?? 0) > 1 ? { separating = true } : nil,
                                                   editVariations: flags.isOn(.dishCollections) && dish != nil ? { editingCollections = true } : nil)
                    case .recipe: recipeTab
                    }
                } header: { tabSlider }
            }
            .foodPageColumn()
        }
        .background(SGTheme.ColorToken.background)
        .disabled(working)
        .navigationTitle(tab.navigationTitle).navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            // Edit Dish and Edit Recipe sit together at the top of ⋯ on both tabs (owner steer, December 10, 2026).
            if tab == .recipe { RecipeReaderToolbar(model: recipe, editDish: shownCook == nil ? nil : { editing = true }) }
            else if let shownCook {
                // Edit, Re-rank, Post, notes, Variations, Separate and Delete for the shown cook.
                ToolbarItemGroup(placement: .topBarTrailing) {
                    DishActions(editCook: { editing = true }, rerank: { reranking = true },
                                shareWithSousChefs: request == nil ? nil : { sharingSocial = true },
                                editDishText: { editingDishText = true },
                                separateCooks: (dish?.attempts.count ?? 0) > 1 ? { separating = true } : nil,
                                combine: dish.map { kept in { combining = CombineDishesRequest(preselected: [kept.id], keep: kept.id) } },
                                editCollections: flags.isOn(.dishCollections) && dish != nil ? { editingCollections = true } : nil,
                                delete: (dish?.attempts.count ?? 0) > 1 ? { deleting = true } : nil,
                                deleteDish: dish == nil ? nil : { deletingDish = true },
                                editRecipe: recipe.recipe.flatMap { owned in owned.isOwner ? { recipe.management = .edit(owned) } : nil },
                                addRecipe: recipe.loaded && recipe.recipe == nil && dish != nil ? { addingRecipe = true } : nil)
                }.sgIndependentToolbarBackground()
            }
        }
        .task(id: dish?.id) { await loadRecipe(onlyIfStale: true) }
        .refreshable { await loadRecipe() }
        .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in Task { await loadRecipe() } }
        .onChange(of: phase) { _, next in recipe.cancelPending(); if next == .active { Task { await loadRecipe(onlyIfStale: true) } } }
        .onChange(of: recipe.deleted) { _, deleted in
            // Deleting a Recipe never deletes the Dish; an uncooked Dish page closes, a cooked one shows Add Recipe.
            if deleted, (dish?.attempts.isEmpty ?? true) { dismiss() } else if deleted { recipe.deleted = false; tab = .ranking }
        }
        .onChange(of: tabs) { _, shown in if !shown.contains(tab) { tab = .ranking } }
        .onDisappear { recipe.cancelPending() }
        .recipeReaderPresentation(recipe, relatedDish: dish) { await loadRecipe() }
        .sheet(isPresented: $addingRecipe, onDismiss: { Task { await loadRecipe() } }) { if let dish { AddRecipeFlow(context: .dish(dish)) } }
        .sheet(isPresented: $sharingSocial) { if let shownCook { SocialPostComposer(attempt: shownCook, close: { sharingSocial = false }) } }
        .sheet(isPresented: $editingDishText) { if let dish { DishTextEditor(dish: dish) } }
        .sheet(isPresented: $editingCollections) { if let dish { DishCollectionsEditor(dish: dish) } }
        .combineDishes($combining)
        // The cook now belongs to another Dish, so this page (of the original Dish) closes.
        .sheet(isPresented: $separating, onDismiss: { if separated { dismiss() } }) {
            if let dish {
                SeparateCooksSheet(dish: dish, recipeCookID: recipe.recipe?.linkedAttemptID, recipeTitle: recipe.recipe?.content.title) { moved in
                    // This page was opened for a cook that now belongs to another Dish: close it.
                    if let cook, moved.contains(cook.id) { separated = true }
                }
            }
        }
        .sheet(isPresented: $editing) { if let shownCook { EditCookingView(attempt: shownCook, title: "Edit Dish") } }
        .sheet(isPresented: $reranking) { if let shownCook { ReRankView(attempt: shownCook) } }
        .sheet(isPresented: $addingVersion, onDismiss: {
            if versionFinalized { versionFinalized = false; returnToRankings() }
        }) {
            if let list = shownCook?.rankedItem?.list, let dish {
                CookAgainFlow(list: list, dish: dish, knownRecipe: recipe.recipe, knownRecipes: recipe.dishRecipes, recipeKnown: recipe.loaded, onResultClose: { versionFinalized = true })
            }
        }
        .alert("Delete this Cook?", isPresented: $deleting) {
            Button("Delete Cook", role: .destructive) { deleteCook() }
            Button("Cancel", role: .cancel) { }
        } message: { Text(DeletionCopy.cook(signedIn: request != nil)) }
        .alert("Delete “\(dishName)”?", isPresented: $deletingDish) {
            Button("Delete Dish", role: .destructive) { Task { await deleteDish() } }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(DeletionCopy.dish(cooks: dish?.attempts.count ?? 1, hasRecipe: recipe.loaded && !recipe.failed ? recipe.recipe != nil : nil,
                                   recoverable: flags.isOn(.recipeRecovery), signedIn: request != nil))
        }
        .alert("Couldn’t delete the Dish", isPresented: $dishDeletionFailed) { Button("OK") { } } message: { Text(DeletionCopy.recipeFailure) }
        .alert("Couldn't save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
        .deferRemoteCookingUpdates()
    }

    /// One header photo for the whole page: switching tabs never changes it (MVP stabilization,
    /// November 16, 2026). Opened from a cook, that cook's photo leads; otherwise the Dish's photo is its
    /// Recipe's own photo, else the Dish's representative cook photo — the same rule as its Food Bible
    /// card. Every option is an existing stored asset shown by reference, never a copy.
    @ViewBuilder private var heroPhoto: some View {
        if let media = cook?.primaryImage {
            FoodHero(photo: .cook(media), name: dishName)
        } else if let value = recipe.recipe {
            // Exactly the Food Bible card's photo: the Recipe's own photo, else its linked/representative cook's.
            FoodHero(photo: .recipe(RecipePhoto(id: value.content.photoID, dish: dish, name: dishName, cook: linkedCook(value), exactCookLink: value.linkedAttemptID != nil)),
                     name: dishName, identifier: "recipe-hero")
        } else if let media = dish?.cookbookRepresentativeCook?.primaryImage ?? shownCook?.primaryImage {
            FoodHero(photo: .cook(media), name: dishName)
        } else {
            FoodHero(photo: .cook(nil), name: dishName)
        }
    }

    /// One slider for Dish · Recipe on every route (Grub Rank, Food Bible, My Kitchen), so the destinations
    /// never need their own buttons in the page. Opaque, edge to edge, so content never shows through once pinned.
    @ViewBuilder private var tabSlider: some View {
        if tabs.count > 1 {
            Picker("Dish view", selection: $tab) {
                ForEach(tabs) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).accessibilityIdentifier("dish-tabs")
                .padding(.vertical, SGTheme.Space.xSmall)
                .frame(maxWidth: .infinity)
                .background(SGTheme.ColorToken.background.padding(.horizontal, -SGTheme.Space.medium))
        }
    }

    /// Dish name, the shown cook and its score and rank — the same on both tabs.
    @ViewBuilder private var identity: some View {
        if let shownCook {
            DishIdentityHeader(attempt: shownCook)
        }
        else {
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                SGEyebrow(text: "Not cooked yet").accessibilityIdentifier("dish-not-cooked")
                Text(dishName).font(SGTheme.TypeRole.hero).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("dish-title")
            }
        }
    }

    @ViewBuilder private var recipeTab: some View {
        if let value = recipe.recipe {
            // The Dish and its cooks are the slider's other tabs; the reader repeats no "Dish details" row.
            if recipe.failed {
                // Same offline contract as the standalone reader: the owner's last-opened Recipe stays readable.
                Text("Offline. Showing your previously opened Recipe. Changes need a connection to save.")
                    .font(SGTheme.TypeRole.body).accessibilityIdentifier("recipe-error")
            }
            if recipe.dishRecipes.count > 1 { recipeChoices(selected: value) }
            RecipeReaderContent(model: recipe, recipe: value, relatedDish: dish, linkedCook: linkedCook(value), showsHeader: false)
        } else if recipe.failed {
            SGContentState(title: "Recipe unavailable", symbol: "wifi.exclamationmark", message: "Recipes need a connection. Your Dish and ranking are unchanged.") {
                Button("Retry") { Task { await loadRecipe() } }.buttonStyle(SGButtonStyle())
            }.accessibilityIdentifier("dish-recipe-error")
        } else if recipe.loaded {
            SGContentState(title: "No Recipe yet", symbol: "book.closed", message: "Add how you make \(dishName): write it, paste it or use one of your Recipes.") {
                Button("Link a Recipe") { addingRecipe = true }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("dish-link-recipe")
            }
        } else {
            SGLoadingState(label: "Opening the Recipe").frame(maxWidth: .infinity)
        }
    }

    private func linkedCook(_ value: Recipe) -> CookingAttempt? { value.linkedAttemptID.flatMap { id in dish?.attempts.first { $0.id == id } } }

    /// The Dish's Recipe: shown at once from the account cache when known, then refreshed in the
    /// background only when stale or after a change (`onlyIfStale` false: pull to refresh, edits, links).
    /// Recipes per cook (DISH_ORGANIZATION_PLAN §4a): a Dish whose cooks were made from different Recipes lists them
    /// here; the tab opens on the shown cook's Recipe. Each choice says how many of this Dish's cooks use it.
    private func recipeChoices(selected: Recipe) -> some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            Text("\(recipe.dishRecipes.count) Recipes for this Dish").font(SGTheme.TypeRole.secondary)
                .foregroundStyle(SGTheme.ColorToken.subdued)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: SGTheme.Space.xSmall) {
                    ForEach(recipe.dishRecipes, id: \.id) { choice in
                        let cooks = dish?.attempts.filter { $0.recipeID == choice.id }.count ?? 0
                        Button { recipe.show(choice) } label: {
                            SGBrowseControlLabel(title: choice.content.title, symbol: "book", active: choice.id == selected.id)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(choice.content.title), \(cooks == 1 ? "1 cook" : "\(cooks) cooks")")
                        .accessibilityAddTraits(choice.id == selected.id ? .isSelected : [])
                        .accessibilityIdentifier("dish-recipe-choice-\(choice.id)")
                    }
                }
            }
        }.accessibilityIdentifier("dish-recipe-choices")
    }
    private func deleteCook() {
        guard let shownCook else { return }
        let id = shownCook.id
        do { try CookingStore.delete(shownCook, context: context, mediaDirectory: mediaRoot) }
        catch { self.error = error.localizedDescription; return }
        closeAfterDeleting([id])
    }
    /// The Dish, its cooks, their posts and its Recipe.
    private func deleteDish() async {
        guard let dish, !working else { return }
        working = true
        do {
            let cooks = try await DishDeletion.deleteDish(dish.id, context: context, mediaRoot: mediaRoot, request: request, intake: intake)
            closeAfterDeleting(cooks)
        } catch { working = false; dishDeletionFailed = true }
    }
    private func closeAfterDeleting(_ cooks: [UUID]) {
        removed = true; recipe.cancelPending(); dismiss()
        Task { await DishDeletion.retirePosts(of: cooks, cache: cache, request: request, media: media) }
    }
    private func loadRecipe(onlyIfStale: Bool = false) async {
        guard !removed, let dish else { return }
        let cached = cache?.dishRecipe(dish.id)
        if !recipe.loaded, let cached, cached.hasValue { recipe.recipe = cached.value ?? nil; recipe.loaded = true }
        if onlyIfStale, cached?.isFresh() == true { return }
        await recipe.load(dishID: dish.id, preferring: shownCook?.recipeID, request: request)
        // Several Recipes and no tie: the Recipe the shown cook was made from, when one was recorded.
        if recipe.dishRecipes.count > 1, shownCook?.recipeID == nil, let item = shownCook?.rankedItemID {
            for choice in recipe.dishRecipes where choice.id != recipe.recipe?.id {
                if await RecipeCookIndex.load(choice.id, request: request)?.contains(where: { $0.itemID == item }) == true { recipe.show(choice); break }
            }
        }
        if recipe.loaded, !recipe.failed { cache?.storeDishRecipe(recipe.recipe, for: dish.id) }
    }
}

/// The Dish tab (December 9–10, 2026), built from `FoodSummary`, `SourceSummary` and `SGCookRow` in the same
/// order as a post on The Pass. First the shown cook — its
/// facts, description, the Dish's statistics, Cook Again and Share, then that cook's Recipe revision,
/// provenance, source, private notes and allergens. Then the Dish's other parts: every cook in Grub Rank order
/// (each with its own rank, score, date and the Recipe revision it used, when recorded), Separate Cooks, and
/// Dish Variations — related but different Dishes, each keeping its own ranking.
private struct DishOverviewTab: View {
    let dish: Dish?
    let cook: CookingAttempt?
    let recipe: RecipeReaderModel
    var addRecipe: () -> Void
    var cookAgain: () -> Void
    var separateCooks: (() -> Void)?
    var editVariations: (() -> Void)?
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var context
    /// Which Recipe revision each of your cooks used (recorded evidence only; empty when unknown).
    @State private var revisions: [UUID: Int] = [:]

    var body: some View {
        FoodSummary(facts: cook.map { [$0.category.label, dish?.cuisine?.label, $0.cookedAt?.formatted(date: .abbreviated, time: .omitted)].compactMap { $0 } } ?? [],
                    tags: cook?.dietaryTags.map(\.label).sorted() ?? [], story: description,
                    factsIdentifier: "dish-meta", storyIdentifier: "dish-public-description") {
            if let dish, cook != nil { DishStatsRow(dish: dish) }
        } actions: { actions }
        VStack(alignment: .leading, spacing: SGTheme.Space.compact) {
            if request != nil, recipe.recipe == nil, recipe.loaded, dish != nil {
                Button(action: addRecipe) { Label("Add Recipe", systemImage: "plus").frame(minHeight: 44) }
                    .buttonStyle(RecipeInlineAction()).accessibilityIdentifier("dish-add-recipe")
            }
            if let cook {
                DishUsedRecipe(dish: dish, cook: cook, current: recipe.recipe)
                CookingProvenanceView(itemID: cook.rankedItemID, includesRecipe: false)
            }
            if let source = dish?.source { SourceSummary(source: source) }
        }
        if dish?.privateNotes != nil || cook?.notes != nil {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                if let notes = dish?.privateNotes { FoodNote(title: "Dish Notes · private", text: notes, identifier: "dish-private-notes") }
                if let notes = cook?.notes { FoodNote(title: "Personal Notes · private", text: notes, identifier: "cook-personal-notes") }
            }
        }
        if let cook, !cook.containedAllergens.isEmpty || !cook.allergyTags.isEmpty {
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                ContainsLine(items: cook.containedAllergens.map(\.label).sorted())
                if !cook.allergyTags.isEmpty {
                    Text("Free of (older label): " + cook.allergyTags.map(\.label).sorted().joined(separator: ", "))
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                }
            }
        }
        if let dish, let cook {
            // Every cook keeps its own rank and score; the shown one is checked, the others open their own page.
            DishCooksSection(dish: dish, current: cook, linksByDestination: true, title: "All Cooks", revisions: revisions)
            if let separateCooks {
                Button(action: separateCooks) {
                    Label("Different dishes in here? Separate Cooks", systemImage: "square.split.2x1")
                        .font(SGTheme.TypeRole.secondary.weight(.medium)).frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(SGTheme.ColorToken.accent).accessibilityIdentifier("dish-separate-cooks")
            }
        }
        if let dish, let editVariations { DishVariationsSection(dish: dish, edit: editVariations) }
        Color.clear.frame(height: 0)
            .task(id: recipe.recipe?.id) {
                guard let id = recipe.recipe?.id else { revisions = [:]; return }
                revisions = (await RecipeCookIndex.load(id, request: request)).map(RecipeCookIndex.revisions) ?? [:]
            }
    }

    /// The shown cook's own description; a cook without one yet (legacy) still shows the old Dish text. An
    /// empty description is a deliberate clear and shows nothing.
    private var description: String? {
        guard let dish else { return nil }
        return cook.map { $0.publicDescription ?? dish.publicDescription } ?? dish.publicDescription
    }

    /// Cook Again and Share for a ranked cook; Rank My Version for a Dish that has only its Recipe.
    @ViewBuilder private var actions: some View {
        if let cook {
            let again = Button(action: cookAgain) { Label("Cook Again", systemImage: "plus").frame(maxWidth: .infinity) }
                .labelStyle(SGCenteredActionLabelStyle()).buttonStyle(SGButtonStyle(prominent: true))
                .disabled(cook.rankedItem?.list == nil).accessibilityIdentifier("detail-new-version")
            // The cook's ranking image: same renderer and share sheet as the ranking result; writes nothing.
            let share = DishShareAction(model: .make(for: cook), compact: true, currentModel: { .make(for: cook) })
            ViewThatFits(in: .horizontal) {
                HStack(spacing: SGTheme.Space.small) { again; share }
                VStack(spacing: SGTheme.Space.small) { again; share }
            }
        } else if let value = recipe.recipe {
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                Text("Not ranked yet. Cook it and rank it to bring \(dish?.name ?? value.content.title) into Grub Rank.")
                    .font(SGTheme.TypeRole.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button { Task { await recipe.begin(context: context, request: request) } } label: { Label("Rank My Version", systemImage: "fork.knife").frame(maxWidth: .infinity) }
                    .buttonStyle(SGButtonStyle(prominent: true)).disabled(recipe.busy).accessibilityIdentifier("dish-rank-first")
            }
        }
    }
}

/// One line describing a Recipe (title when it differs, time, yield, ingredient count), used where a Recipe is a row.
enum DishRecipePreview {
    static func summary(_ recipe: Recipe, dishName: String?) -> String? {
        let content = recipe.content
        let ingredients = content.components.map { $0.reduce(0) { $0 + $1.ingredients.count } } ?? content.ingredients.count
        let minutes = content.elapsedMinutes ?? ((content.prepMinutes ?? 0) + (content.cookMinutes ?? 0))
        let parts: [String?] = [
            content.title.caseInsensitiveCompare(dishName ?? "") == .orderedSame ? nil : content.title,
            minutes > 0 ? "\(minutes) min" : nil,
            content.yield.flatMap { $0.isEmpty ? nil : $0 },
            ingredients > 0 ? (ingredients == 1 ? "1 ingredient" : "\(ingredients) ingredients") : nil,
        ]
        let text = parts.compactMap { $0 }.joined(separator: " · ")
        return text.isEmpty ? nil : text
    }
}

/// The exact Recipe revision this cook was made from, when it differs from the current Recipe.
private struct DishUsedRecipe: View {
    let dish: Dish?
    let cook: CookingAttempt
    let current: Recipe?
    @Environment(\.socialRequest) private var request
    @State private var used: RecipeCookSnapshot?
    var body: some View {
        Group {
            if let used, used.recipeID != current?.id || used.revision != current?.revision {
                NavigationLink { RecipeSnapshotView(cook: used) } label: {
                    Label("Recipe used for this cook · revision \(used.revision)", systemImage: "clock")
                }.frame(minHeight: 44).accessibilityIdentifier("cook-recipe-snapshot")
            }
        }.task(id: cook.id) {
            guard let request, let dish else { return }
            used = try? await DishRecipeService.usedRecipe(for: cook.id, dishID: dish.id, request: request)
        }
    }
}
