import SwiftUI

/// Names and makers only, for a copy of a Recipe that can't be changed (a post, a past cook, an old revision).
struct MadeWithLines: View {
    let items: [RecipeMadeWith]
    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                SGSectionHeader(title: "Made with")
                ForEach(items) { MadeWithLabel(item: $0) }
            }.accessibilityElement(children: .contain).accessibilityIdentifier("recipe-made-with")
        }
    }
}
private struct MadeWithLabel: View {
    let item: RecipeMadeWith
    /// The Component has a newer version than the one this Recipe was made with.
    var hasNewer = false
    var opens = false
    var body: some View {
        HStack(spacing: SGTheme.Space.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(SGTheme.TypeRole.headline).foregroundStyle(SGTheme.ColorToken.primaryText)
                if let detail = item.detail { Text(detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
                if hasNewer { Text("Newer version available").font(.caption.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent) }
            }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if opens { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true) }
        }.frame(minHeight: opens ? SGTheme.Size.minimumTap : nil).contentShape(Rectangle())
    }
}

/// The Components a Recipe was built from. The owner can choose a version or swap one; anyone else can open the ones
/// they're allowed to see (the server checks again).
struct MadeWithSection: View {
    let model: RecipeReaderModel
    let recipe: Recipe
    @Environment(\.socialRequest) private var request
    @Environment(\.accountContentCache) private var cache
    /// Current revision of each Component that could be read.
    @State private var current: [UUID: Int] = [:]
    private var items: [RecipeMadeWith] { recipe.content.madeWith ?? [] }
    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SGSectionHeader(title: "Made with")
                ForEach(items) { item in
                    if let id = item.recipeID {
                        NavigationLink {
                            if recipe.isOwner { MadeWithDetail(model: model, recipe: recipe, item: item, id: id) } else { RecipeDetailView(id: id) }
                        } label: { MadeWithLabel(item: item, hasNewer: isNewer(item), opens: true).padding(.vertical, SGTheme.Space.small) }
                            .buttonStyle(.plain).accessibilityIdentifier("made-with-\(item.title)")
                    } else { MadeWithLabel(item: item).padding(.vertical, SGTheme.Space.small) }
                    Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                }
            }.accessibilityElement(children: .contain).accessibilityIdentifier("recipe-made-with")
                .task(id: items) { await load() }
        }
    }
    private func isNewer(_ item: RecipeMadeWith) -> Bool {
        guard let id = item.recipeID, let now = current[id], let made = item.revision else { return false }
        return now > made
    }
    /// Your own Components come from the library already loaded; only the rest are read, one at a time.
    private func load() async {
        guard recipe.isOwner, let request else { return }
        let fresh = cache?.cookbook.isFresh() == true ? cache?.cookbook.value ?? [] : []
        for id in items.compactMap(\.recipeID) where !Task.isCancelled {
            if let entry = fresh.first(where: { $0.recipeID == id }) { current[id] = entry.revision }
            else if let next = try? await ComponentLibrary.current(id, request: request) { current[id] = next.revision }
        }
    }
}

/// One Component of your Recipe: the version when you made it and the current one. Nothing changes until you pick.
private struct MadeWithDetail: View {
    nonisolated enum Version: Hashable { case made, current }
    let model: RecipeReaderModel
    let recipe: Recipe
    let item: RecipeMadeWith
    let id: UUID
    @Environment(\.socialRequest) private var request
    @Environment(\.dismiss) private var dismiss
    @State private var made: RecipeContent?
    @State private var now: Recipe?
    @State private var loaded = false
    @State private var version = Version.made
    @State private var rebuilding: BuildDishStart?
    @State private var rebuilt: Recipe?
    private var hasNewer: Bool { if let now, let revision = item.revision { now.revision > revision } else { false } }
    private var shown: RecipeContent? { version == .current ? now?.content : made ?? now?.content }

    var body: some View {
        FoodPage {
            if let shown {
                if hasNewer, made != nil {
                    Picker("Version", selection: $version) {
                        Text("When You Made It").tag(Version.made); Text("Current Version").tag(Version.current)
                    }.pickerStyle(.segmented).accessibilityIdentifier("made-with-version")
                }
                RecipeCopyPage(content: shown, credit: item.creatorName, note: note) {
                    if version == .current, hasNewer, let made, let now { changes(.init(from: made, to: now.content)) }
                    actions
                } footer: { EmptyView() }
            } else if !loaded { SGLoadingState(label: "Loading Component") } else {
                Text("\(item.title) can’t be opened anymore. Your Recipe still has everything it was made with.").font(SGTheme.TypeRole.body)
                swapButton
            }
        }.navigationTitle("Made With").navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .sheet(item: $rebuilding, onDismiss: { if let rebuilt { model.recipe = rebuilt; dismiss() } }) { BuildDishFlow(start: $0) { rebuilt = $0 } }
    }
    private var note: String {
        if !hasNewer { return "This is the version in your Recipe." }
        return version == .made ? "This is the version in your Recipe. It stays until you choose another." : "This is newer than the version in your Recipe."
    }
    @ViewBuilder private var actions: some View {
        if version == .current, hasNewer, let now {
            Button {
                var part = DishPart(now); part.batch = ComponentBatch(stored: item.batch) ?? .one
                rebuilding = .rebuild(recipe, item, part)
            } label: { Text("Use the Current Version").frame(maxWidth: .infinity) }
                .buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("made-with-use-current")
        }
        swapButton
        if now != nil {
            NavigationLink { RecipeDetailView(id: id) } label: { Label("Open Component", systemImage: "book.closed").frame(maxWidth: .infinity) }
                .buttonStyle(SGButtonStyle()).accessibilityIdentifier("made-with-open")
        }
    }
    private var swapButton: some View {
        Button { rebuilding = .rebuild(recipe, item, nil) } label: { Label("Swap for Another", systemImage: "arrow.left.arrow.right").frame(maxWidth: .infinity) }
            .buttonStyle(SGButtonStyle()).accessibilityIdentifier("made-with-swap")
    }
    @ViewBuilder private func changes(_ value: ComponentChanges) -> some View {
        if !value.isEmpty {
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                Text("What changed").font(SGTheme.TypeRole.headline)
                ForEach(Array(value.removed.enumerated()), id: \.offset) { _, line in Text("Was: \(line)").strikethrough().foregroundStyle(.secondary) }
                ForEach(Array(value.added.enumerated()), id: \.offset) { _, line in Text("Now: \(line)") }
            }.font(SGTheme.TypeRole.body).frame(maxWidth: .infinity, alignment: .leading).padding(SGTheme.Space.medium)
                .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field))
                .accessibilityElement(children: .contain).accessibilityIdentifier("made-with-changes")
        }
    }
    private func load() async {
        guard !loaded, let request else { loaded = true; return }
        if let revision = item.revision { made = try? await ComponentLibrary.version(id, revision: revision, request: request) }
        now = try? await ComponentLibrary.current(id, request: request)
        if !Task.isCancelled { loaded = true }
    }
}

/// The owner's Recipes that use a Component. Changing the Component never changes them.
struct ComponentUsedIn: View {
    let id: UUID
    @Environment(\.socialRequest) private var request
    @Environment(\.accountContentCache) private var cache
    @State private var entries: [CookbookEntry]?
    private var using: [CookbookEntry] { ComponentUse.recipes(using: id, in: entries ?? cache?.cookbook.value ?? []) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !using.isEmpty {
                SGSectionHeader(title: "Used in")
                ForEach(using) { entry in
                    NavigationLink { RecipeDetailView(id: entry.recipeID) } label: { SGDestinationLabel(title: entry.recipeTitle, subtitle: entry.cuisine ?? "", symbol: "fork.knife") }
                        .buttonStyle(.plain).accessibilityIdentifier("component-used-in-\(entry.recipeTitle)")
                }
                Text("These keep the version they were made with until you choose the new one.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).padding(.top, SGTheme.Space.xSmall)
            }
        }.task {
            guard cache?.cookbook.isFresh() != true, let request, let next = try? await CookbookIndex.load(request: request) else { return }
            entries = next; cache?.cookbook.store(next)
        }
    }
}
