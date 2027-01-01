import SwiftUI

/// New Component: a name is enough for a starting draft, or paste how it's made, write it by hand, or take a part
/// of a Recipe you already have. Every path ends in the normal Recipe editor before anything is saved.
struct NewComponentView: View {
    /// Describe It opens this with the part it suggested.
    var suggestedName = ""
    /// Called once the Component is saved and its editor has closed.
    let onSaved: (Recipe) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scoreMilestoneScope) private var scope
    @Environment(\.recipeImportRequest) private var importRequest
    @Environment(\.componentAIRequest) private var aiRequest
    @State private var text = ""
    @State private var acknowledged = false
    @State private var working = false
    @State private var failure: RecipeImportFailure?
    @State private var draft: ComponentDraft?
    @State private var saved: Recipe?
    @State private var taking = false
    @State private var operation: Task<Void, Never>?
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                    if acknowledged { composer } else { RecipeAIDisclosure(acknowledged: $acknowledged, manualTitle: "Write It Myself", manual: writeByHand) }
                    Button { taking = true } label: {
                        SGDestinationLabel(title: "Take it from a Recipe you have", subtitle: "Keep just the sauce, the crust or the side", symbol: "scissors")
                    }.buttonStyle(.plain).disabled(working).accessibilityIdentifier("component-take")
                }.padding(SGTheme.Space.readingMargin).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
            .navigationTitle("New Component").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("component-cancel") } }
            .navigationDestination(isPresented: $taking) { TakeComponentView { draft = ComponentDraft(content: $0) } }
        }
        .onAppear { acknowledged = RecipeImportConsent.acknowledged(scope: scope); if text.isEmpty { text = suggestedName } }
        .onDisappear { operation?.cancel() }
        .sheet(item: $draft, onDismiss: { if let saved { onSaved(saved); dismiss() } }) { item in
            RecipeEditor(draft: item.content, importReview: item.review) { saved = $0 }
        }
    }

    @ViewBuilder private var composer: some View {
        Text("Type a name, like “cast iron steak, medium rare”, or paste how you make it. You’ll review everything before saving.").foregroundStyle(.secondary)
        TextEditor(text: $text).font(SGTheme.TypeRole.reading).frame(minHeight: 140).padding(8)
            .scrollContentBackground(.hidden).background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field))
            .accessibilityLabel("Component name or text").accessibilityIdentifier("component-text").disabled(working)
        if working {
            ProgressView("Writing your Component…").accessibilityIdentifier("component-progress")
            Button("Stop") { operation?.cancel(); working = false }.frame(minHeight: SGTheme.Size.minimumTap)
        } else {
            SGSideBySide {
                Button { write() } label: { Text("Create with AI").sgLineLimit(1).frame(maxWidth: .infinity) }.buttonStyle(SGButtonStyle(prominent: true))
                    .disabled(trimmed.isEmpty).accessibilityIdentifier("component-create")
                Button { writeByHand() } label: { Text("Write It Myself").sgLineLimit(1).frame(maxWidth: .infinity) }.buttonStyle(SGButtonStyle())
                    .accessibilityIdentifier("component-manual")
            }
            if let failure { Text(failure.message).font(SGTheme.TypeRole.body).accessibilityIdentifier("component-error") }
        }
    }

    /// One short line is a name the AI writes up; anything longer is your own Recipe, only organized.
    nonisolated static func isName(_ text: String) -> Bool { text.count <= 80 && !text.contains(where: \.isNewline) }

    private func writeByHand() {
        let isName = Self.isName(trimmed)
        var content = isName ? RecipeContent(title: trimmed) : RecipeImportValidation.manual(trimmed, dishTitle: "").draft
        content.kind = RecipeContent.componentKind
        draft = ComponentDraft(content: content)
    }
    private func write() {
        let original = trimmed, isName = Self.isName(original)
        working = true; failure = nil
        operation = Task { @MainActor in
            do {
                let request: RecipeImportRequest?
                if isName, let aiRequest { request = { text in try await aiRequest(.name(text)) } } else { request = isName ? nil : importRequest }
                let value = try await RecipePasteRequest.format(original, dishTitle: isName ? original : "", acknowledged: acknowledged, request: request)
                guard !Task.isCancelled else { return }
                var content = value.draft; content.kind = RecipeContent.componentKind; content.course = nil
                working = false
                draft = ComponentDraft(content: content, review: .init(raw: original, warnings: value.warnings))
            } catch is CancellationError { working = false } catch {
                guard !Task.isCancelled else { return }
                working = false; failure = (error as? RecipeImportFailure) ?? .network
            }
        }
    }
}
private struct ComponentDraft: Identifiable { let id = UUID(); var content: RecipeContent; var review: RecipeImportReview? = nil }

/// Copies chosen sections of one of your Recipes into a new Component draft. The Recipe itself never changes.
private struct TakeComponentView: View {
    let take: (RecipeContent) -> Void
    @Environment(\.socialRequest) private var request
    @Environment(\.accountContentCache) private var cache
    @State private var entries: [CookbookEntry] = []
    @State private var query = ""
    @State private var loading = true
    @State private var failed = false
    @State private var recipe: Recipe?
    @State private var chosen = Set<UUID>()
    private var visible: [CookbookEntry] { entries.filter { !$0.isComponent && CookbookSearch.matches($0.searchableText, query: query) } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SGTheme.Space.small) {
                if let recipe { sections(recipe) } else {
                    SGSearchField(placeholder: "Search your Recipes", text: $query, identifier: "component-take-search")
                    if loading { SGLoadingState(label: "Loading your Recipes") }
                    else if !failed && visible.isEmpty { Text(query.isEmpty ? "No Recipes yet" : "No matching Recipes").foregroundStyle(.secondary) }
                    ForEach(visible) { entry in
                        Button { Task { await open(entry) } } label: { SGDestinationLabel(title: entry.recipeTitle, subtitle: entry.cuisine ?? "", symbol: "book") }
                            .buttonStyle(.plain).accessibilityIdentifier("component-take-\(entry.recipeID)")
                    }
                }
                if failed { SGLoadFailure("Couldn’t load your Recipes.", identifier: "component-take") { Task { await load() } } }
            }.padding(SGTheme.Space.medium).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
        .navigationTitle("Take From a Recipe").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }
    @ViewBuilder private func sections(_ recipe: Recipe) -> some View {
        Text(recipe.content.title).font(SGTheme.TypeRole.title).accessibilityAddTraits(.isHeader)
        Text("Pick what to keep. You can remove single ingredients and steps next. This Recipe stays as it is.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
        ForEach(Array(recipe.content.orderedComponents.enumerated()), id: \.element.id) { index, part in
            SGSelectionRow(title: part.title ?? "Part \(index + 1)", selected: chosen.contains(part.id)) {
                if chosen.remove(part.id) == nil { chosen.insert(part.id) }
            }
        }
        Button { use(recipe) } label: { Text("Continue").frame(maxWidth: .infinity) }.buttonStyle(SGButtonStyle(prominent: true))
            .disabled(chosen.isEmpty).accessibilityIdentifier("component-take-continue")
        Button("Choose Another Recipe") { self.recipe = nil; chosen = [] }.frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap)
    }
    private func load() async {
        if let cached = cache?.cookbook.value { entries = cached; loading = false }
        guard let request else { failed = entries.isEmpty; loading = false; return }
        failed = false; defer { loading = false }
        do { entries = try await CookbookIndex.load(request: request) } catch is CancellationError {} catch { failed = entries.isEmpty }
    }
    private func open(_ entry: CookbookEntry) async {
        guard let request else { failed = true; return }
        do {
            let next = try await ComponentLibrary.current(entry.recipeID, request: request)
            chosen = next.content.orderedComponents.count == 1 ? Set(next.content.orderedComponents.map(\.id)) : []
            recipe = next
        } catch is CancellationError {} catch { failed = true }
    }
    private func use(_ recipe: Recipe) { take(DishComposer.component(from: recipe.content, sections: chosen)) }
}
