import SwiftUI
import SwiftData

/// A cookbook as you wrote it. There is no cookbook database: books are only the ones on your own Dishes and
/// Recipes. The same title with a different author is another book; a missing author matches either.
nonisolated struct SourceBook: Identifiable, Hashable, Sendable {
    let title: String
    var author: String?
    var id: String { CookbookSearch.normalized(title) + "\n" + CookbookSearch.normalized(author ?? "") }
    init?(title: String?, author: String?) {
        guard let title = Self.clean(title) else { return nil }
        self.title = title; self.author = Self.clean(author)
    }
    func contains(title: String?, author: String?) -> Bool {
        guard let title = Self.clean(title), CookbookSearch.normalized(title) == CookbookSearch.normalized(self.title) else { return false }
        guard let mine = self.author, let theirs = Self.clean(author) else { return true }
        return CookbookSearch.normalized(mine) == CookbookSearch.normalized(theirs)
    }
    private static func clean(_ text: String?) -> String? {
        let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}

@MainActor enum SourceBooks {
    /// One thing you made from a book: a Recipe, or a Dish without one.
    struct Item: Identifiable {
        let entry: CookbookEntry
        let dish: Dish?
        let page: String?
        let hasRecipe: Bool
        var id: UUID { entry.id }
    }
    private static func recipeBook(_ entry: CookbookEntry) -> SourceBook? {
        guard let details = entry.sourceDetails, details.kind == "cookbook" else { return nil }
        return SourceBook(title: details.name, author: details.author)
    }
    private static func dishBook(_ dish: Dish) -> SourceBook? {
        guard let source = dish.source, source.type == .cookbook else { return nil }
        return SourceBook(title: source.cookbookTitle, author: source.cookbookAuthors)
    }
    /// Most recently used first.
    static func used(entries: [CookbookEntry], dishes: [Dish]) -> [SourceBook] {
        let found = entries.compactMap { entry in recipeBook(entry).map { ($0, entry.updatedAt ?? 0) } }
            + dishes.compactMap { dish in dishBook(dish).map { ($0, dish.source?.updatedAt.timeIntervalSince1970 ?? 0) } }
        var books: [SourceBook] = []
        for (book, _) in found.sorted(by: { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.id < $1.0.id }) {
            if let index = books.firstIndex(where: { $0.contains(title: book.title, author: book.author) }) {
                if books[index].author == nil { books[index].author = book.author }
            } else { books.append(book) }
        }
        return books
    }
    static func items(in book: SourceBook, entries: [CookbookEntry], dishes: [Dish]) -> [Item] {
        let lookup = Dictionary(dishes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var items = entries.filter { entry in recipeBook(entry).map { book.contains(title: $0.title, author: $0.author) } ?? false }
            .map { entry in
                let dish = entry.dishID.flatMap { lookup[$0] }
                return Item(entry: entry, dish: dish, page: entry.sourceDetails?.page ?? dish?.source?.cookbookPage, hasRecipe: true)
            }
        let listed = Set(items.compactMap { $0.dish?.id })
        items += dishes.filter { dish in !listed.contains(dish.id) && (dishBook(dish).map { book.contains(title: $0.title, author: $0.author) } ?? false) }
            .map { dish in
                Item(entry: CookbookEntry(dishID: dish.id, recipeID: dish.id, dishTitle: dish.name, recipeTitle: dish.name, course: nil, cuisine: nil, revision: 0),
                     dish: dish, page: dish.source?.cookbookPage, hasRecipe: false)
            }
        return items.sorted { a, b in
            let x = a.dish?.name ?? a.entry.recipeTitle, y = b.dish?.name ?? b.entry.recipeTitle
            let order = x.localizedStandardCompare(y)
            return order == .orderedSame ? a.id.uuidString < b.id.uuidString : order == .orderedAscending
        }
    }
    /// Your Recipes, from the list already on screen elsewhere when it is recent. Nil when they can't be read.
    static func entries(cache: AccountContentCache?, request: SocialRequest?) async -> [CookbookEntry]? {
        if let cached = cache?.cookbook.value, cache?.cookbook.isFresh() == true { return cached }
        guard let request, let next = try? await CookbookIndex.load(request: request), !Task.isCancelled else { return cache?.cookbook.value }
        cache?.cookbook.store(next)
        return next
    }
}

/// "Recipes from this book", opened from any cookbook Source. Only your own Dishes and Recipes are listed.
struct SourceBookView: View {
    let book: SourceBook
    @Environment(\.socialRequest) private var request
    @Environment(\.accountContentCache) private var cache
    @Query private var dishes: [Dish]
    @State private var entries: [CookbookEntry] = []
    @State private var loaded = false
    @State private var failed = false
    var body: some View {
        let items = SourceBooks.items(in: book, entries: entries, dishes: dishes)
        let count = items.isEmpty ? nil : items.count == 1 ? "1 Recipe" : "\(items.count) Recipes"
        FoodPage {
            HStack(spacing: SGTheme.Space.stack) {
                Image(systemName: SourceChoice.cookbook.symbol).font(.title).foregroundStyle(SGTheme.ColorToken.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                    Text(book.title).font(SGTheme.TypeRole.title).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("book-title")
                    let detail = [book.author, count].compactMap { $0 }.joined(separator: " · ")
                    if !detail.isEmpty { Text(detail).font(SGTheme.TypeRole.body).foregroundStyle(.secondary).accessibilityIdentifier("book-detail") }
                }
            }
            if !items.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        NavigationLink { destination(item) } label: { CookbookRow(entry: item.entry, dish: item.dish, page: item.page ?? "") }
                            .buttonStyle(.plain).accessibilityIdentifier("book-row-\(item.entry.recipeTitle)")
                        Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                    }
                }
            } else if loaded, !failed {
                SGContentState(title: "Nothing from this book yet", symbol: SourceChoice.cookbook.symbol,
                               message: "Choose it as the Source of a Dish or Recipe and it shows here.") { EmptyView() }
            } else if !loaded { SGLoadingState(label: "Opening the book").frame(maxWidth: .infinity) }
            if failed { SGLoadFailure("Couldn’t load your Recipes from this book.", identifier: "book") { Task { await load() } } }
        }.navigationTitle("Recipes").navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in cache?.invalidateRecipes(); Task { await load() } }
    }
    @ViewBuilder private func destination(_ item: SourceBooks.Item) -> some View {
        if let dish = item.dish { DishView(dish: dish, tab: item.hasRecipe ? .recipe : .ranking) }
        else { RecipeDetailView(id: item.entry.recipeID, dishID: item.entry.dishID) }
    }
    private func load() async {
        let next = await SourceBooks.entries(cache: cache, request: request)
        guard !Task.isCancelled else { return }
        if let next { entries = next }
        failed = next == nil && request != nil; loaded = true
    }
}
