import SwiftUI
import SwiftData

// Discover (owner decisions December 16, 2026 and January 1, 2027; POST_LAUNCH_MAJOR_UPDATE_PLAN.md §3.1–3.3):
// the second side of The Pass (Following | Discover). One search line for Dishes, Recipes, cuisines and Sous
// Chefs; cuisine and course chips; the best public cooks; Recipes people are cooking; Sous Chefs to meet.
// Server: read-only `social_feed` actions discover, discover_home, discover_recipes and discover_search, which
// return only what the viewer may already open. Your own Dishes are searched on this iPhone and never sent.
// Behind `FeatureFlag.discover` until the owner enables it.

/// The two sides of The Pass. Following is The Pass as it has always been.
enum PassSide: String, CaseIterable, Identifiable {
    case following, discover
    var id: String { rawValue }
    var title: String { self == .following ? "Following" : "Discover" }
}

nonisolated struct DiscoverPage: Codable, Sendable {
    var posts: [SocialPost]
    var hasMore: Bool
    static let pageSize = 25
}

/// A public Recipe (or component) row: the same entry as Kitchen Recipes, with its creator and how many
/// other people have cooked or saved it.
nonisolated struct DiscoverRecipe: Decodable, Identifiable, Sendable {
    var entry: CookbookEntry
    var author: SocialPerson?
    var cooks: Int
    var kind: String
    var id: UUID { entry.recipeID }
    private enum Keys: String, CodingKey { case author, cooks, kind }
    init(from decoder: Decoder) throws {
        entry = try CookbookEntry(from: decoder)
        let c = try decoder.container(keyedBy: Keys.self)
        author = try c.decodeIfPresent(SocialPerson.self, forKey: .author)
        cooks = try c.decodeIfPresent(Int.self, forKey: .cooks) ?? 0
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "recipe"
    }
    /// "By @maya · 6 cooks" / "By @maya · Not cooked yet"; a Component (content kind "component") says so first.
    var detail: String {
        [kind == "component" ? "Component" : nil, author.map { "By \($0.handle)" }, cooks == 0 ? (kind == "component" ? nil : "Not cooked yet") : cooks == 1 ? "1 cook" : "\(cooks) cooks"].compactMap { $0 }.joined(separator: " · ")
    }
}

/// A cuisine or course people can browse by.
nonisolated struct DiscoverFilter: Codable, Hashable, Identifiable, Sendable {
    var kind: String
    var value: String
    var count: Int? = nil
    var id: String { kind + ":" + value.lowercased() }
    var title: String { kind == "course" ? (DishCategory(rawValue: value)?.label ?? value.capitalized) : value }
    func apply(to payload: inout SocialPayload) {
        if kind == "course" { payload.course = value } else { payload.cuisine = value }
    }
}

nonisolated struct DiscoverHome: Decodable, Sendable {
    var facets: [DiscoverFilter]
    var recipes: [DiscoverRecipe]
    var people: [SocialPerson]
}

nonisolated struct DiscoverSearchResults: Decodable, Sendable {
    nonisolated struct Cuisine: Decodable, Sendable { var value: String; var count: Int }
    var posts: [SocialPost]
    var entries: [DiscoverRecipe]
    var people: [SocialPerson]
    var cuisines: [Cuisine]
    var isEmpty: Bool { posts.isEmpty && entries.isEmpty && people.isEmpty && cuisines.isEmpty }
}

nonisolated private struct DiscoverRecipesPage: Decodable { var entries: [DiscoverRecipe] }

/// Bounded Discover reads. Every call is one request; nothing is written.
@MainActor enum DiscoverService {
    static func page(request: SocialRequest, asOf: Double, offset: Int, filter: DiscoverFilter?) async throws -> DiscoverPage {
        var payload = SocialPayload(); payload.asOf = asOf; payload.offset = offset; filter?.apply(to: &payload)
        return try JSONDecoder().decode(DiscoverPage.self, from: await request("social_feed", "discover", payload))
    }
    static func home(request: SocialRequest) async throws -> DiscoverHome {
        try JSONDecoder().decode(DiscoverHome.self, from: await request("social_feed", "discover_home", .init()))
    }
    static func recipes(request: SocialRequest, filter: DiscoverFilter?) async throws -> [DiscoverRecipe] {
        var payload = SocialPayload(); filter?.apply(to: &payload)
        return try JSONDecoder().decode(DiscoverRecipesPage.self, from: await request("social_feed", "discover_recipes", payload)).entries
    }
    static func search(request: SocialRequest, query: String) async throws -> DiscoverSearchResults {
        var payload = SocialPayload(); payload.query = query
        return try JSONDecoder().decode(DiscoverSearchResults.self, from: await request("social_feed", "discover_search", payload))
    }
    /// What the server accepts: 2 to 60 characters after a leading @ or #.
    static func searchable(_ text: String) -> String? {
        var query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.hasPrefix("@") || query.hasPrefix("#") { query.removeFirst(); query = query.trimmingCharacters(in: .whitespaces) }
        return (2...60).contains(query.count) ? query : nil
    }
}

/// The Discover side of The Pass, as rows of The Pass's list. Posts use The Pass's own card (`card`), so
/// Hands, Comments, Share, Make My Version and View Recipe behave exactly as on Following.
struct DiscoverSection<Card: View>: View {
    var refreshToken = 0
    var navigate: (SocialPostRoute) -> Void
    var showPerson: (SocialPerson) -> Void
    @ViewBuilder var card: (SocialPost) -> Card
    @Environment(\.socialRequest) private var request
    @Query private var dishes: [Dish]
    @State private var home: DiscoverHome?
    @State private var posts: [SocialPost] = []
    @State private var recipes: [DiscoverRecipe] = []
    @State private var asOf = Date().timeIntervalSince1970
    @State private var hasMore = false
    @State private var loading = false
    @State private var failed = false
    @State private var filter: DiscoverFilter?
    @State private var query = ""
    @State private var results: DiscoverSearchResults?
    @State private var searching = false
    @State private var generation = UUID()
    @State private var people: [SocialPerson] = []

    private var searchQuery: String? { DiscoverService.searchable(query) }
    private var localDishes: [Dish] {
        guard let searchQuery else { return [] }
        return Array(dishes.filter { !$0.attempts.isEmpty && CookbookSearch.matches($0.name, query: searchQuery) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.prefix(5))
    }

    var body: some View {
        Group {
            SGSearchField(placeholder: "Dishes, Recipes, cuisines, Sous Chefs", text: $query, identifier: "discover-search", clearIdentifier: "discover-search-clear")
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            if searchQuery != nil { searchRows } else { browseRows }
        }
        .listRowSeparator(.hidden).listRowBackground(SGTheme.ColorToken.background)
        .task(id: "\(filter?.id ?? "all"):\(refreshToken)") { await load() }
        .task(id: searchQuery) { await search() }
        .onReceive(NotificationCenter.default.publisher(for: .socialEngagementChanged)) { notice in
            guard let updated = SocialEngagementOptimism.post(from: notice) else { return }
            if let index = posts.firstIndex(where: { $0.id == updated.id }) { posts[index] = updated }
            if let index = results?.posts.firstIndex(where: { $0.id == updated.id }) { results?.posts[index] = updated }
        }
    }

    // MARK: Browse

    @ViewBuilder private var browseRows: some View {
        if let facets = home?.facets, !facets.isEmpty { filterChips(facets) }
        if loading && posts.isEmpty { SGLoadingState(label: "Loading Discover") }
        if failed && posts.isEmpty {
            SGContentState(title: "Couldn’t load Discover", symbol: "wifi.exclamationmark", message: "Check your connection and try again.") {
                Button("Retry") { Task { await load() } }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("discover-retry")
            }.accessibilityElement(children: .contain).accessibilityIdentifier("discover-error")
        } else if !loading && posts.isEmpty && recipes.isEmpty {
            SGContentState(title: filter.map { "No \($0.title) cooks yet" } ?? "Nothing to discover yet", symbol: "sparkles",
                           message: "Public cooks from everyone show up here as people post.")
                .accessibilityIdentifier("discover-empty")
        }
        if !posts.isEmpty {
            SGSectionHeader(title: filter.map { "Top \($0.title) cooks" } ?? "Top this week").padding(.top, SGTheme.Space.small)
                .accessibilityIdentifier("discover-top")
        }
        ForEach(posts.prefix(2)) { post in card(post) }
        recipesBlock
        if filter == nil { peopleBlock }
        ForEach(posts.dropFirst(2)) { post in card(post) }
        if hasMore { SGLoadMore(loading: loading, identifier: "discover-more") { Task { await load(more: true) } } }
    }

    private func filterChips(_ facets: [DiscoverFilter]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SGTheme.Space.xSmall) {
                SGFilterChip(title: "All", count: filter == nil ? 1 : 0, identifier: "discover-filter-all", showsChevron: false, fillsWidth: false) { filter = nil }
                ForEach(facets) { facet in
                    SGFilterChip(title: facet.title, count: filter?.id == facet.id ? 1 : 0, identifier: "discover-filter-\(facet.id)", showsChevron: false, fillsWidth: false) {
                        filter = filter?.id == facet.id ? nil : facet
                    }
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("discover-filters")
    }

    @ViewBuilder private var recipesBlock: some View {
        let shown = filter == nil ? (home?.recipes ?? []) : Array(recipes.prefix(3))
        if !shown.isEmpty {
            SGSectionHeader(title: filter.map { "\($0.title) Recipes" } ?? "Recipes people are cooking") {
                NavigationLink { DiscoverRecipesList(filter: filter) } label: { Text("See All").font(SGTheme.TypeRole.secondary.weight(.semibold)) }
                    .accessibilityIdentifier("discover-recipes-all")
            }.padding(.top, SGTheme.Space.medium)
            ForEach(shown) { recipe in DiscoverRecipeRow(recipe: recipe) }
        }
    }

    @ViewBuilder private var peopleBlock: some View {
        if !people.isEmpty {
            SGSectionHeader(title: "Sous Chefs to meet").padding(.top, SGTheme.Space.medium).accessibilityIdentifier("discover-people")
            ForEach(people.prefix(3)) { person in
                SousChefRow(person: person, identifier: "discover-person-\(person.username)", actionIdentifier: { "discover-person-\($0)-\(person.username)" },
                            open: { showPerson(person) }) { _, latest in
                    if let latest, let index = people.firstIndex(where: { $0.id == person.id }) { people[index].relationship = latest.relationship }
                }
            }
        }
    }

    // MARK: Search

    @ViewBuilder private var searchRows: some View {
        let local = localDishes
        if !local.isEmpty {
            group("Your Dishes")
            ForEach(local) { dish in
                NavigationLink { DishView(dish: dish) } label: { DishPickerRow(dish: dish, accessory: .disclosure) }
                    .buttonStyle(.plain).accessibilityIdentifier("discover-own-dish-\(dish.id)")
            }
        }
        if let results {
            if !results.posts.isEmpty { group("Cooks on Discover"); ForEach(results.posts) { post in card(post) } }
            if !results.entries.isEmpty { group("Recipes"); ForEach(results.entries) { recipe in DiscoverRecipeRow(recipe: recipe) } }
            if !results.cuisines.isEmpty {
                group("Cuisines")
                ForEach(results.cuisines, id: \.value) { cuisine in
                    Button { query = ""; filter = DiscoverFilter(kind: "cuisine", value: cuisine.value) } label: {
                        HStack {
                            Label(cuisine.value, systemImage: "fork.knife").foregroundStyle(SGTheme.ColorToken.primaryText)
                            Spacer()
                            Text(cuisine.count == 1 ? "1 public" : "\(cuisine.count) public").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        }.frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("discover-cuisine-\(cuisine.value)")
                }
            }
            if !results.people.isEmpty {
                group("Sous Chefs")
                ForEach(results.people) { person in
                    SousChefRow(person: person, identifier: "discover-found-\(person.username)", actionIdentifier: { "discover-found-\($0)-\(person.username)" },
                                open: { showPerson(person) }) { _, _ in }
                }
            }
            if results.isEmpty && local.isEmpty && !searching {
                ContentUnavailableView.search(text: query).accessibilityIdentifier("discover-no-results")
            }
        } else if searching && local.isEmpty {
            SGLoadingState(label: "Searching")
        } else if failed && local.isEmpty {
            SGLoadFailure("Search unavailable. Check your connection and retry.", identifier: "discover-search") { Task { await search() } }
        }
    }

    private func group(_ title: String) -> some View {
        Text(title).font(SGTheme.TypeRole.secondary.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.top, SGTheme.Space.small).accessibilityAddTraits(.isHeader)
    }

    // MARK: Loading

    private func load(more: Bool = false) async {
        guard let request else { return }
        let token = UUID(); generation = token; loading = true; failed = false
        defer { if generation == token { loading = false } }
        if !more { asOf = Date().timeIntervalSince1970; hasMore = false }
        do {
            if home == nil || (!more && filter == nil) {
                let next = try await DiscoverService.home(request: request)
                guard generation == token else { return }
                home = next; people = next.people
            }
            async let pageRead = DiscoverService.page(request: request, asOf: asOf, offset: more ? posts.count : 0, filter: filter)
            var recipeRead: [DiscoverRecipe]?
            if !more && filter != nil { recipeRead = try await DiscoverService.recipes(request: request, filter: filter) }
            let page = try await pageRead
            guard !Task.isCancelled, generation == token else { return }
            if more { let ids = Set(posts.map(\.id)); posts += page.posts.filter { !ids.contains($0.id) } } else { posts = page.posts }
            if let recipeRead { recipes = recipeRead } else if !more { recipes = [] }
            hasMore = page.hasMore && posts.count < 500
        } catch is CancellationError { } catch {
            guard generation == token else { return }; failed = true
        }
    }

    private func search() async {
        guard let request, let searchQuery else { results = nil; return }
        do { try await Task.sleep(for: .milliseconds(300)) } catch { return } // Typing pause: one request, not one per key.
        searching = true; failed = false; defer { searching = false }
        do {
            let found = try await DiscoverService.search(request: request, query: searchQuery)
            guard !Task.isCancelled, searchQuery == self.searchQuery else { return }
            results = found
        } catch is CancellationError { } catch { results = nil; failed = true }
    }
}

/// A public Recipe in Discover: Grub Rank's Recipe row, then who made it and how many people cooked it.
struct DiscoverRecipeRow: View {
    let recipe: DiscoverRecipe
    var body: some View {
        NavigationLink { RecipeDetailView(id: recipe.id) } label: {
            VStack(alignment: .leading, spacing: 0) {
                CookbookRow(entry: recipe.entry)
                Text(recipe.detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    .padding(.bottom, SGTheme.Space.xSmall).accessibilityIdentifier("discover-recipe-detail-\(recipe.id)")
            }
        }.buttonStyle(.plain).accessibilityIdentifier("discover-recipe-\(recipe.id)")
    }
}

/// Every public Recipe for a cuisine or course (or all), most cooked first.
struct DiscoverRecipesList: View {
    var filter: DiscoverFilter?
    @Environment(\.socialRequest) private var request
    @State private var recipes: [DiscoverRecipe] = []
    @State private var loading = false
    @State private var failed = false
    var body: some View {
        SGEditorialList {
            if loading && recipes.isEmpty { SGLoadingState(label: "Loading Recipes") }
            if failed { SGLoadFailure("Recipes unavailable. Check your connection and retry.", identifier: "discover-recipes") { Task { await load() } } }
            else if !loading && recipes.isEmpty { Text("No public Recipes yet").foregroundStyle(.secondary) }
            ForEach(recipes) { recipe in DiscoverRecipeRow(recipe: recipe) }
        }
        .listStyle(.plain).background(SGTheme.ColorToken.background)
        .navigationTitle(filter.map { "\($0.title) Recipes" } ?? "Recipes").navigationBarTitleDisplayMode(.inline)
        .task { await load() }.refreshable { await load() }
    }
    private func load() async {
        guard let request else { return }
        loading = true; failed = false; defer { loading = false }
        do { recipes = try await DiscoverService.recipes(request: request, filter: filter) }
        catch is CancellationError { } catch { failed = true }
    }
}
