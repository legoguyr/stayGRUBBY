import SwiftUI
import SwiftData
import Supabase

/// The Recipe Box tab (owner decision, January 1, 2027): Recipes · Components · Saved. Recipes are independent of
/// cooking: a cooking link never defines Recipe identity. Components are Recipes for one part of a meal; they are
/// never a Dish and never ranked. Saved holds references to other cooks' Recipes and Components.
struct RecipeBoxView: View {
    @State private var query = ""
    @Environment(\.socialRequest) private var request
    @Environment(\.scenePhase) private var phase
    @Environment(\.accountContentCache) private var cache
    @Environment(\.featureFlags) private var flags
    @Query private var dishes: [Dish]
    @State private var entries: [CookbookEntry] = []
    @State private var filters = RecipeFilters()
    @State private var sort = RecipeBrowseSort.updated
    @State private var filterGroup: RecipeFilterGroup?
    @State private var loading = true
    @State private var failed = false
    @State private var generation = UUID()
    @State private var choosing = false
    @State private var selected: CookbookRoute?
    /// Connected UI Phase 1: owned Recipes vs saved references to other Sous Chefs' Recipes.
    @State private var section = RecipeBoxSection.recipes
    @State private var building: BuildDishStart?
    @State private var addingComponent = false
    @State private var saved: [RecipeTicket] = []
    @State private var savedLoaded = false
    @State private var savedFailed = false
    @State private var savedGeneration = UUID()
    @State private var openingSaved: UUID?
    /// This section's own Recipes or Components.
    private var shelf: [CookbookEntry] { entries.filter { $0.isComponent == (section == .components) } }
    private var visible: [CookbookEntry] { filters.entries(CookbookIndex.resolvingCooked(shelf, dishes: dishLookup), query: query, sort: sort) }
    private var showsComponents: Bool { section == .components }
    private var dishLookup: [UUID: Dish] { Dictionary(uniqueKeysWithValues: dishes.map { ($0.id,$0) }) }
    var body: some View {
        let lookup = dishLookup, uses = showsComponents ? ComponentUse.counts(entries) : [:], shown = visible, shelf = self.shelf
        ScrollView {
            if section == .saved { savedRecipes } else {
            VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                if showsComponents { componentActions }
                if loading && entries.isEmpty { SGLoadingState(label: "Opening your Recipe Box") }
                if failed {
                    SGContentState(title: "Couldn’t refresh", symbol: "wifi.exclamationmark", message: "Your Recipe Box needs a connection to refresh.") {
                        Button("Retry") { Task { await load() } }.buttonStyle(SGButtonStyle())
                    }
                }
                if !loading && !failed && shown.isEmpty {
                    SGContentState(title: shelf.isEmpty ? "No \(section.title) yet" : "No matching \(section.title)", symbol: showsComponents ? RecipeBoxSection.componentSymbol : "book.closed",
                                   message: !shelf.isEmpty ? "Try another search or clear your filters."
                                       : showsComponents ? "A Component is one part of a meal, like a tomato sauce or a steak. Make it once, then build Dishes with it."
                                       : "Keep a Recipe here, whether you’ve cooked it yet or not.") {
                        if !(shelf.isEmpty && showsComponents) {
                            Button(shelf.isEmpty ? "New Recipe" : "Clear search & filters") {
                                if shelf.isEmpty { choosing = true } else { query = ""; filters = RecipeFilters() }
                            }.buttonStyle(SGButtonStyle(prominent: shelf.isEmpty)).accessibilityIdentifier("bible-empty-add")
                        }
                    }
                }
                // Grub Rank rows (owner, December 17, 2026): one compact row per Recipe, thumbnail beside the
                // Dish name, divided like Grub Rank, instead of the two-column photo cards.
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { entry in
                        Button { selected = .init(recipeID: entry.recipeID, dishID: entry.dishID) } label: {
                            CookbookRow(entry: entry, dish: entry.dishID.flatMap { lookup[$0] }, uses: showsComponents ? uses[entry.recipeID, default: 0] : nil)
                        }.buttonStyle(.plain).accessibilityIdentifier("bible-entry-\(entry.recipeID)")
                        Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                    }
                }
                if !shelf.isEmpty { Text(shelf.count == 1 ? "1 \(showsComponents ? "Component" : "Recipe")" : "\(shelf.count) \(section.title)").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).accessibilityIdentifier("bible-count") }
                if flags.isOn(.recipeRecovery) {
                    NavigationLink { RecentlyDeletedRecipesView() } label: {
                        Label("Recently Deleted", systemImage: "trash").font(SGTheme.TypeRole.secondary.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(SGTheme.ColorToken.accent).accessibilityIdentifier("bible-recently-deleted")
                }
            }.padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.small)
                .frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity)
            }
        }.accessibilityIdentifier("bible-scroll").background(SGTheme.ColorToken.background).scrollDismissesKeyboard(.interactively)
            .safeAreaPadding(.bottom, SGTheme.Space.medium)
            .safeAreaInset(edge: .top, spacing: 0) { searchHeader }
            .navigationTitle("Recipe Box").navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            // Read caching (MVP stabilization): tab switches, back navigation and returning to the app show
            // the cookbook at once; it refreshes in the background only when stale or after a change.
            .task { await load(onlyIfStale: true) }.refreshable { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in cache?.invalidateRecipes(); Task { await load() } }
            .onChange(of: phase) { _, next in generation = UUID(); if next == .active { Task { await load(onlyIfStale: true) } } }
            .sheet(item: $filterGroup) { group in SGFilterGroupSheet { RecipeFilterView(filters: $filters, group: group, entries: shelf) } }
            .sheet(isPresented: $choosing) { AddRecipeFlow(context: .library, entries: entries) }
            .sheet(isPresented: $addingComponent) { NewComponentView { _ in } }
            .sheet(item: $building) { BuildDishFlow(start: $0) }
            // Connected UI: an owned Recipe whose Dish is on this device opens that Dish's page on its
            // Recipe tab; otherwise the standalone reader (it still links to the Dish when it can).
            .navigationDestination(item: $selected) { route in
                if let dish = route.dishID.flatMap({ lookup[$0] }) { DishView(dish: dish, tab: .recipe) }
                else { RecipeDetailView(id: route.recipeID, dishID: route.dishID) }
            }
            .navigationDestination(item: $openingSaved) { RecipeDetailView(id: $0) }
            .onChange(of: section) { _, next in filters = RecipeFilters(); if next == .saved { Task { await loadSaved(onlyIfStale: true) } } }
            .onReceive(NotificationCenter.default.publisher(for: .recipeSavesChanged)) { _ in cache?.savedRecipes.invalidate(); if savedLoaded { Task { await loadSaved() } } }
    }
    /// New Component, and a Dish built from them, side by side.
    private var componentActions: some View {
        SGSideBySide {
            Button { addingComponent = true } label: { Label("New Component", systemImage: "plus").sgLineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity) }
                .buttonStyle(SGButtonStyle(compact: true)).accessibilityIdentifier("component-new")
            Button { building = .choose } label: { Label("Build a Dish", systemImage: RecipeBoxSection.componentSymbol).sgLineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity) }
                .buttonStyle(SGButtonStyle(prominent: true, compact: true)).accessibilityIdentifier("component-build")
        }
    }
    /// The same header as Grub Rank (brand title, search, views), then the shared filter rail.
    private var searchHeader: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            SGLibraryHeader(page: "Recipe Box", identifier: "staygrubby-header-recipes")
            SGSearchField(placeholder: showsComponents ? "Sauce, protein, side…" : "Dish, ingredient, cuisine…", text: $query, identifier: "bible-search", clearIdentifier: "bible-search-clear")
            Picker("Recipe Box view", selection: $section) {
                ForEach(RecipeBoxSection.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).accessibilityIdentifier("recipe-box-sections")
            if section != .saved {
            SGFilterRail(clearActive: clearActive, clearTitle: filters.isActive ? "Clear Search and Filters" : "Clear Search",
                         clearIdentifier: "bible-clear-filters", clear: { filters = RecipeFilters(); query = "" }) {
                // A Component is never cooked on its own, so it has no Cooked filter.
                filterChips(showsComponents ? [.cuisine, .diet, .contains, .avoid, .source] : [.course, .cuisine, .diet, .cooked, .contains, .avoid, .source])
            } sort: {
                SGBrowseSortMenu(options: RecipeBrowseSort.allCases, selection: $sort, title: { $0.rawValue },
                                 active: sort != .updated, identifier: "bible-sort", label: sort.rawValue, circular: true)
            }.accessibilityElement(children: .contain).accessibilityIdentifier("bible-filters")
            }
        }.padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.xSmall)
            .background(SGTheme.ColorToken.background)
    }
    private var clearActive: Bool { filters.isActive || !query.isEmpty }

    private var visibleSaved: [RecipeTicket] {
        let needle = CookbookSearch.normalized(query)
        guard !needle.isEmpty else { return saved }
        return saved.filter { ticket in
            guard let recipe = ticket.recipe else { return false }
            return CookbookSearch.normalized([recipe.content.title, recipe.content.cuisine, recipe.creator?.displayName, recipe.content.originalCreator].compactMap { $0 }.joined(separator: " ")).contains(needle)
        }
    }
    /// Saved references only: the original creator keeps ownership; nothing is copied.
    private var savedRecipes: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.large) {
            if !savedLoaded && !savedFailed { SGLoadingState(label: "Opening Saved Recipes") }
            if savedFailed {
                SGContentState(title: "Couldn’t load Saved Recipes", symbol: "wifi.exclamationmark", message: "Saved Recipes need a connection.") {
                    Button("Retry") { Task { await loadSaved() } }.buttonStyle(SGButtonStyle())
                }
            }
            if savedLoaded && visibleSaved.isEmpty {
                SGContentState(title: saved.isEmpty ? "No Saved Recipes yet" : "No matching Saved Recipes", symbol: "bookmark",
                               message: saved.isEmpty ? "Save a Sous Chef’s Recipe from its page. It stays theirs; you keep a reference." : "Try another search.") { EmptyView() }
                    .accessibilityIdentifier("bible-saved-empty")
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(visibleSaved) { ticket in
                    if let recipe = ticket.recipe {
                        Button { openingSaved = recipe.id } label: { SavedRecipeRow(recipe: recipe) }
                            .buttonStyle(.plain).accessibilityIdentifier("bible-saved-\(recipe.id)")
                    } else {
                        // Access ended (unshared, blocked or no longer Sous Chefs): no content, only removal.
                        CookbookRowLayout {
                            SGPhotoPlaceholder().sgPhotoFrame(.thumbnail).accessibilityHidden(true)
                        } identity: {
                            Text("Recipe unavailable").font(SGTheme.TypeRole.dish).foregroundStyle(.secondary)
                            Button("Remove", role: .destructive) { Task { await unsave(ticket.id) } }.frame(minHeight: SGTheme.Size.minimumTap)
                        }.accessibilityElement(children: .contain).accessibilityIdentifier("bible-saved-unavailable-\(ticket.id)")
                    }
                    Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                }
            }
            if !saved.isEmpty { Text(saved.count == 1 ? "1 Saved Recipe" : "\(saved.count) Saved Recipes").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).accessibilityIdentifier("bible-saved-count") }
        }.padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.small).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity)
    }
    private func loadSaved(onlyIfStale: Bool = false) async {
        if !savedLoaded, let cached = cache?.savedRecipes.value { saved = cached; savedLoaded = true }
        if onlyIfStale, savedLoaded, cache?.savedRecipes.isFresh() == true { return }
        guard let request else { savedFailed = true; return }
        let token = UUID(); savedGeneration = token; savedFailed = false
        do {
            let page = try JSONDecoder().decode(TicketsPage.self, from: await request("recipes", "tickets", .init()))
            guard !Task.isCancelled, savedGeneration == token else { return }
            saved = page.tickets; savedLoaded = true; cache?.savedRecipes.store(page.tickets)
        } catch is CancellationError {} catch { if savedGeneration == token, !savedLoaded { savedFailed = true } }
    }
    private func unsave(_ id: UUID) async {
        guard let request else { return }
        var payload = SocialPayload(); payload.recipeID = id
        do { _ = try await request("recipes", "unticket", payload); cache?.savedRecipes.invalidate(); await loadSaved() } catch { savedFailed = true }
    }
    private func filterChips(_ groups: [RecipeFilterGroup]) -> some View {
        ForEach(groups) { group in
            SGFilterChip(title: group.rawValue, count: filters.count(group), identifier: "bible-filter-\(group.rawValue.lowercased())") { filterGroup = group }
        }
    }
    private func load(onlyIfStale: Bool = false) async {
        if entries.isEmpty, let cached = cache?.cookbook.value { entries = cached; loading = false }
        if onlyIfStale, !entries.isEmpty || cache?.cookbook.hasValue == true, cache?.cookbook.isFresh() == true { loading = false; return }
        guard let request else { failed = true; loading = false; return }
        let token = UUID(); generation = token; loading = true; failed = false
        defer { if generation == token { loading = false } }
        do {
            let next = try await CookbookIndex.load(request: request); guard !Task.isCancelled, generation == token else { return }
            entries = next; cache?.cookbook.store(next)
        }
        // A failed background refresh keeps the cookbook already shown.
        catch is CancellationError {} catch { if generation == token, entries.isEmpty { failed = true } }
    }
}
struct CookbookRoute: Hashable { let recipeID: UUID; let dishID: UUID? }
nonisolated enum RecipeBoxSection: String, CaseIterable, Identifiable {
    case recipes, components, saved
    static let componentSymbol = "square.stack.3d.up"
    var id: String { rawValue }
    var title: String { switch self { case .recipes: "Recipes"; case .components: "Components"; case .saved: "Saved" } }
}
/// How many of your Recipes each Component is in, read from the Made with lists already loaded.
nonisolated enum ComponentUse {
    static func counts(_ entries: [CookbookEntry]) -> [UUID: Int] {
        entries.reduce(into: [:]) { counts, entry in for id in Set((entry.madeWith ?? []).compactMap(\.recipeID)) { counts[id, default: 0] += 1 } }
    }
    static func recipes(using id: UUID, in entries: [CookbookEntry]) -> [CookbookEntry] {
        entries.filter { entry in entry.madeWith?.contains { $0.recipeID == id } == true }.sorted { $0.recipeTitle.localizedStandardCompare($1.recipeTitle) == .orderedAscending }
    }
    static func text(_ count: Int) -> String { count == 0 ? "Not in a Dish yet" : count == 1 ? "In 1 Dish" : "In \(count) Dishes" }
}
/// A saved Sous Chef Recipe as a Grub Rank-style row: its own title, photo and creator credit (never
/// presented as the saver's).
struct SavedRecipeRow: View {
    let recipe: Recipe
    private var creator: String? { RecipeSharingPolicy.creatorCredit(recipe) ?? recipe.creator?.displayName }
    var body: some View {
        CookbookRowLayout {
            RecipePhoto(id: recipe.content.photoID, name: recipe.content.title, role: .thumbnail).sgPhotoFrame(.thumbnail).accessibilityHidden(true)
        } identity: {
            CookbookRowTitle(text: recipe.content.title)
            if recipe.content.isComponent { Text("Component").font(.caption.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent) }
            if let creator { Text("by \(creator)").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).sgLineLimit(1) }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel([recipe.content.title, creator.map { "by \($0)" }].compactMap { $0 }.joined(separator: ", "))
            .accessibilityHint("Opens the saved Recipe")
    }
}

/// The Grub Rank row shape for Recipes (owner, December 17, 2026): an 86 pt thumbnail beside a text stack,
/// with an optional trailing score, the same spacing and padding as `RankedDishRow`. Accessibility sizes move
/// the text under the photo, as Grub Rank does. Recipes have no rank number: they sort by date or name.
struct CookbookRowLayout<Photo: View, Identity: View, Trailing: View>: View {
    @ViewBuilder var photo: Photo
    @ViewBuilder var identity: Identity
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var textSize
    private var stack: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.hairline) { identity }.frame(maxWidth: .infinity, alignment: .leading)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            HStack(alignment: .center, spacing: SGTheme.Space.small) {
                photo
                if textSize.isAccessibilitySize { Spacer(minLength: 0) } else { stack }
                trailing
            }
            if textSize.isAccessibilitySize { stack }
        }
        .padding(.vertical, SGTheme.Space.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
extension CookbookRowLayout where Trailing == EmptyView {
    init(@ViewBuilder photo: () -> Photo, @ViewBuilder identity: () -> Identity) {
        self.init(photo: photo, identity: identity, trailing: { EmptyView() })
    }
}
/// Row title: Grub Rank's Dish type, two lines at most except at accessibility sizes.
struct CookbookRowTitle: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        Text(text).font(SGTheme.TypeRole.dish).foregroundStyle(SGTheme.ColorToken.primaryText)
            .lineLimit(textSize.isAccessibilitySize ? nil : 2)
    }
}

struct CookbookPhoto: View {
    var dish: Dish?
    var name: String
    /// The frame this photo fills; it selects the stored rendition (never a stretched thumbnail).
    var role: SGPhotoRole = .hero
    var cook: CookingAttempt? = nil
    var body: some View {
        if let media = (cook ?? dish?.cookbookRepresentativeCook)?.primaryImage {
            // The Recipe shows its Dish's existing cook photo by reference: same stored asset, no copy.
            DishPhoto(media: media, thumbnail: role.usesThumbnailRendition, name: name)
        } else {
            SGPhotoPlaceholder().accessibilityLabel("No photo for \(name)")
        }
    }
}
/// One Recipe in the Recipe Box and the Kitchen Recipes list, as a Grub Rank-style row (owner,
/// December 17, 2026; replaces the two-column CookbookCard grid). The Dish name leads, the Recipe title follows
/// only when it differs, then cuisine and time, the cook status, and the Dish's score when it has a ranked cook.
struct CookbookRow: View {
    let entry: CookbookEntry
    var dish: Dish?
    /// On a book's page: one line, "Page 112 · Cooked 3 times", instead of cuisine and time. Blank without a page.
    var page: String? = nil
    /// The Components list shows how many Dishes use each one instead of a cook status.
    var uses: Int? = nil
    private var title: String { dish?.name ?? entry.recipeTitle }
    private var status: String? {
        if let uses { return ComponentUse.text(uses) }
        if entry.isComponent { return "Component" }
        guard let dish else { return entry.cooked == false ? "Not cooked yet" : nil }
        let count = dish.attempts.count
        return count == 0 ? "Not cooked yet" : count == 1 ? "Cooked once" : "Cooked \(count) times"
    }
    private var metadata: String {
        [entry.cuisine, entry.duration.map { "\($0) min" } ?? entry.course.flatMap { DishCategory(rawValue: $0)?.label }].compactMap { $0 }.joined(separator: " · ")
    }
    var body: some View {
        CookbookRowLayout {
            RecipePhoto(id: entry.photoID, dish: dish, name: entry.recipeTitle, cook: dish?.attempts.first { $0.id == entry.linkedAttemptID },
                        exactCookLink: entry.linkedAttemptID != nil, role: .thumbnail).sgPhotoFrame(.thumbnail).accessibilityHidden(true)
        } identity: {
            CookbookRowTitle(text: title)
            if title != entry.recipeTitle { Text(entry.recipeTitle).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).sgLineLimit(1) }
            if let page {
                let line = [page.isEmpty ? nil : "Page \(page)", status].compactMap { $0 }.joined(separator: " · ")
                if !line.isEmpty { Text(line).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
            } else if !metadata.isEmpty { Text(metadata).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).sgLineLimit(1) }
            // The Dish's verified local cook count (same wording as the Dish page header).
            if page == nil, let status { Text(status).font(.caption.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent).accessibilityIdentifier("bible-cook-status-\(entry.recipeID)") }
        } trailing: {
            // Same score badge as Grub Rank (locked until scores unlock); display only, never re-ranked.
            if let item = dish?.cookbookBestRankedItem { ScoreBadge(score: item.score) }
        }.accessibilityElement(children: .ignore).accessibilityLabel([title, title == entry.recipeTitle ? nil : entry.recipeTitle, entry.cuisine, entry.duration.map { "\($0) minutes" }, page.flatMap { $0.isEmpty ? nil : "page \($0)" }, status].compactMap { $0 }.joined(separator: ", ")).accessibilityHint("Opens the recipe")
    }
}
// Presentation-only selection, reusing existing media without copying files or relationships.
extension Dish {
    var cookbookRepresentativeCook: CookingAttempt? {
        let ordered = attempts.sorted { $0.createdAt != $1.createdAt ? $0.createdAt > $1.createdAt : $0.sequenceNumber != $1.sequenceNumber ? $0.sequenceNumber > $1.sequenceNumber : $0.id.uuidString < $1.id.uuidString }
        return ordered.first { $0.primaryImage != nil } ?? ordered.first
    }
    /// The Dish's best-ranked cook's item in its list's frozen order (display only), for the Recipe row's score.
    var cookbookBestRankedItem: RankedItem? {
        let items = attempts.compactMap(\.rankedItem)
        guard let ordered = items.first?.list?.orderedItems else { return nil }
        let ids = Set(items.map(\.id))
        return ordered.first { ids.contains($0.id) }
    }
}
