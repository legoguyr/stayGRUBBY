import SwiftUI

/// How Build a Dish opens.
enum BuildDishStart: Identifiable {
    /// From + or the Recipe Box: pick by hand or describe it.
    case choose
    /// From a Component's page, already holding it.
    case with(Recipe)
    /// From a Recipe's Made with list: the same Dish with one Component changed. Nil asks for the replacement.
    case rebuild(Recipe, RecipeMadeWith, DishPart?)
    var id: String {
        switch self { case .choose: "choose"; case .with(let recipe): "with-\(recipe.id)"; case .rebuild(let recipe, let item, _): "rebuild-\(recipe.id)-\(item.id)" }
    }
}

@MainActor @Observable final class BuildDishModel {
    var name = ""
    var also = ""
    var parts: [DishPart] = []
    /// Components being read before they join `parts`.
    var busy = Set<UUID>()
    var failure: String?
    var directions: [DishIdeas.Direction] = []
    var candidates: [CookbookEntry] = []
    var slots: [IdeaSlot] = []

    var selected: Set<UUID> { Set(parts.map(\.recipeID)) }

    func toggle(_ id: UUID, request: SocialRequest?) async {
        if parts.contains(where: { $0.recipeID == id }) { parts.removeAll { $0.recipeID == id }; return }
        guard !busy.contains(id), parts.count + busy.count < 20, let request else { return }
        busy.insert(id); failure = nil; defer { busy.remove(id) }
        do { add(try await ComponentLibrary.current(id, request: request)) }
        catch is CancellationError {} catch { failure = "Couldn’t open that Component. Try again." }
    }
    func add(_ recipe: Recipe) {
        guard recipe.content.isComponent, parts.count < 20, !parts.contains(where: { $0.recipeID == recipe.id }) else { return }
        parts.append(DishPart(recipe))
    }

    /// Opens a direction with its best option already chosen for each part.
    func open(_ direction: DishIdeas.Direction) {
        slots = direction.parts.map { part in
            let options = part.options.compactMap { option -> IdeaOption? in
                if let index = option.component { return candidates.indices.contains(index) ? IdeaOption(kind: .component(candidates[index])) : nil }
                return option.name.map { IdeaOption(kind: .new($0)) }
            }
            return IdeaSlot(label: part.label, options: options, chosen: options.first { $0.recipeID != nil }?.id)
        }.filter { !$0.options.isEmpty }
        name = direction.title
    }
    /// A suggested new part that is now saved takes the place of its suggestion.
    func fill(_ option: UUID, with recipe: Recipe) {
        for index in slots.indices {
            guard let place = slots[index].options.firstIndex(where: { $0.id == option }) else { continue }
            slots[index].options[place].kind = .made(recipe)
            slots[index].chosen = option
        }
    }
    func useChosen(request: SocialRequest?) async -> Bool {
        guard let request else { return false }
        failure = nil
        var next: [DishPart] = []
        do {
            for option in slots.compactMap(\.choice) {
                guard let id = option.recipeID, !next.contains(where: { $0.recipeID == id }) else { continue }
                if case .made(let recipe) = option.kind { next.append(DishPart(recipe)) }
                else { next.append(DishPart(try await ComponentLibrary.current(id, request: request))) }
            }
        } catch { failure = error is CancellationError ? nil : "Couldn’t open one of those Components. Try again."; return false }
        parts = next
        return !next.isEmpty
    }

    /// The Recipe's Components as it was made, with one replaced. Anything no longer available is named, never dropped silently.
    func prepare(_ recipe: Recipe, replacing item: RecipeMadeWith, with part: DishPart, request: SocialRequest?) async {
        name = recipe.content.title
        var next: [DishPart] = [], lost: [String] = []
        for line in recipe.content.madeWith ?? [] {
            if line.id == item.id { next.append(part); continue }
            guard let request, let id = line.recipeID, let revision = line.revision,
                  let content = try? await ComponentLibrary.version(id, revision: revision, request: request) else { lost.append(line.title); continue }
            next.append(DishPart(recipeID: id, revision: revision, content: content, creatorName: line.creatorName, batch: ComponentBatch(stored: line.batch) ?? .one))
        }
        guard !Task.isCancelled else { return }
        parts = next
        failure = lost.isEmpty ? nil : "\(ListFormatter.localizedString(byJoining: lost)) can’t be opened anymore, so \(lost.count == 1 ? "it isn’t" : "they aren’t") included. Add a Component or your own notes instead."
    }
}

/// One part of a suggested Dish and what could fill it.
struct IdeaSlot: Identifiable {
    let id = UUID()
    let label: String
    var options: [IdeaOption]
    /// Nil leaves this part out.
    var chosen: UUID?
    var choice: IdeaOption? { options.first { $0.id == chosen } }
}
struct IdeaOption: Identifiable {
    enum Kind { case component(CookbookEntry), new(String), made(Recipe) }
    let id = UUID()
    var kind: Kind
    /// Nil until a suggested new part has been made.
    var recipeID: UUID? { switch kind { case .component(let entry): entry.recipeID; case .made(let recipe): recipe.id; case .new: nil } }
    var title: String { switch kind { case .component(let entry): entry.recipeTitle; case .made(let recipe): recipe.content.title; case .new(let name): name } }
}

/// Build a Dish (owner-approved January 1, 2027): pick Components by hand or describe the Dish, set the amounts, then
/// put them together as one Recipe to review and save. Saving makes a new Dish and asks whether to rank it now.
struct BuildDishFlow: View {
    let start: BuildDishStart
    /// A rebuilt Recipe, once saved.
    var onRebuilt: (Recipe) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialRequest) private var request
    @State private var model = BuildDishModel()
    @State private var path: [Step] = []
    @State private var prepared = false
    @State private var swapping: RecipeMadeWith?
    @State private var saved: Recipe?
    nonisolated enum Step: Hashable { case pick, describe, ideas, options, arrange }

    private var rebuilding: Recipe? { if case .rebuild(let recipe, _, _) = start { return recipe }; return nil }

    var body: some View {
        if let saved, rebuilding == nil {
            AddRecipeFlow(context: .library, finishing: saved) { dismiss() }
        } else {
            NavigationStack(path: $path) {
                root.navigationDestination(for: Step.self) { screen($0) }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("build-cancel") } }
            }
            .interactiveDismissDisabled(!model.parts.isEmpty)
            .task { await prepare() }
        }
    }

    @ViewBuilder private var root: some View {
        if let swapping {
            ComponentPicker(busy: model.busy, choose: { id in Task { await swap(swapping, id) } }, created: { recipe in Task { await swap(swapping, recipe) } })
                .navigationTitle("Swap \(swapping.title)").navigationBarTitleDisplayMode(.inline)
        } else if rebuilding != nil { screen(.arrange) } else { choose }
    }
    @ViewBuilder private func screen(_ step: Step) -> some View {
        switch step {
        case .pick: pick
        case .describe: BuildDescribeView(model: model) { path.append(.ideas) }
        case .ideas: ideas
        case .options: BuildOptionsView(model: model) { path.append(.arrange) }
        case .arrange: BuildArrangeView(model: model, rebuilding: rebuilding, addMore: { path.append(.pick) }, finish: finish)
        }
    }

    private var choose: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                    Text("Build a Dish").font(SGTheme.TypeRole.title).accessibilityAddTraits(.isHeader)
                    Text("Put Components together into one Recipe.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                }
                Button { path.append(.pick) } label: {
                    SGDestinationLabel(title: "Pick Components", subtitle: "Choose the sauce, protein and sides yourself", symbol: "checklist")
                }.buttonStyle(.plain).accessibilityIdentifier("build-pick")
                Button { path.append(.describe) } label: {
                    SGDestinationLabel(title: "Describe It", subtitle: "Say what you feel like and get a few directions", symbol: "sparkles")
                }.buttonStyle(.plain).accessibilityIdentifier("build-describe")
            }.padding(SGTheme.Space.readingMargin).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
        }.background(SGTheme.ColorToken.background).navigationTitle("Build a Dish").navigationBarTitleDisplayMode(.inline)
    }
    private var pick: some View {
        ComponentPicker(selected: model.selected, busy: model.busy, choose: { id in Task { await model.toggle(id, request: request) } }, created: { model.add($0) })
            .navigationTitle("Pick Components").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: SGTheme.Space.xSmall) {
                    if let failure = model.failure { Text(failure).font(SGTheme.TypeRole.footnote).accessibilityIdentifier("build-error") }
                    Button {
                        // Opened from the amounts page: go back to it instead of stacking a second one.
                        if let index = path.lastIndex(of: .arrange) { path = Array(path.prefix(through: index)) }
                        else if rebuilding != nil { path = [] } else { path.append(.arrange) }
                    } label: { Text(model.parts.isEmpty ? "Continue" : "Continue with \(model.parts.count)").frame(maxWidth: .infinity) }
                        .buttonStyle(SGButtonStyle(prominent: true)).disabled(model.parts.isEmpty || !model.busy.isEmpty).accessibilityIdentifier("build-continue")
                }.padding(SGTheme.Space.medium).background(SGTheme.ColorToken.background)
            }
    }
    private var ideas: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                Text("A few ways it could go").font(SGTheme.TypeRole.title).accessibilityAddTraits(.isHeader)
                ForEach(Array(model.directions.enumerated()), id: \.offset) { index, direction in
                    Button { model.open(direction); path.append(.options) } label: {
                        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                            Text(direction.title).font(SGTheme.TypeRole.dish).foregroundStyle(SGTheme.ColorToken.primaryText)
                            if !direction.note.isEmpty { Text(direction.note).font(SGTheme.TypeRole.body).foregroundStyle(.secondary) }
                            Text(direction.parts.map(\.label).joined(separator: " · ")).font(.caption.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent)
                        }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(SGTheme.Space.medium)
                            .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("build-idea-\(index)")
                }
            }.padding(SGTheme.Space.readingMargin).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
        }.background(SGTheme.ColorToken.background).navigationTitle("Ideas").navigationBarTitleDisplayMode(.inline)
    }

    private func prepare() async {
        guard !prepared else { return }; prepared = true
        switch start {
        case .choose: break
        case .with(let recipe): model.add(recipe); path = [.pick]
        case .rebuild(let recipe, let item, let part):
            if let part { await model.prepare(recipe, replacing: item, with: part, request: request) } else { swapping = item }
        }
    }
    private func swap(_ item: RecipeMadeWith, _ id: UUID) async {
        guard let request, model.busy.isEmpty else { return }
        model.busy.insert(id)
        let recipe = try? await ComponentLibrary.current(id, request: request)
        model.busy.remove(id)
        if let recipe { await swap(item, recipe) }
    }
    private func swap(_ item: RecipeMadeWith, _ recipe: Recipe) async {
        guard let rebuilding else { return }
        await model.prepare(rebuilding, replacing: item, with: DishPart(recipe), request: request)
        swapping = nil
    }
    private func finish(_ recipe: Recipe) {
        if rebuilding != nil { onRebuilt(recipe); dismiss() } else { saved = recipe }
    }
}

/// "A steak dinner with something bright": finds Components the person can open, then asks for directions.
private struct BuildDescribeView: View {
    let model: BuildDishModel
    let next: () -> Void
    @Environment(\.scoreMilestoneScope) private var scope
    @Environment(\.socialRequest) private var request
    @Environment(\.componentAIRequest) private var ai
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var acknowledged = false
    @State private var working = false
    @State private var failure: String?
    @State private var operation: Task<Void, Never>?
    private static let sent = "To find ideas, your description is sent along with the names and main ingredients of Components that could fit: yours, and ones you can open from other cooks."
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                if !acknowledged {
                    RecipeAIDisclosure(acknowledged: $acknowledged, note: Self.sent, manualTitle: "Pick Components", manual: { dismiss() })
                } else {
                    Text("What do you feel like?").font(SGTheme.TypeRole.title).accessibilityAddTraits(.isHeader)
                    TextEditor(text: $text).font(SGTheme.TypeRole.reading).frame(minHeight: 140).padding(8)
                        .scrollContentBackground(.hidden).background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field))
                        .accessibilityLabel("Describe the Dish").accessibilityIdentifier("build-description").disabled(working)
                    Text("For example: steak dinner with something bright and a crispy side.").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    if working {
                        ProgressView("Looking through Components…").accessibilityIdentifier("build-ideas-progress")
                        Button("Stop") { operation?.cancel(); working = false }.frame(minHeight: SGTheme.Size.minimumTap)
                    } else {
                        Button { find() } label: { Text("Show Me Ideas").frame(maxWidth: .infinity) }.buttonStyle(SGButtonStyle(prominent: true))
                            .disabled(trimmed.isEmpty).accessibilityIdentifier("build-ideas")
                    }
                    if let failure { Text(failure).font(SGTheme.TypeRole.body).accessibilityIdentifier("build-describe-error") }
                    Text(Self.sent).font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                }
            }.padding(SGTheme.Space.readingMargin).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
        }.scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
            .navigationTitle("Describe It").navigationBarTitleDisplayMode(.inline)
            .onAppear { acknowledged = RecipeImportConsent.acknowledged(scope: scope) }
            .onDisappear { operation?.cancel(); working = false }
            .onChange(of: text) { _, value in if value.count > ComponentLibrary.describeLimit { text = String(value.prefix(ComponentLibrary.describeLimit)) } }
    }
    private func find() {
        guard let request, let ai else { failure = "Ideas aren’t available right now. You can still pick Components yourself."; return }
        let asked = trimmed
        working = true; failure = nil
        operation = Task { @MainActor in
            do {
                let found = try await ComponentLibrary.ideas(asked, request: request, ai: ai)
                guard !Task.isCancelled else { return }
                model.directions = found.ideas.directions; model.candidates = found.candidates
                working = false; next()
            } catch is CancellationError { working = false } catch {
                guard !Task.isCancelled else { return }
                working = false; failure = "Couldn’t get ideas right now. Your description is still here. Try again, or pick Components yourself."
            }
        }
    }
}

/// One direction: every part with its options, best first. A suggested new part opens New Component with its name.
private struct BuildOptionsView: View {
    @Bindable var model: BuildDishModel
    let next: () -> Void
    @Environment(\.socialRequest) private var request
    @State private var making: IdeaOption?
    @State private var working = false
    private var ready: Int { model.slots.compactMap { $0.choice?.recipeID }.count }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                Text(model.name).font(SGTheme.TypeRole.title).accessibilityAddTraits(.isHeader)
                ForEach($model.slots) { $slot in
                    VStack(alignment: .leading, spacing: 0) {
                        SGSectionHeader(title: slot.label)
                        ForEach(slot.options) { option in
                            row(option, chosen: slot.chosen == option.id) {
                                if option.recipeID == nil { making = option } else { slot.chosen = slot.chosen == option.id ? nil : option.id }
                            }
                            Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                        }
                        if slot.chosen == nil { Text("Nothing picked, so this part is left out.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).padding(.top, SGTheme.Space.xSmall) }
                    }
                }
            }.padding(SGTheme.Space.medium).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
        }.background(SGTheme.ColorToken.background).navigationTitle("Options").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: SGTheme.Space.xSmall) {
                    if let failure = model.failure { Text(failure).font(SGTheme.TypeRole.footnote).accessibilityIdentifier("build-error") }
                    Button {
                        Task { working = true; let done = await model.useChosen(request: request); working = false; if done { next() } }
                    } label: { Text(ready == 0 ? "Continue" : "Continue with \(ready)").frame(maxWidth: .infinity) }
                        .buttonStyle(SGButtonStyle(prominent: true)).disabled(ready == 0 || working).accessibilityIdentifier("build-options-continue")
                }.padding(SGTheme.Space.medium).background(SGTheme.ColorToken.background)
            }
            .sheet(item: $making) { option in NewComponentView(suggestedName: option.title) { model.fill(option.id, with: $0) } }
    }
    @ViewBuilder private func row(_ option: IdeaOption, chosen: Bool, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            switch option.kind {
            case .component(let entry): ComponentRow(entry: entry, selected: chosen)
            case .made(let recipe): SGDestinationLabel(title: recipe.content.title, subtitle: "Yours, just made", symbol: chosen ? "checkmark.circle.fill" : "circle", showsChevron: false).padding(.vertical, SGTheme.Space.small)
            case .new(let name): SGDestinationLabel(title: name, subtitle: "New, drafted with AI for you to check", symbol: "sparkles").padding(.vertical, SGTheme.Space.small)
            }
        }.buttonStyle(.plain).accessibilityIdentifier("build-option-\(option.title)")
    }
}

/// Name, amounts and anything else, then one Recipe: put together by the AI, or kept as separate sections.
private struct BuildArrangeView: View {
    @Bindable var model: BuildDishModel
    let rebuilding: Recipe?
    let addMore: () -> Void
    let finish: (Recipe) -> Void
    @Environment(\.scoreMilestoneScope) private var scope
    @Environment(\.componentAIRequest) private var ai
    @State private var working = false
    @State private var failure: String?
    @State private var draft: BuiltDraft?
    /// An AI draft that lost or changed an amount, held until the person decides.
    @State private var doubtful: BuiltDraft?
    @State private var disclosing = false
    @State private var wantsSeparate = false
    @State private var acknowledged = false
    @State private var saved: Recipe?
    @State private var operation: Task<Void, Never>?
    private var title: String { model.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var base: RecipeContent {
        var content = rebuilding?.content ?? RecipeContent(); content.title = title
        return content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                if rebuilding != nil {
                    Text("This writes the Recipe again from its Components. Changes you typed into it yourself aren’t carried over, but the version you have now stays in Recipe History.")
                        .font(SGTheme.TypeRole.body).foregroundStyle(.secondary).accessibilityIdentifier("build-rebuild-note")
                }
                TextField("Name this Dish", text: $model.name, axis: .vertical).font(SGTheme.TypeRole.title).disabled(working).accessibilityIdentifier("build-name")
                VStack(alignment: .leading, spacing: 0) {
                    ForEach($model.parts) { $part in
                        partRow($part)
                        Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                    }
                    Button("Add Component", systemImage: "plus", action: addMore).buttonStyle(RecipeInlineAction()).disabled(working).accessibilityIdentifier("build-add-more")
                }
                VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    Text("Anything else?").font(SGTheme.TypeRole.headline)
                    TextField("A squeeze of lemon, toss it all together…", text: $model.also, axis: .vertical).lineLimit(2...8).disabled(working).accessibilityIdentifier("build-also")
                }
                if working {
                    ProgressView("Putting it together…").accessibilityIdentifier("build-progress")
                    Button("Stop") { operation?.cancel(); working = false }.frame(minHeight: SGTheme.Size.minimumTap)
                } else {
                    VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                        Button { putTogether() } label: { Label("Put It Together", systemImage: "sparkles").frame(maxWidth: .infinity) }
                            .buttonStyle(SGButtonStyle(prominent: true)).accessibilityHint("AI writes one cooking order for everything").accessibilityIdentifier("build-together")
                        Button { keepSeparate() } label: { Text("Keep Them as Separate Sections").frame(maxWidth: .infinity) }
                            .buttonStyle(SGButtonStyle()).accessibilityIdentifier("build-separate")
                    }.disabled(model.parts.isEmpty || title.isEmpty || title.count > 120)
                }
                if let message = failure ?? model.failure { Text(message).font(SGTheme.TypeRole.body).accessibilityIdentifier("build-error") }
            }.padding(SGTheme.Space.readingMargin).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
        .navigationTitle(rebuilding == nil ? "Your Dish" : "Update Recipe").navigationBarTitleDisplayMode(.inline)
        .onAppear { acknowledged = RecipeImportConsent.acknowledged(scope: scope) }
        .onDisappear { operation?.cancel(); working = false }
        .sheet(item: $draft, onDismiss: { if let saved { finish(saved) } }) { item in
            RecipeEditor(recipe: rebuilding, draft: item.content, importReview: item.review) { saved = $0 }
        }
        .sheet(isPresented: $disclosing, onDismiss: { if acknowledged { putTogether() } else if wantsSeparate { wantsSeparate = false; keepSeparate() } }) {
            NavigationStack {
                ScrollView {
                    RecipeAIDisclosure(acknowledged: $acknowledged, manualTitle: "Keep Them as Separate Sections", manual: { wantsSeparate = true; disclosing = false })
                        .padding(SGTheme.Space.readingMargin)
                }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { disclosing = false } } }
            }.onChange(of: acknowledged) { _, allowed in if allowed { disclosing = false } }
        }
        .alert("Some amounts didn’t come through", isPresented: Binding(get: { doubtful != nil }, set: { if !$0 { doubtful = nil } }), presenting: doubtful) { item in
            Button("Keep Separate Sections") { keepSeparate() }
            Button("Review It Anyway") { draft = item }
            Button("Cancel", role: .cancel) {}
        } message: { item in Text("The combined Recipe is missing or changed: \(item.missing.prefix(4).joined(separator: "; "))\(item.missing.count > 4 ? " and \(item.missing.count - 4) more" : "").") }
    }

    private func partRow(_ part: Binding<DishPart>) -> some View {
        let value = part.wrappedValue, index = model.parts.firstIndex { $0.id == value.id } ?? 0
        return HStack(spacing: SGTheme.Space.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text(value.title).font(SGTheme.TypeRole.headline)
                let detail = [value.content.yield, value.creatorName.map { "by \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                if !detail.isEmpty { Text(detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                Picker("Amount", selection: part.batch) { ForEach(ComponentBatch.choices, id: \.self) { Text($0.label).tag($0) } }
            } label: { SGBrowseControlLabel(title: value.batch.label, symbol: "chevron.up.chevron.down", active: value.batch != .one) }
                .accessibilityLabel("Amount of \(value.title), \(value.batch.label)").accessibilityIdentifier("build-amount-\(index)")
            Menu {
                Button("Move Up", systemImage: "arrow.up") { model.parts.swapAt(index, index - 1) }.disabled(index == 0)
                Button("Move Down", systemImage: "arrow.down") { model.parts.swapAt(index, index + 1) }.disabled(index + 1 >= model.parts.count)
                Button("Remove", systemImage: "xmark", role: .destructive) { model.parts.removeAll { $0.id == value.id } }
            } label: { SGToolbarIcon(symbol: "ellipsis") }.sgUtilityTint().accessibilityLabel("\(value.title) actions")
        }.padding(.vertical, SGTheme.Space.small).disabled(working)
    }

    private func keepSeparate() {
        failure = nil
        do { draft = BuiltDraft(content: try DishComposer.separate(model.parts, also: model.also, base: base)) }
        catch { failure = (error as? DishComposer.Problem)?.message }
    }
    private func putTogether() {
        guard acknowledged else { disclosing = true; return }
        guard let ai else { failure = "This isn’t available right now. You can keep them as separate sections."; return }
        failure = nil
        let parts = model.parts, base = base, prompt: String
        do { prompt = try DishComposer.prompt(parts, also: model.also, title: title) } catch { failure = (error as? DishComposer.Problem)?.message; return }
        working = true
        operation = Task { @MainActor in
            do {
                let value = try await RecipePasteRequest.format(prompt, dishTitle: base.title, acknowledged: true, request: { text in try await ai(.combine(text)) })
                guard !Task.isCancelled else { return }
                let content = try DishComposer.combined(value.draft, parts: parts, base: base)
                let built = BuiltDraft(content: content, review: .init(raw: prompt, warnings: value.warnings), missing: DishComposer.missing(from: content, parts: parts))
                working = false
                if built.missing.isEmpty { draft = built } else { doubtful = built }
            } catch is CancellationError { working = false } catch {
                guard !Task.isCancelled else { return }
                working = false
                failure = (error as? DishComposer.Problem)?.message ?? "Couldn’t put it together right now. Try again, or keep them as separate sections."
            }
        }
    }
}
private struct BuiltDraft: Identifiable {
    let id = UUID()
    var content: RecipeContent
    var review: RecipeImportReview? = nil
    var missing: [String] = []
}
