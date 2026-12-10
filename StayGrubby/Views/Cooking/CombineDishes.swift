import SwiftUI
import SwiftData

/// Combine Dishes (DISH_ORGANIZATION_PLAN §4, owner decisions December 10, 2026): choose Dishes that are really one,
/// pick one of their names or type a new one, and they become cooks of a single Dish. Every cook keeps its score,
/// rank, photos, notes and Recipe; nothing is combined automatically (D7); Undo is offered for a few seconds (D3).
struct CombineDishesRequest: Identifiable {
    let id = UUID()
    /// Dishes ticked when the picker opens.
    var preselected: Set<UUID> = []
    /// Opened from a Dish page: that Dish is the one kept (its page stays open), whatever the name.
    var keep: UUID? = nil
}

@MainActor enum CombineDishesService {
    struct Done {
        let undo: DishIdentityStore.CombineUndo
        /// The absorbed Dishes in `undo.absorbed` order, so Undo can send each Recipe back to its recreated Dish.
        let absorbedIDs: [UUID]
        let recipeMoves: [(recipe: UUID, from: UUID)]
        let name: String
        let dishCount: Int
    }
    enum Failure: LocalizedError {
        case offline, changed, folders(Int)
        var errorDescription: String? {
            switch self {
            case .offline: "Combining Dishes moves their Recipes too, so it needs a connection. Try again when you’re online."
            case .changed: "These Dishes changed. Nothing was combined. Try again."
            case .folders(let count): "Together these Dishes are in \(count) folders, and a Dish can be in \(DishCollectionPolicy.maximumPerDish). Remove some folders first."
            }
        }
    }

    /// The Dish that stays: the one asked for, else the one whose name was chosen, else the one with the best-ranked
    /// cook (so the most familiar Dish keeps its identity).
    static func survivor(of dishes: [Dish], name: String, keep: UUID?) -> Dish? {
        if let keep, let kept = dishes.first(where: { $0.id == keep }) { return kept }
        let key = DishCollectionPolicy.key(name)
        if let named = dishes.first(where: { DishCollectionPolicy.key($0.name) == key }) { return named }
        func best(_ dish: Dish) -> Int {
            dish.attempts.compactMap { cook in
                cook.rankedItem.flatMap { item in item.list?.orderedItems.firstIndex { $0.id == item.id } }
            }.min() ?? .max
        }
        return dishes.min { (best($0), $0.createdAt) < (best($1), $1.createdAt) }
    }

    /// Recipes first (each one's home Dish becomes the kept Dish), then the local combine; any failure puts the moved
    /// Recipes back, so the Dishes are either combined with their Recipes or left exactly as they were.
    static func combine(_ dishes: [Dish], named name: String, keep: UUID?, request: SocialRequest?, context: ModelContext) async throws -> Done {
        guard dishes.count > 1, let survivor = survivor(of: dishes, name: name, keep: keep) else { throw DishIdentityStore.CombineError.invalid }
        let folders = Set(dishes.flatMap(\.collections).map(DishCollectionPolicy.key)).count
        guard folders <= DishCollectionPolicy.maximumPerDish else { throw Failure.folders(folders) }
        var owned: [UUID: [UUID]] = [:]
        if let request {
            for dish in dishes {
                var payload = SocialPayload(); payload.dishID = dish.id
                do {
                    let response = try JSONDecoder().decode(DishRecipeResponse.self, from: await request("recipes", "dish", payload))
                    owned[dish.id] = (response.recipes ?? [response.recipe].compactMap { $0 }).filter(\.isOwner).map(\.id)
                } catch is URLError { throw Failure.offline }
            }
        }
        // A cook without its own Recipe tie follows its Dish's Recipe when that Dish had exactly one.
        let ties = owned.compactMapValues { $0.count == 1 ? $0[0] : nil }
        var moves: [(recipe: UUID, from: UUID)] = []
        do {
            for dish in dishes where dish.id != survivor.id {
                for recipe in owned[dish.id] ?? [] {
                    try await setDish(recipe, to: survivor.id, request: request)
                    moves.append((recipe, dish.id))
                }
            }
            let absorbedIDs = dishes.map(\.id).filter { $0 != survivor.id }
            let undo = try DishIdentityStore.combine(dishes, into: survivor, named: name, recipes: ties, context: context)
            if !moves.isEmpty { NotificationCenter.default.post(name: .socialContentChanged, object: nil) }
            return Done(undo: undo, absorbedIDs: absorbedIDs, recipeMoves: moves, name: survivor.name, dishCount: dishes.count)
        } catch {
            for move in moves.reversed() { try? await setDish(move.recipe, to: move.from, request: request) }
            if error is URLError { throw Failure.offline }
            if let failure = error as? DishIdentityStore.CombineError, case .tooManyFolders(let count) = failure { throw Failure.folders(count) }
            throw error
        }
    }

    /// Undo: the Dishes come back (new internal IDs, D3) and each moved Recipe returns to its Dish. Returns false when a
    /// Recipe couldn't be moved back (the Dishes are back either way).
    static func undo(_ done: Done, request: SocialRequest?, context: ModelContext) async throws -> Bool {
        let recreated = try DishIdentityStore.undoCombine(done.undo, context: context)
        let newID = Dictionary(uniqueKeysWithValues: zip(done.absorbedIDs, recreated.map(\.id)))
        var complete = true
        for move in done.recipeMoves {
            guard let target = newID[move.from] else { complete = false; continue }
            do { try await setDish(move.recipe, to: target, request: request) } catch { complete = false }
        }
        if !done.recipeMoves.isEmpty { NotificationCenter.default.post(name: .socialContentChanged, object: nil) }
        return complete
    }

    private static func setDish(_ recipe: UUID, to dish: UUID, request: SocialRequest?) async throws {
        guard let request else { throw URLError(.notConnectedToInternet) }
        var payload = SocialPayload(); payload.recipeID = recipe; payload.recipeDishID = dish
        let moved = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "set_dish", payload))
        guard moved.dishID == dish else { throw Failure.changed }
    }
}

/// Step 1 chooses the Dishes; step 2 names the combined Dish.
struct CombineDishesSheet: View {
    let request: CombineDishesRequest
    let onCombined: (CombineDishesService.Done) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.socialRequest) private var socialRequest
    @Query(sort: \Dish.name) private var dishes: [Dish]
    @State private var selected: Set<UUID>
    @State private var search = ""
    @State private var naming = false

    init(request: CombineDishesRequest, onCombined: @escaping (CombineDishesService.Done) -> Void) {
        self.request = request; self.onCombined = onCombined
        _selected = State(initialValue: request.preselected)
    }
    private var chosen: [Dish] { dishes.filter { selected.contains($0.id) } }

    var body: some View {
        NavigationStack {
            DishPickerList(dishes: dishes, query: search, selection: .multiple($selected)) {
                VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    Text("Choose the Dishes that are really one. They become cooks of a single Dish, and each cook keeps its score and rank.")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    SGSectionHeader(title: selected.count == 1 ? "1 Dish selected" : "\(selected.count) Dishes selected").padding(.top, SGTheme.Space.small)
                }.padding(.bottom, SGTheme.Space.xSmall)
            }
            .safeAreaInset(edge: .top) {
                SGSearchField(placeholder: "Search dishes", text: $search, identifier: "combine-dish-search")
                    .padding(SGTheme.Space.medium).background(SGTheme.ColorToken.background)
            }
            .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
            .navigationTitle("Combine Dishes").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Next") { naming = true }.disabled(chosen.count < 2).accessibilityIdentifier("combine-next")
                }
            }
            .navigationDestination(isPresented: $naming) {
                CombineDishesNameStep(dishes: chosen, keep: request.keep) { done in onCombined(done); dismiss() }
                    .environment(\.socialRequest, socialRequest)
            }
        }
    }
}

private struct CombineDishesNameStep: View {
    let dishes: [Dish]
    let keep: UUID?
    let onCombined: (CombineDishesService.Done) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.socialRequest) private var request
    /// A selected Dish's name, or nil for a new name.
    @State private var choice: UUID?
    @State private var newName = ""
    @State private var busy = false
    @State private var error: String?

    init(dishes: [Dish], keep: UUID?, onCombined: @escaping (CombineDishesService.Done) -> Void) {
        self.dishes = dishes; self.keep = keep; self.onCombined = onCombined
        _choice = State(initialValue: keep ?? dishes.first?.id)
    }
    private var name: String? {
        let raw = choice.flatMap { id in dishes.first { $0.id == id }?.name } ?? newName
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : String(clean.prefix(200))
    }
    private var cookCount: Int { dishes.reduce(0) { $0 + $1.attempts.count } }
    private var folderCount: Int { Set(dishes.flatMap(\.collections).map(DishCollectionPolicy.key)).count }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SGTheme.Space.small) {
                SGSectionHeader(title: "Name the Dish")
                ForEach(dishes) { dish in
                    Button { choice = dish.id } label: { DishPickerRow(dish: dish, accessory: .check(choice == dish.id)) }
                        .buttonStyle(.plain).disabled(busy)
                        .accessibilityAddTraits(choice == dish.id ? .isSelected : []).accessibilityIdentifier("combine-name-\(dish.name)")
                }
                Button { choice = nil } label: {
                    HStack(spacing: SGTheme.Space.small) {
                        Text("New name").font(SGTheme.TypeRole.headline).foregroundStyle(SGTheme.ColorToken.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: choice == nil ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(choice == nil ? SGTheme.ColorToken.accent : .secondary).accessibilityHidden(true)
                    }.frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(busy)
                .accessibilityAddTraits(choice == nil ? .isSelected : []).accessibilityIdentifier("combine-name-new")
                if choice == nil {
                    TextField("Dish name, like Risotto", text: $newName)
                        .autocorrectionDisabled().font(SGTheme.TypeRole.title).sgField().disabled(busy)
                        .accessibilityIdentifier("combine-new-name")
                }
                VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    Text("\(cookCount == 1 ? "1 cook" : "\(cookCount) cooks") · each keeps its score and rank")
                        .font(SGTheme.TypeRole.headline).accessibilityIdentifier("combine-preview")
                    Text("Cooks keep their names, photos, notes, Recipes, scores and ranks. A cook without a name takes its old Dish name. You can separate them again later.")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    if folderCount > DishCollectionPolicy.maximumPerDish {
                        Text(CombineDishesService.Failure.folders(folderCount).errorDescription ?? "")
                            .font(SGTheme.TypeRole.secondary).foregroundStyle(SGTheme.ColorToken.accent)
                            .accessibilityIdentifier("combine-folder-limit")
                    }
                }.padding(.top, SGTheme.Space.medium)
                Button { Task { await combine() } } label: {
                    HStack(spacing: SGTheme.Space.xSmall) {
                        if busy { ProgressView() }
                        Text(busy ? "Combining…" : "Combine \(dishes.count) Dishes")
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(SGButtonStyle(prominent: true))
                .disabled(busy || name == nil || folderCount > DishCollectionPolicy.maximumPerDish)
                .padding(.top, SGTheme.Space.small).accessibilityIdentifier("combine-confirm")
            }
            .frame(maxWidth: SGTheme.Size.contentMaximum).padding(SGTheme.Space.medium).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
        .navigationTitle("Combine Dishes").navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(busy)
        .alert("Couldn’t combine", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }

    private func combine() async {
        guard let name else { return }
        busy = true; defer { busy = false }
        do { onCombined(try await CombineDishesService.combine(dishes, named: name, keep: keep, request: request, context: context)) }
        catch let failure as CombineDishesService.Failure { error = failure.errorDescription }
        catch { self.error = "Nothing was combined. Try again." }
    }
}

/// Presents Combine Dishes and, afterwards, a short Undo toast on the same screen.
struct CombineDishesPresenter: ViewModifier {
    @Binding var request: CombineDishesRequest?
    @Environment(\.modelContext) private var context
    @Environment(\.socialRequest) private var socialRequest
    @Environment(\.sgReduceMotion) private var reduceMotion
    @State private var done: CombineDishesService.Done?
    @State private var undoing = false
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .sheet(item: $request) { request in
                CombineDishesSheet(request: request) { result in done = result }
            }
            .overlay(alignment: .bottom) {
                if let done {
                    SGUndoToast(text: "Combined \(done.dishCount) Dishes into \(done.name)", busy: undoing) { Task { await undo(done) } }
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .task(id: done.undo.survivorID) {
                            try? await Task.sleep(for: .seconds(10))
                            if !undoing { self.done = nil }
                        }
                }
            }
            .animation(reduceMotion ? nil : SGTheme.Motion.standard, value: done?.undo.survivorID)
            .alert("Undo", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") { message = nil } } message: { Text(message ?? "") }
    }

    private func undo(_ result: CombineDishesService.Done) async {
        undoing = true; defer { undoing = false; done = nil }
        do {
            if !(try await CombineDishesService.undo(result, request: socialRequest, context: context)) {
                message = "The Dishes are separate again, but a Recipe stayed on \(result.name). Open the Recipe to move it."
            }
        } catch { message = "Couldn’t undo. The Dishes stay combined; you can separate cooks from the Dish page." }
    }
}

extension View {
    func combineDishes(_ request: Binding<CombineDishesRequest?>) -> some View { modifier(CombineDishesPresenter(request: request)) }
}

/// A short confirmation with Undo, shown at the bottom of the screen (no StayGrubby toast existed before).
struct SGUndoToast: View {
    let text: String
    var busy = false
    let undo: () -> Void
    var body: some View {
        HStack(spacing: SGTheme.Space.small) {
            Text(text).font(SGTheme.TypeRole.body).foregroundStyle(SGTheme.ColorToken.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Button(action: undo) {
                if busy { ProgressView() } else { Text("Undo").font(SGTheme.TypeRole.headline) }
            }
            .foregroundStyle(SGTheme.ColorToken.accent).disabled(busy)
            .frame(minWidth: SGTheme.Size.minimumTap, minHeight: SGTheme.Size.minimumTap)
            .accessibilityIdentifier("toast-undo")
        }
        .padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.xSmall)
        .background(SGTheme.ColorToken.elevatedSurface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: SGTheme.Radius.card).stroke(SGTheme.ColorToken.border))
        .shadow(color: SGTheme.ColorToken.shadow, radius: 8, y: 2)
        .frame(maxWidth: SGTheme.Size.contentMaximum)
        .padding(.horizontal, SGTheme.Space.medium).padding(.bottom, SGTheme.Space.small)
        .accessibilityElement(children: .contain).accessibilityIdentifier("combine-toast")
    }
}
