import SwiftUI
import SwiftData

/// The app-wide + (owner decision, December 28, 2026). It sits in the tab bar, so New Dish, New Cook, New Recipe,
/// Build a Dish and Combine Dishes are offered on every tab and on every page pushed inside one. Applied once, at the root.
/// + opens a small sheet of choices over whatever is on screen; finishing or cancelling returns there.
struct CreateHost: ViewModifier {
    @Binding var isChoosing: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.accountContentCache) private var cache
    @State private var list: RankingList?
    @State private var rankedDishes: [Dish] = []
    /// What to open once the sheet on screen has closed (two sheets never overlap).
    @State private var next: CreateStep?
    @State private var newDish: RankingList?
    @State private var choosingDish = false
    @State private var cookingAgain: Dish?
    @State private var newRecipe = false
    @State private var building: BuildDishStart?
    @State private var combining: CombineDishesRequest?
    @State private var error: String?

    func body(content: Content) -> some View {
        content
            .environment(\.rankNewDish, { open(.dish) })
            // The library is prepared here because the app opens on The Pass: + and ranking a Sous Chef's Dish
            // must work before Grub Rank has ever been on screen. `prepare` is idempotent.
            .task { list = try? CookingStore.prepare(context: context) }
            .onChange(of: isChoosing) { _, choosing in if choosing { refresh() } }
            .sheet(isPresented: $isChoosing, onDismiss: advance) {
                SGCreateSheet(choices: choices)
            }
            .sheet(item: $newDish, onDismiss: advance) { list in
                // Rank a Dish → the owner chose an existing Dish: continue as another cook of it.
                AddCookingView(list: list, chooseExisting: { dish in
                    refresh(); next = dish.map(CreateStep.cookAgain) ?? .cook; newDish = nil
                })
            }
            .sheet(isPresented: $choosingDish, onDismiss: advance) {
                DishSelectionView(dishes: rankedDishes, onSelect: { next = .cookAgain($0); choosingDish = false },
                                  onCancel: { choosingDish = false }, title: "New Cook")
            }
            .sheet(item: $cookingAgain) { dish in if let list { CookAgainFlow(list: list, dish: dish) } }
            .sheet(isPresented: $newRecipe) { AddRecipeFlow(context: .library, entries: cache?.cookbook.value ?? []) }
            .sheet(item: $building) { BuildDishFlow(start: $0) }
            .combineDishes($combining, bottomInset: SGTheme.Size.tabBarClearance)
            .alert("Couldn't open your kitchen", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
    }

    private var choices: [SGCreateChoice] {
        CreateStep.offered(rankedDishCount: rankedDishes.count).map { step in
            SGCreateChoice(title: step.title, detail: step.detail, symbol: step.symbol, identifier: step.identifier) {
                next = step; isChoosing = false
            }
        }
    }
    private func advance() {
        guard let step = next else { return }
        next = nil; open(step)
    }
    private func open(_ step: CreateStep) {
        do {
            let list = try list ?? CookingStore.prepare(context: context)
            self.list = list
            switch step {
            case .dish: newDish = list
            case .cook: choosingDish = true
            case .cookAgain(let dish): cookingAgain = dish
            case .recipe: newRecipe = true
            case .build: building = .choose
            case .combine: combining = CombineDishesRequest()
            }
        } catch { self.error = error.localizedDescription }
    }
    /// Read when + opens, not observed: the root never re-renders because a Dish changed.
    private func refresh() {
        guard let id = (list ?? (try? CookingStore.prepare(context: context)))?.id else { rankedDishes = []; return }
        let dishes = (try? context.fetch(FetchDescriptor<Dish>(sortBy: [SortDescriptor(\.name)]))) ?? []
        rankedDishes = dishes.filter { dish in dish.attempts.contains { $0.rankedItem?.list?.id == id } }
    }
}

/// Everything + can start.
enum CreateStep {
    case dish, cook, cookAgain(Dish), recipe, build, combine

    /// New Cook needs a ranked Dish to cook again; Combine Dishes needs two.
    static func offered(rankedDishCount count: Int) -> [CreateStep] {
        [.dish] + (count > 0 ? [.cook] : []) + [.recipe, .build] + (count > 1 ? [.combine] : [])
    }
    var title: String {
        switch self {
        case .dish: "New Dish"
        case .cook, .cookAgain: "New Cook"
        case .recipe: "New Recipe"
        case .build: "Build a Dish"
        case .combine: "Combine Dishes"
        }
    }
    var detail: String {
        switch self {
        case .dish: "Rank something you cooked"
        case .cook, .cookAgain: "Cook one of your Dishes again"
        case .recipe: "Save a Recipe, cooked or not"
        case .build: "Put sauces, proteins and sides together"
        case .combine: "Join Dishes that are really the same"
        }
    }
    var symbol: String {
        switch self {
        case .dish: "fork.knife"
        case .cook, .cookAgain: "arrow.triangle.2.circlepath"
        case .recipe: "book"
        case .build: RecipeBoxSection.componentSymbol
        case .combine: "arrow.triangle.merge"
        }
    }
    var identifier: String {
        switch self {
        case .dish: "new-dish"
        case .cook, .cookAgain: "new-cook"
        case .recipe: "new-recipe"
        case .build: "build-dish"
        case .combine: "combine-dishes"
        }
    }
}

private struct RankNewDishKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
    /// Opens Rank a Dish from anywhere (Grub Rank's first-Dish button uses it).
    var rankNewDish: () -> Void {
        get { self[RankNewDishKey.self] } set { self[RankNewDishKey.self] = newValue }
    }
}
