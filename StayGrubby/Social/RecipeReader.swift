import SwiftUI
import SwiftData
import Supabase

/// One Recipe reader, shared by the standalone `RecipeDetailView` and the Dish page's Recipe tab
/// (Connected UI Phase 1, November 15, 2026). The model owns loading, Rank My Version, Save and the
/// owner's management actions; hosts choose the header and the navigation chrome.
@MainActor @Observable final class RecipeReaderModel {
    var recipe: Recipe?
    var loaded = false
    var failed = false
    var busy = false
    var management: RecipeManagementSheet?
    var reportTarget: RecipeReportTarget?
    var claim: SocialCookingClaim?
    var list: RankingList?
    var deleting = false
    var deleted = false
    var unlinking = false
    var notice: String?
    /// The Dish this reader was opened for (the Dish page's Recipe tab), if any.
    @ObservationIgnored private(set) var shownForDish: UUID?
    @ObservationIgnored var reservation = UUID()
    @ObservationIgnored private var generation = UUID()

    func cancelPending() { generation = UUID() }

    /// The Recipe by identity (standalone reader, deep links, Saved Recipes).
    func load(id: UUID, request: SocialRequest?) async {
        guard let request else { failed = true; return }
        await fetch { try await RecipeService.recipe("get", id: id, request: request) }
    }
    /// Every Recipe of the Dish this reader was opened for (Recipes per cook, December 10, 2026); one or none for most.
    var dishRecipes: [Recipe] = []
    /// The Dish's Recipe for one cook (`recipes.dish_id`; DISH_ORGANIZATION_PLAN §4a): the Recipe the cook is tied to
    /// (`preferring`) when the Dish has it, else the Dish's first. Nil means the Dish has no Recipe yet.
    func load(dishID: UUID, preferring preferred: UUID? = nil, request: SocialRequest?) async {
        guard let request else { failed = true; return }
        shownForDish = dishID
        var listed: [Recipe] = []
        await fetch {
            var payload = SocialPayload(); payload.dishID = dishID
            let response = try JSONDecoder().decode(DishRecipeResponse.self, from: await request("recipes", "dish", payload))
            listed = response.recipes ?? response.recipe.map { [$0] } ?? []
            return listed.first { $0.id == preferred } ?? response.recipe
        }
        if loaded, !failed { dishRecipes = listed }
    }
    /// Switches the Dish page's Recipe tab to another of the Dish's Recipes (no request; the list is current).
    func show(_ choice: Recipe) { recipe = choice }
    private func fetch(_ work: () async throws -> Recipe?) async {
        let token = UUID(); generation = token; failed = false
        do {
            let next = try await work()
            guard !Task.isCancelled, generation == token else { return }
            recipe = next; loaded = true
        } catch is CancellationError {} catch {
            guard generation == token else { return }
            let offline = (error as? URLError).map { [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed].contains($0.code) } ?? false
            // An owner's last-opened Recipe stays readable offline; anything else is withdrawn.
            if recipe?.isOwner != true || !offline { recipe = nil }
            failed = true
        }
    }
    func begin(context: ModelContext, request: SocialRequest?) async {
        guard let request, let recipe else { return }; busy = true; defer { busy = false }
        do {
            let next = try await RecipeService.begin(id: recipe.id, reservation: reservation, request: request)
            try Task.checkCancellation(); list = try CookingStore.globalRanking(context: context); claim = next
        } catch is CancellationError {} catch { failed = true }
    }
    /// Save keeps a private reference to another creator's Recipe; it never copies it or changes owner.
    func toggleSaved(request: SocialRequest?) async {
        guard let request, let current = recipe, !current.isOwner else { return }; busy = true; defer { busy = false }
        do {
            var payload = SocialPayload(); payload.recipeID = current.id
            _ = try await request("recipes", current.saved ? "unticket" : "ticket", payload)
            try Task.checkCancellation()
            recipe?.saved.toggle()
            NotificationCenter.default.post(name: .recipeSavesChanged, object: nil)
        } catch is CancellationError {} catch { failed = true }
    }
    /// Videos are saved on their own, from the Recipe page, as a normal new revision. Returns what went wrong, if anything.
    func saveVideos(_ videos: [RecipeVideo], request: SocialRequest?) async -> String? {
        let failure = "Couldn’t save the video. Check your connection and try again."
        guard let request, let current = recipe, current.isOwner else { return failure }; busy = true; defer { busy = false }
        do {
            var payload = SocialPayload(); payload.recipeID = current.id; payload.expectedRevision = current.revision; payload.visibility = current.visibility
            payload.recipe = current.content; payload.recipe?.videos = videos
            let next = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "save", payload))
            try Task.checkCancellation(); recipe = next
            if let index = dishRecipes.firstIndex(where: { $0.id == next.id }) { dishRecipes[index] = next }
            PostRecipeRecovery.recipeChanged()
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
            return nil
        } catch is CancellationError { return nil }
        catch let error as PostgrestError where error.code == "PT422" { return "That name contains text that can’t be shared. Change it and try again." }
        catch let error as PostgrestError where error.code == "PT409" { return "This Recipe changed somewhere else. Close it, open it again, then add the video." }
        catch { return failure }
    }
    /// Unlink Recipe: the Dish and the Recipe both stay; only their association goes. On the Dish page the
    /// Recipe tab then shows that the Dish has no Recipe; elsewhere the reader keeps showing the Recipe.
    func unlink(request: SocialRequest?) async {
        guard let request, let recipe, recipe.isOwner, recipe.dishID != nil else { return }; busy = true; defer { busy = false }
        do {
            let next = try await RecipeLibraryService.unlink(recipe, request: request); try Task.checkCancellation()
            self.recipe = shownForDish == nil ? (next ?? recipe) : nil
            notice = "“\(recipe.content.title)” is still in your Recipe Box."
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
        } catch is CancellationError {} catch { notice = "Couldn’t unlink. Try again." }
    }
    func delete(context: ModelContext, relatedDish: Dish?, request: SocialRequest?) async {
        guard let request, let recipe else { return }
        do {
            var payload = SocialPayload(); payload.recipeID = recipe.id
            _ = try await request("recipes", "delete", payload); try Task.checkCancellation()
            // Deleting a Recipe never deletes its Dish (owner P0, Build 6): the Dish stays so Restore can
            // reattach the Recipe to it, and a Dish may exist without a Recipe.
            self.recipe = nil; deleted = true
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
        } catch { failed = true }
    }
}

enum RecipeManagementSheet: Identifiable {
    case edit(Recipe), history(Recipe), link(Recipe), duplicate(Recipe), build(Recipe)
    var id: String { switch self { case .build: "build"; case .edit: "edit"; case .history: "history"; case .link: "link"; case .duplicate: "duplicate" } }
}

extension Notification.Name { static let recipeSavesChanged = Notification.Name("StayGrubby.recipeSavesChanged") }

/// The reader body. `showsHeader` is false inside the Dish page, whose shared header already shows
/// the photo and Dish name; the Recipe title then appears only when it differs from the Dish name.
struct RecipeReaderContent: View {
    let model: RecipeReaderModel
    let recipe: Recipe
    var relatedDish: Dish?
    var linkedCook: CookingAttempt?
    var showsHeader = true
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var context
    private var cooks: Int { relatedDish?.attempts.count ?? 0 }

    /// Rank My Version, and Save for another creator's Recipe, side by side when they fit.
    @ViewBuilder private var actions: some View {
        let component = recipe.content.isComponent
        // A Component is never ranked: it goes into a Dish instead.
        let make = Button {
            if component { model.management = .build(recipe) } else { Task { await model.begin(context: context, request: request) } }
        } label: { Label(component ? "Build a Dish" : "Rank My Version", systemImage: component ? RecipeBoxSection.componentSymbol : "fork.knife").frame(maxWidth: .infinity) }
            .buttonStyle(SGButtonStyle(prominent: true)).disabled(model.busy).accessibilityIdentifier(component ? "component-build-with" : "recipe-make")
        if recipe.isOwner { make } else {
            let save = Button { Task { await model.toggleSaved(request: request) } } label: {
                Label(recipe.saved ? "Saved" : component ? "Save" : "Save Recipe", systemImage: recipe.saved ? "bookmark.fill" : "bookmark").frame(maxWidth: .infinity)
            }.buttonStyle(SGButtonStyle()).disabled(model.busy)
                .accessibilityLabel(recipe.saved ? "Saved Recipe" : "Save Recipe")
                .accessibilityHint(recipe.saved ? "Removes it from Saved Recipes" : "Keeps a reference in Saved Recipes; the creator keeps ownership")
                .accessibilityIdentifier("recipe-save")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: SGTheme.Space.small) { make; save }
                VStack(spacing: SGTheme.Space.small) { make; save }
            }
        }
    }

    var body: some View {
        RecipePage(content: recipe.content,
                   hero: showsHeader ? .recipe(RecipePhoto(id: recipe.content.photoID, dish: relatedDish, name: recipe.content.title, cook: linkedCook, exactCookLink: recipe.linkedAttemptID != nil)) : nil,
                   eyebrow: recipe.content.isComponent ? "Component" : cooks == 0 && recipe.isOwner ? "Not cooked yet" : nil,
                   showsTitle: showsHeader || recipe.content.title != relatedDish?.name,
                   titleFont: showsHeader ? SGTheme.TypeRole.hero : SGTheme.TypeRole.title,
                   credit: RecipeSharingPolicy.creatorCredit(recipe),
                   videoEditing: recipe.isOwner ? RecipeVideoEditing(recipeTitle: recipe.content.title, sourceLink: recipe.content.externalURL) { await model.saveVideos($0, request: request) } : nil,
                   isMine: recipe.isOwner) {
            RecipeTaggedLine(recipe: recipe)
        } stats: {
            // Your cooks from this Recipe, their average score and (owner) its Sous Remakes — the same line
            // as the Dish page, scoped to this Recipe only (December 10, 2026).
            if !recipe.content.isComponent { RecipeStatsRow(recipe: recipe) }
        } actions: { actions } more: {
            MadeWithSection(model: model, recipe: recipe)
            if recipe.content.isComponent, recipe.isOwner { ComponentUsedIn(id: recipe.id) }
            // The cooks themselves, with their scores; the reader shows no separate count or Recipe score.
            if showsHeader, let dish = relatedDish, cooks > 0 {
                Divider()
                DishCooksSection(dish: dish, linksByDestination: true, title: "Your cooks of \(dish.name)")
            }
        } footer: {
            if recipe.isOwner { RecipeForkAttribution(recipeID: recipe.id) }
            let status = "Revision \(recipe.revision) · \(recipe.visibility == "friends" ? "Shared with current Sous Chefs" : recipe.content.isComponent ? "Private Component" : "Private Recipe")"
            if recipe.isOwner {
                // Recipe History one tap from the Recipe itself, not only from the ⋯ menu (December 9, 2026).
                Button { model.management = .history(recipe) } label: {
                    SGWrapStack(spacing: SGTheme.Space.xSmall) {
                        Text(status).foregroundStyle(.secondary)
                        Text("Recipe History").fontWeight(.semibold).foregroundStyle(SGTheme.ColorToken.accent)
                    }.font(SGTheme.TypeRole.secondary).frame(minHeight: SGTheme.Size.minimumTap, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("\(status). Recipe History").accessibilityIdentifier("recipe-history-link")
            } else {
                Text(status).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            }
        }
    }
}

/// Owner management and sharing in the navigation bar, for any host showing a Recipe.
struct RecipeReaderToolbar: ToolbarContent {
    let model: RecipeReaderModel
    /// On a Dish page: Edit Dish leads the menu so Edit Dish and Edit Recipe are offered on both tabs.
    var editDish: (() -> Void)? = nil
    /// Unlink is offered only once its server action is live (`FeatureFlag.recipeRecovery`).
    @Environment(\.featureFlags) private var flags
    var body: some ToolbarContent {
        if let recipe = model.recipe {
            RecipeToolbarActions(url: recipe.visibility == "friends" ? AppRoute.recipeURL(recipe.id) : nil, sendContent: recipe.visibility == "friends" ? .recipe(recipe.id) : nil, disabled: model.busy) {
                DishEditMenuItems(editDish: editDish, editRecipe: recipe.isOwner ? { model.management = .edit(recipe) } : nil,
                                  recipeTitle: recipe.content.isComponent ? "Edit Component" : "Edit Recipe", recipeSymbol: editDish == nil ? "pencil" : "book", dishIdentifier: "recipe-edit-dish", recipeIdentifier: "recipe-edit")
            } organize: {
                if recipe.isOwner {
                    Button("Recipe History", systemImage: "clock") { model.management = .history(recipe) }.accessibilityIdentifier("recipe-history")
                    Button(recipe.content.isComponent ? "Save as New Component" : "Save as New Recipe", systemImage: "document.on.document") { model.management = .duplicate(recipe) }.accessibilityIdentifier("recipe-save-new")
                    // Unlink is never a destructive action and is listed apart from Delete.
                    if flags.isOn(.recipeRecovery), !recipe.content.isComponent {
                        if recipe.dishID != nil {
                            Button("Unlink from Dish", systemImage: "link") { model.unlinking = true }.accessibilityIdentifier("recipe-unlink")
                        } else {
                            // Relink: a Recipe without a Dish can join any Dish that has no Recipe.
                            Button("Choose a Dish", systemImage: "fork.knife") { model.management = .link(recipe) }.accessibilityIdentifier("recipe-choose-dish")
                        }
                    }
                }
            } remove: {
                if recipe.isOwner {
                    Button(recipe.content.isComponent ? "Delete Component" : "Delete Recipe", systemImage: "trash", role: .destructive) { model.deleting = true }.accessibilityIdentifier("recipe-delete")
                } else {
                    Button("Report Recipe", systemImage: "flag") {
                        model.reportTarget = .init(id: recipe.id, revision: recipe.revision)
                    }.accessibilityIdentifier("social-report-recipe")
                }
            }
        }
    }
}

/// Sheets and confirmations for the reader's actions.
private struct RecipeReaderPresentation: ViewModifier {
    @Bindable var model: RecipeReaderModel
    var relatedDish: Dish?
    var reload: () async -> Void
    @Environment(\.socialRequest) private var request
    @Environment(\.modelContext) private var context
    @Environment(\.featureFlags) private var flags
    private var dishName: String { relatedDish?.name ?? "its Dish" }
    /// Delete always names the Recipe and what happens; Unlink is offered as the alternative when the Recipe has a Dish.
    private var isComponent: Bool { model.recipe?.content.isComponent == true }
    private var deleteMessage: String {
        let recovery = flags.isOn(.recipeRecovery)
        if isComponent {
            return (recovery ? "It moves to Recently Deleted in your Recipe Box for 30 days, then is deleted permanently." : "This permanently deletes the Component. It can’t be undone.") + " Dishes made with it keep their full Recipe."
        }
        let alternative = recovery && model.recipe?.dishID != nil ? " To keep the Recipe and only remove it from \(dishName), choose Unlink from Dish instead." : ""
        return recovery
            ? "It moves to Recently Deleted in your Recipe Box for 30 days, then is deleted permanently. Your Dishes, cooks and rankings stay.\(alternative)"
            : "This permanently deletes the Recipe and its Recipe History. It can’t be undone. Your Dishes, cooks and rankings stay."
    }
    func body(content: Content) -> some View {
        content
            .recipeReportSheet($model.reportTarget, reload: reload)
            .sheet(item: $model.management, onDismiss: { Task { await reload() } }) { sheet in
                switch sheet {
                case .edit(let r): RecipeEditor(recipe: r) { model.recipe = $0 }
                case .history(let r): RecipeHistoryView(recipe: r) { model.recipe = $0 }
                case .link(let r): RecipeDishChooser(recipe: r) { model.recipe = $0 }
                case .duplicate(let r): RecipeEditor(draft: r.content, initiallyShared: false) { _ in }
                case .build(let r): BuildDishFlow(start: .with(r))
                }
            }
            .sheet(item: $model.claim, onDismiss: { model.reservation = UUID() }) { claim in
                // Rank My Version cooks into this Recipe's own Dish (its identity even before a Dish row exists).
                if let list = model.list {
                    AddCookingView(list: list, dish: relatedDish,
                                   newDishID: relatedDish == nil && model.recipe?.isOwner == true ? model.recipe?.dishID : nil, origin: claim)
                }
            }
            .confirmationDialog("Unlink “\(model.recipe?.content.title ?? "Recipe")” from \(dishName)?", isPresented: $model.unlinking, titleVisibility: .visible) {
                Button("Unlink Recipe") { Task { await model.unlink(request: request) } }.accessibilityIdentifier("recipe-unlink-confirm")
            } message: { Text("The Recipe stays in your Recipe Box with its photos and Recipe History. \(dishName) keeps its cooks and rankings.") }
            .confirmationDialog("Delete “\(model.recipe?.content.title ?? "Recipe")”?", isPresented: $model.deleting, titleVisibility: .visible) {
                Button(isComponent ? "Delete Component" : "Delete Recipe", role: .destructive) { Task { await model.delete(context: context, relatedDish: relatedDish, request: request) } }
                    .accessibilityIdentifier("recipe-delete-confirm")
            } message: { Text(deleteMessage) }
            .alert("Recipe", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) { Button("OK") { model.notice = nil } } message: { Text(model.notice ?? "") }
    }
}
extension View {
    func recipeReaderPresentation(_ model: RecipeReaderModel, relatedDish: Dish?, reload: @escaping () async -> Void) -> some View {
        modifier(RecipeReaderPresentation(model: model, relatedDish: relatedDish, reload: reload))
    }
}
