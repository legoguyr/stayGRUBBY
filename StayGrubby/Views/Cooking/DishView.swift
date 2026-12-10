import SwiftUI
import SwiftData

/// The lenses of one Dish (FOOD_ARCHITECTURE §3; Connected UI Phase 1, November 15, 2026): **Dish | Recipe**.
/// `ranking` is the Dish itself — the shown cook's identity, score and details, the Dish's statistics, Cook Again,
/// All Cooks, Separate Cooks and Dish Variations (the separate Cooks tab of December 9 was merged into it,
/// final UI consolidation, December 10, 2026); `recipe` is the shared Recipe reader, shown only with a Recipe.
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @Environment(\.socialRequest) private var request
    @Environment(\.scenePhase) private var phase
    @Environment(\.returnToRankings) private var returnToRankings
    @Environment(\.accountContentCache) private var cache
    @Environment(\.featureFlags) private var flags
    @State private var recipe = RecipeReaderModel()
    @State private var separating = false
    @State private var separated = false
    @State private var editingCollections = false
    @State private var sharingSocial = false
    @State private var editing = false
    @State private var editingDishText = false
    @State private var reranking = false
    @State private var addingVersion = false
    @State private var versionFinalized = false
    @State private var addingRecipe = false
    @State private var deleting = false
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
    /// single Add Recipe row instead of an empty tab, and then no slider at all.
    private var tabs: [DishTab] {
        var shown: [DishTab] = [.ranking]
        if recipe.recipe != nil || recipe.failed || tab == .recipe { shown.append(.recipe) }
        return shown
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SGTheme.Space.large) {
                header
                switch tab {
                case .ranking: DishOverviewTab(dish: dish, cook: shownCook, recipe: recipe,
                                               addRecipe: { addingRecipe = true }, cookAgain: { addingVersion = true },
                                               separateCooks: (dish?.attempts.count ?? 0) > 1 ? { separating = true } : nil,
                                               editVariations: flags.isOn(.dishCollections) ? { editingCollections = true } : nil)
                case .recipe: recipeTab
                }
            }
            .frame(maxWidth: SGTheme.Size.contentMaximum)
            .padding(.horizontal, SGTheme.Space.medium).padding(.bottom, SGTheme.Space.xLarge)
            .frame(maxWidth: .infinity)
        }
        // One slider for Dish | Recipe, pinned directly under the navigation bar on every route (Grub
        // Rank, Food Bible, My Kitchen), so the destinations never need their own buttons in the page.
        .safeAreaInset(edge: .top, spacing: 0) {
            if tabs.count > 1 {
                Picker("Dish view", selection: $tab) {
                    ForEach(tabs) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("dish-tabs")
                    .frame(maxWidth: SGTheme.Size.contentMaximum)
                    .padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.xSmall)
                    .frame(maxWidth: .infinity).background(SGTheme.ColorToken.background)
            }
        }
        .background(SGTheme.ColorToken.background)
        .navigationTitle(tab.navigationTitle).navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if tab == .recipe { RecipeReaderToolbar(model: recipe) }
            else if let shownCook {
                // Edit, Re-rank, Post, notes, Variations, Separate and Delete for this cook.
                ToolbarItemGroup(placement: .topBarTrailing) {
                    DishActions(editCook: { editing = true }, rerank: { reranking = true },
                                shareWithSousChefs: request == nil ? nil : { sharingSocial = true },
                                editDishText: { editingDishText = true },
                                separateCooks: (dish?.attempts.count ?? 0) > 1 ? { separating = true } : nil,
                                editCollections: flags.isOn(.dishCollections) && dish != nil ? { editingCollections = true } : nil,
                                delete: { deleting = true })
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
        // The cook now belongs to another Dish, so this page (of the original Dish) closes.
        .sheet(isPresented: $separating, onDismiss: { if separated { dismiss() } }) {
            if let dish {
                SeparateCooksSheet(dish: dish, recipeCookID: recipe.recipe?.linkedAttemptID, recipeTitle: recipe.recipe?.content.title) { moved in
                    // This page was opened for a cook that now belongs to another Dish: close it.
                    if let cook, moved.contains(cook.id) { separated = true }
                }
            }
        }
        .sheet(isPresented: $editing) { if let shownCook { EditCookingView(attempt: shownCook) } }
        .sheet(isPresented: $reranking) { if let shownCook { ReRankView(attempt: shownCook) } }
        .sheet(isPresented: $addingVersion, onDismiss: {
            if versionFinalized { versionFinalized = false; returnToRankings() }
        }) {
            if let list = shownCook?.rankedItem?.list, let dish {
                CookAgainFlow(list: list, dish: dish, knownRecipe: recipe.recipe, recipeKnown: recipe.loaded, onResultClose: { versionFinalized = true })
            }
        }
        .alert("Delete this Cook?", isPresented: $deleting) {
            Button("Delete Cook", role: .destructive) {
                guard let shownCook else { return }
                do { try CookingStore.delete(shownCook, keepsEmptyDish: recipe.recipe != nil, context: context, mediaDirectory: mediaRoot); dismiss() }
                catch { self.error = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) { }
        } message: { Text("This removes this cook and can’t be undone. Other cooks stay saved. \(recipe.recipe != nil ? "Its Recipe stays in your Food Bible." : "If this is the Dish’s last cook, the Dish is also removed.")") }
        .alert("Couldn't save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
        .deferRemoteCookingUpdates()
    }

    /// One header photo for the whole page: switching tabs never changes it (MVP stabilization,
    /// November 16, 2026). Opened from a cook, that cook's photo leads; otherwise the Dish's photo is its
    /// Recipe's own photo, else the Dish's representative cook photo — the same rule as its Food Bible
    /// card. Every option is an existing stored asset shown by reference, never a copy.
    @ViewBuilder private var header: some View {
        if let media = cook?.primaryImage {
            SGHeroMedia(media: media, name: dishName, opensViewer: true)
        } else if let value = recipe.recipe {
            // Exactly the Food Bible card's photo: the Recipe's own photo, else its linked/representative cook's.
            RecipePhoto(id: value.content.photoID, dish: dish, name: dishName, cook: linkedCook(value), exactCookLink: value.linkedAttemptID != nil)
                .sgPhotoFrame(.hero).accessibilityIdentifier("recipe-hero")
        } else if let media = dish?.cookbookRepresentativeCook?.primaryImage ?? shownCook?.primaryImage {
            SGHeroMedia(media: media, name: dishName, opensViewer: true)
        } else {
            SGHeroMedia(media: nil, name: dishName)
        }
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
            // The Dish and its cooks are the slider's Dish tab; the reader repeats no "Dish details" row.
            if recipe.failed {
                // Same offline contract as the standalone reader: the owner's last-opened Recipe stays readable.
                Text("Offline. Showing your previously opened Recipe. Changes need a connection to save.")
                    .font(SGTheme.TypeRole.body).accessibilityIdentifier("recipe-error")
            }
            RecipeReaderContent(model: recipe, recipe: value, relatedDish: dish, linkedCook: linkedCook(value), showsHeader: false)
        } else if recipe.failed {
            SGContentState(title: "Recipe unavailable", symbol: "wifi.exclamationmark", message: "Recipes need a connection. Your Dish and ranking are unchanged.") {
                Button("Retry") { Task { await loadRecipe() } }.buttonStyle(SGButtonStyle())
            }.accessibilityIdentifier("dish-recipe-error")
        } else if recipe.loaded {
            SGContentState(title: "No Recipe yet", symbol: "book.closed", message: "Add how you make \(dishName): write it, paste it or use one from your Food Bible.") {
                Button("Link a Recipe") { addingRecipe = true }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("dish-link-recipe")
            }
        } else {
            SGLoadingState(label: "Opening the Recipe").frame(maxWidth: .infinity)
        }
    }

    private func linkedCook(_ value: Recipe) -> CookingAttempt? { value.linkedAttemptID.flatMap { id in dish?.attempts.first { $0.id == id } } }

    /// The Dish's Recipe: shown at once from the account cache when known, then refreshed in the
    /// background only when stale or after a change (`onlyIfStale` false: pull to refresh, edits, links).
    private func loadRecipe(onlyIfStale: Bool = false) async {
        guard let dish else { return }
        let cached = cache?.dishRecipe(dish.id)
        if !recipe.loaded, let cached, cached.hasValue { recipe.recipe = cached.value ?? nil; recipe.loaded = true }
        if onlyIfStale, cached?.isFresh() == true { return }
        await recipe.load(dishID: dish.id, request: request)
        if recipe.loaded, !recipe.failed { cache?.storeDishRecipe(recipe.recipe, for: dish.id) }
    }
}

/// The Dish tab (December 9, 2026; Cooks merged in December 10, 2026), in the same order as a post on The
/// Pass: compact facts and the cook's description under the shared header, the Dish's statistics as unboxed
/// columns, the primary actions (Cook Again and Share, or Rank My Version for a Recipe-only Dish), then the
/// Recipe revision this cook used, provenance, source, private notes and allergens — everything about the shown
/// cook — then the Dish's relationships: All Cooks (each opens its own page with its own score, date and
/// notes), Separate Cooks and Dish Variations. The Recipe is the Recipe tab, so this tab has no View Recipe row.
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
    @ScaledMetric(relativeTo: .caption) private var tagColumnWidth = SGTheme.Size.tagColumnWidth

    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
            if let cook {
                FoodMetaLine(parts: [cook.category.label, dish?.cuisine?.label,
                                     cook.cookedAt?.formatted(date: .abbreviated, time: .omitted)].compactMap { $0 },
                             identifier: "dish-meta")
                tags(cook)
            }
            if let description, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(description).font(SGTheme.TypeRole.reading).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("dish-public-description")
            }
            if let dish, cook != nil { FoodStatsRow(scope: .dish(dish)) }
            actions
        }
        VStack(alignment: .leading, spacing: SGTheme.Space.compact) {
            if request != nil, recipe.recipe == nil, recipe.loaded, dish != nil {
                Button(action: addRecipe) { Label("Add Recipe", systemImage: "plus").frame(minHeight: 44) }
                    .buttonStyle(RecipeInlineAction()).accessibilityIdentifier("dish-add-recipe")
            }
            if let cook {
                DishUsedRecipe(dish: dish, cook: cook, model: recipe)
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
        if let dish, cook != nil { DishRelationships(dish: dish, current: cook, separateCooks: separateCooks, editVariations: editVariations) }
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

    @ViewBuilder private func tags(_ cook: CookingAttempt) -> some View {
        let tags = cook.dietaryTags.map(\.label).sorted()
        if !tags.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: SGTheme.Space.xSmall) { ForEach(tags, id: \.self) { TagChip(title: $0) } }
                    .fixedSize(horizontal: true, vertical: false)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: tagColumnWidth), alignment: .leading)], alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    ForEach(tags, id: \.self) { TagChip(title: $0) }
                }
            }
        }
    }
}

/// The Dish's relationships, after everything about the shown cook: every cook of the Dish in Grub Rank order
/// (the shown cook checked; each other cook opens its own page, so scores, dates and notes never mix), the
/// repair for cooks that are really different Dishes, then Dish Variations — Dish → its cooks → related Dishes.
/// All Cooks appears once the Dish has a second cook.
private struct DishRelationships: View {
    let dish: Dish
    let current: CookingAttempt?
    var separateCooks: (() -> Void)?
    var editVariations: (() -> Void)?
    var body: some View {
        if dish.attempts.count > 1 {
            VStack(alignment: .leading, spacing: 0) {
                // Destination links work from every route (Grub Rank, Food Bible, My Kitchen), not only Grub Rank's stack.
                DishCooksSection(dish: dish, current: current, linksByDestination: true, title: "All Cooks")
                if let separateCooks {
                    Button(action: separateCooks) {
                        Label("Different dishes in here? Separate Cooks", systemImage: "square.split.2x1")
                            .font(SGTheme.TypeRole.secondary.weight(.medium)).frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(SGTheme.ColorToken.accent).accessibilityIdentifier("dish-separate-cooks")
                }
            }.accessibilityElement(children: .contain).accessibilityIdentifier("dish-all-cooks")
        }
        if let editVariations { DishVariationsSection(dish: dish, edit: editVariations) }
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

/// The exact Recipe revision this cook was made from (`recipe_cooks`), when one was recorded: "Made from
/// revision 3 · current" or, for an older revision, a link to that cook's snapshot. Nothing is inferred for a
/// cook without a record. The revision is also handed to the Recipe reader so Recipe History can mark it.
private struct DishUsedRecipe: View {
    let dish: Dish?
    let cook: CookingAttempt
    let model: RecipeReaderModel
    @Environment(\.socialRequest) private var request
    @State private var used: RecipeCookSnapshot?
    private var current: Recipe? { model.recipe }
    var body: some View {
        Group {
            if let used {
                let isCurrent = used.recipeID == current?.id && used.revision == current?.revision
                let creator = used.creatorName.map { "\($0)’s Recipe" }
                if isCurrent {
                    Label([creator.map { "Made from \($0)" } ?? "Made from this Recipe", "revision \(used.revision) · current"].joined(separator: " · "),
                          systemImage: "clock")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: SGTheme.Size.minimumTap, alignment: .leading).accessibilityIdentifier("cook-recipe-revision")
                } else {
                    NavigationLink { RecipeSnapshotView(cook: used) } label: {
                        Label("Made from revision \(used.revision)\(creator.map { " of \($0)" } ?? "") · View", systemImage: "clock")
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(minHeight: SGTheme.Size.minimumTap).accessibilityIdentifier("cook-recipe-snapshot")
                }
            }
        }.task(id: cook.id) {
            guard let request, let dish else { return }
            used = try? await DishRecipeService.usedRecipe(for: cook.id, dishID: dish.id, request: request)
            model.cookRevision = used.flatMap { snapshot in
                snapshot.recipeID.map { RecipeCookRevision(recipeID: $0, revision: snapshot.revision, cookName: cook.meaningfulVersionLabel) }
            }
        }
    }
}
