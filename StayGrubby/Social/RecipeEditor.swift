import SwiftUI
import SwiftData
import Supabase

/// One editable value, shared by manual entry and future user-reviewed RecipeDrafts.
struct RecipeEditor: View {
    @Environment(\.socialRequest) private var request
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialMedia) private var media
    @Environment(\.dynamicTypeSize) private var textSize
    @Query private var dishes: [Dish]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.recipeIntake) private var intake
    let recipe: Recipe?
    /// A new Recipe's Dish identity: the Dish it was added from, or a new Dish (Food Bible).
    private let newDishIdentity: UUID?
    /// True when this new Recipe starts a new Dish, created locally once the server accepts it.
    private let createsDish: Bool
    var dishID: UUID?
    var attemptID: UUID?
    let importReview: RecipeImportReview?
    let onSave: (Recipe) -> Void
    @State private var content: RecipeDraft
    private let original: RecipeDraft
    private let originallyShared: Bool
    @State private var shared: Bool
    @State private var recipeID: UUID
    @State private var photoBytes: Data?
    @State private var photoRemoved = false
    @State private var photoAssetID = UUID()
    @State private var photoLoading = false
    @State private var saving = false
    @State private var saveMessage: String?
    @State private var discard = false
    @State private var choosingCuisine = false
    @State private var deleteSection: UUID?
    @State private var ingredientEntry = IngredientEntryDraft()
    @State private var bulkSection: RecipeBulkSection?
    @State private var ingredientDetails: RecipeIngredient?
    @State private var ingredientFocusedSection: UUID?
    @State private var ordering: RecipeOrderingKind?
    @State private var allergenSelection: RecipeAllergenSelection?
    @State private var choosingDiet = false
    @State private var choosingSource = false
    /// What the Source editor is showing; written to the Recipe only when it closes, so a link isn't rewritten mid-typing.
    @State private var source: DishSourceDraft?
    /// Tag a Sous Chef in this Recipe. `savedTags` is nil until the current tags are known, so an unloaded list
    /// never removes anyone.
    @State private var tags = Set<UUID>()
    @State private var savedTags: Set<UUID>?
    @State private var taggedPeople: [SocialPerson] = []
    /// The Recipe is saved but its tags aren't yet: Save retries from the saved revision.
    @State private var savedRecipe: Recipe?
    @State private var creatorLocked = false
    @FocusState private var focus: RecipeField?
    init(recipe: Recipe? = nil, dishID: UUID? = nil, attemptID: UUID? = nil, title: String = "", course: String? = nil, cuisine: String? = nil, draft: RecipeDraft? = nil, importReview: RecipeImportReview? = nil, initiallyShared: Bool? = nil, onSave: @escaping (Recipe) -> Void) {
        self.importReview = importReview; self.recipe = recipe; self.dishID = dishID; self.attemptID = attemptID; self.onSave = onSave
        var value = draft ?? recipe?.content ?? RecipeContent(title: title, course: course, cuisine: cuisine)
        // A Component is a Recipe only: it never starts or joins a Dish.
        newDishIdentity = recipe == nil && attemptID == nil && !value.isComponent ? (dishID ?? UUID()) : nil
        createsDish = recipe == nil && attemptID == nil && dishID == nil && !value.isComponent
        value.components = value.orderedComponents
        original = value; originallyShared = initiallyShared ?? RecipeSharingPolicy.initiallyShared(recipe)
        _content = State(initialValue: value); _shared = State(initialValue: originallyShared)
        _recipeID = State(initialValue: recipe?.id ?? UUID())
    }
    private func loadCreatorLock() async {
        guard let recipe, recipe.isOwner, let request,
              let data = try? await request("recipes", "fork_provenance", .init(recipeID: recipe.id)),
              let page = try? JSONDecoder().decode(RecipeForkProvenancePage.self, from: data) else { return }
        creatorLocked = page.provenance != nil
    }
    private var dirty: Bool { content != original || shared != originallyShared || ingredientEntry.hasChanges || photoBytes != nil || photoRemoved || (shared && savedTags != nil && tags != savedTags) }
    private var parts: [RecipeComponent] { content.components ?? [] }
    private var dish: Dish? { dishes.first { $0.id == (dishID ?? recipe?.linkedDishID) } ?? cook?.dish }
    private var cook: CookingAttempt? { dishes.lazy.flatMap(\.attempts).first { $0.id == (attemptID ?? recipe?.linkedAttemptID) } }
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: SGTheme.Space.section) {
                    identity
                    details
                    VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                        HStack { SGEyebrow(text: "Ingredients"); Spacer(); Button("Reorder") { beginOrdering(.ingredients) }.accessibilityIdentifier("recipe-reorder-ingredients") }
                        ForEach(parts) { part in ingredientSection(part) }
                        Button("Add Section", systemImage: "plus.rectangle.on.rectangle") {
                            let part = RecipeComponent(); content.components?.append(part); focus = .section(part.id)
                        }.buttonStyle(RecipeInlineAction()).disabled(parts.count >= 20).accessibilityIdentifier("recipe-add-component")
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                        HStack { SGEyebrow(text: "Method"); Spacer(); Button("Reorder") { beginOrdering(.steps) }.accessibilityIdentifier("recipe-reorder-steps") }
                        ForEach(parts) { part in methodSection(part) }
                    }
                    Divider()
                    madeWith
                    attribution
                    allergenDetails
                    if let importReview {
                        VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
                            DisclosureGroup("Draft review") {
                                ForEach(importReview.warnings, id: \.self) { Text($0).font(SGTheme.TypeRole.body).foregroundStyle(.secondary) }
                            }.accessibilityIdentifier("recipe-draft-review")
                            DisclosureGroup("Original pasted recipe") { Text(importReview.raw).font(SGTheme.TypeRole.reading).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.accessibilityIdentifier("recipe-original-paste")
                        }.accessibilityIdentifier("recipe-import-review")
                    } else if let original = recipe.flatMap({ intake?.originalText(recipeID: $0.id) }) {
                        // Rank a Dish → Recipe box: the owner's own words stay on this device, shown only here.
                        DisclosureGroup("Your original text") { Text(original).font(SGTheme.TypeRole.reading).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                            .accessibilityIdentifier("recipe-original-text")
                    }
                    if let saveMessage { Label(saveMessage, systemImage: "exclamationmark.circle").font(SGTheme.TypeRole.body).accessibilityIdentifier("recipe-save-error") }
                }.padding(SGTheme.Space.readingMargin).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity)
            }.background(SGTheme.ColorToken.background).scrollDismissesKeyboard(.interactively).accessibilityIdentifier("recipe-editor-scroll")
                .navigationTitle(content.isComponent ? (recipe == nil ? "New Component" : "Edit Component") : recipe == nil ? "Add Recipe" : "Edit Recipe").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") {
                        let changed = dirty
                        finishIngredient(); focus = nil
                        if changed || dirty { discard = true } else { dismiss() }
                    }.disabled(saving).accessibilityIdentifier("recipe-editor-cancel") }
                    ToolbarItem(placement: .confirmationAction) { Button(saving ? "Saving…" : "Save") { finishIngredient(); focus = nil; Task { await save() } }.disabled(saving || photoLoading || !ingredientEntry.isValid(content)).accessibilityIdentifier("recipe-save") }
                    ToolbarItemGroup(placement: .keyboard) {
                        if ingredientFocusedSection == nil { Spacer(); Button("Done") { focus = nil }.accessibilityIdentifier("recipe-keyboard-done") }
                    }
                }
                .onChange(of: ingredientEntry.editingID) { _, next in
                    guard let next, let section = parts.first(where: { $0.ingredients.contains { $0.id == next } })?.id else { return }
                    Task { @MainActor in
                        await Task.yield()
                        guard ingredientEntry.editingID == next else { return }
                        proxy.scrollTo("ingredient-input-\(section)", anchor: .bottom)
                    }
                }
            }
        }.onChange(of: content.yield) { _, _ in content.metadataOrigins?.removeValue(forKey: "yield") }
        .onChange(of: content.prepMinutes) { _, _ in content.metadataOrigins?.removeValue(forKey: "prepMinutes") }
        .onChange(of: content.cookMinutes) { _, _ in content.metadataOrigins?.removeValue(forKey: "cookMinutes") }
        .onChange(of: content.elapsedMinutes) { _, _ in content.metadataOrigins?.removeValue(forKey: "totalMinutes") }
        .onChange(of: content.cuisine) { _, _ in content.metadataOrigins?.removeValue(forKey: "cuisine") }
        .onChange(of: content.components) { before, after in
            let old = before?.flatMap(\.ingredients).map(\.displayText), next = after?.flatMap(\.ingredients).map(\.displayText)
            if old?.sorted() != next?.sorted() { content.allergens = RecipeAllergenAssessment.derive(next ?? []) }
        }.onChange(of: focus) { previous, next in
            if next != nil { finishIngredient() }
        }.sheet(item: $ordering) { kind in
            RecipeOrderingSheet(content: $content, kind: kind)
        }.sheet(item: $allergenSelection) { selection in
            SGAllergenSelector(selection: allergenBinding(selection), title: selection == .contains ? "Contains" : "Possible allergens", identifierPrefix: "recipe-allergen-\(selection.rawValue)", help: RecipeAllergenAssessment.safetyText)
        }.sheet(item: $ingredientDetails) { row in
            IngredientDetailsEditor(ingredient: row) { corrected in
                for part in parts where part.ingredients.contains(where: { $0.id == corrected.id }) {
                    update(part.id) { section in if let i = section.ingredients.firstIndex(where: { $0.id == corrected.id }) { section.ingredients[i] = corrected } }
                }
                ingredientEntry.forget(corrected.id)
            }
        }.sheet(isPresented: $choosingSource, onDismiss: { RecipeSource.apply(source, to: &content) }) { DishSourceEditor(source: $source, forRecipe: true) }
        .sheet(isPresented: $choosingDiet) { DietarySelector(selection: $content.dietTags, dietOnly: true) }
        .sheet(isPresented: $choosingCuisine) {
            CuisinePicker(selection: Binding(get: { content.cuisine.flatMap { CuisineCatalog.resolve($0) } }, set: { content.cuisine = $0?.label }))
        }.sheet(item: $bulkSection) { target in
            PasteIngredientsView(capacity: max(0, 100 - parts.reduce(0) { $0 + $1.ingredients.count })) { raw in ingredientEntry.appendBulk(raw, to: target.id, in: &content) }
        }.interactiveDismissDisabled(dirty || saving)
            .task { await loadCreatorLock(); await loadTags() }
            .alert(recipe == nil ? "Discard this \(content.isComponent ? "Component" : "Recipe")?" : "Discard your recipe changes?", isPresented: $discard) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            } message: { Text(recipe == nil ? "Your progress won’t be saved." : "Your saved recipe stays unchanged.") }
            .confirmationDialog("Delete this section and its ingredients and steps?", isPresented: Binding(get: { deleteSection != nil }, set: { if !$0 { deleteSection = nil } }), titleVisibility: .visible) {
                Button("Delete Section", role: .destructive) { if let id = deleteSection { content.components?.removeAll { $0.id == id } }; deleteSection = nil }
            }
    }
    private var identity: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
            RecipePhotoEditor(id: content.photoID, dish: dish, cook: cook, exactCookLink: (attemptID ?? recipe?.linkedAttemptID) != nil, name: content.title, bytes: $photoBytes, removed: $photoRemoved, assetID: $photoAssetID, loading: $photoLoading)
            TextField(content.isComponent ? "Component name" : "Recipe title", text: $content.title, axis: .vertical).font(SGTheme.TypeRole.hero).focused($focus, equals: .title).accessibilityIdentifier("recipe-edit-title")
            TextField("Describe the recipe in 1–3 useful sentences…", text: optional(\.description), axis: .vertical).font(SGTheme.TypeRole.reading).foregroundStyle(.secondary).accessibilityLabel("Recipe introduction, optional")
        }
    }
    @ViewBuilder private var details: some View {
        Group {
            if textSize.isAccessibilitySize { VStack(alignment: .leading, spacing: SGTheme.Space.medium) { yieldField; prepField; cookField } }
            else { HStack(alignment: .top, spacing: SGTheme.Space.group) { yieldField; prepField; cookField } }
        }.padding(.vertical, SGTheme.Space.compact)
        totalField
    }
    private var yieldField: some View { VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) { Text("YIELD").font(.caption.bold()).foregroundStyle(.secondary); TextField("e.g. Serves 4", text: optional(\.yield)).accessibilityIdentifier("recipe-yield").accessibilityLabel("Servings or yield, optional") }.frame(minWidth: 80) }
    private var prepField: some View { VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) { Text("PREP · MIN").font(.caption.bold()).foregroundStyle(.secondary); TextField("—", value: $content.prepMinutes, format: .number).keyboardType(.numberPad).accessibilityLabel("Preparation time in minutes") }.frame(minWidth: 75) }
    private var cookField: some View { VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) { Text("COOK · MIN").font(.caption.bold()).foregroundStyle(.secondary); TextField("—", value: $content.cookMinutes, format: .number).keyboardType(.numberPad).accessibilityLabel("Cooking time in minutes") }.frame(minWidth: 75) }
    private var totalField: some View { VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
        Text("TOTAL · MIN").font(.caption.bold()).foregroundStyle(.secondary)
        TextField("—", value: $content.elapsedMinutes, format: .number).keyboardType(.numberPad).accessibilityIdentifier("recipe-total-minutes").accessibilityLabel("Total elapsed time in minutes")
    } }
    private var allergenDetails: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
            SGDetailRow(title: "Contains", value: "\(content.allergens?.contains.count ?? 0) selected") { finishIngredient(); focus = nil; allergenSelection = .contains }
                .accessibilityIdentifier("recipe-allergen-contains")
            SGDetailRow(title: "Possible · check labels", value: "\(content.allergens?.possible.count ?? 0) selected") { finishIngredient(); focus = nil; allergenSelection = .possible }
                .accessibilityIdentifier("recipe-allergen-possible")
            if let review = content.allergens?.reviewIngredients, !review.isEmpty { Text("Check labels and alternatives: " + review.joined(separator: "; ")).font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary) }
        }.accessibilityElement(children: .contain)
    }
    private func allergenBinding(_ selection: RecipeAllergenSelection) -> Binding<Set<Allergen>> {
        Binding(get: { Set(((selection == .contains ? content.allergens?.contains : content.allergens?.possible) ?? []).compactMap { Allergen(rawValue: $0) }) }, set: { selected in
            var assessment = content.allergens ?? .init()
            let codes = selected.map(\.rawValue).sorted()
            if selection == .contains { assessment.contains = codes; assessment.possible.removeAll { codes.contains($0) } }
            else { assessment.possible = codes; assessment.contains.removeAll { codes.contains($0) } }
            content.allergens = assessment
        })
    }
    private func beginOrdering(_ kind: RecipeOrderingKind) {
        finishIngredient(); focus = nil
        ordering = kind
    }
    private func sectionHeading(_ part: RecipeComponent) -> some View {
        HStack(alignment: .top) {
            if parts.count > 1 {
                TextField("Section name", text: Binding(get: { parts.first { $0.id == part.id }?.title ?? "" }, set: { value in update(part.id) { $0.title = value.isEmpty ? nil : value } }))
                    .font(.title3.bold()).focused($focus, equals: .section(part.id)).accessibilityIdentifier("recipe-section-name")
            }
            Spacer(minLength: 0)
            if parts.count > 1 {
                Menu {
                    let i = parts.firstIndex { $0.id == part.id } ?? 0
                    Button("Move Section Up") { content.components?.swapAt(i, i-1) }.disabled(i == 0)
                    Button("Move Section Down") { content.components?.swapAt(i, i+1) }.disabled(i+1 == parts.count)
                    Button("Delete Section", role: .destructive) { deleteSection = part.id }
                } label: { Image(systemName: "line.3.horizontal").frame(width: 44, height: 44) }.accessibilityLabel("Section actions, \(part.title ?? "unnamed")").accessibilityIdentifier("recipe-section-actions-\(part.id)")
            }
        }
    }
    private func ingredientSection(_ part: RecipeComponent) -> some View {
        let activeIndex = part.ingredients.firstIndex { $0.id == ingredientEntry.editingID }
        let before = activeIndex.map { Array(part.ingredients.prefix($0)) } ?? part.ingredients
        let after = activeIndex.map { Array(part.ingredients.dropFirst($0+1)) } ?? []
        return VStack(alignment: .leading, spacing: 4) {
            sectionHeading(part)
            ForEach(before) { row in ingredientDisplay(row, in: part); Divider() }
            if let row = activeIngredient(in: part.id) {
                // This field has SECTION identity, never the changing next-row identity.
                // Return clears it in place, preserving the native first responder.
                HStack(alignment: .top, spacing: SGTheme.Space.compact) {
                    IngredientLineField(text: Binding(get: {
                        activeIngredient(in: part.id).map { ingredientEntry.text(for: $0) } ?? ""
                    }, set: { value in
                        guard let current = activeIngredient(in: part.id) else { return }
                        ingredientEntry.set(value, for: current)
                        if value.contains(where: { $0.isNewline }) { submitIngredient(current.id, advance: true) }
                    }), ingredientID: row.id, focused: ingredientFocusedSection == part.id, focusChanged: { active in
                        if active { focus = nil; ingredientFocusedSection = part.id }
                        else if ingredientFocusedSection == part.id { finishIngredient() }
                    }, submit: {
                        if let current = activeIngredient(in: part.id) { submitIngredient(current.id, advance: true) }
                    }, paste: { values in
                        guard let current = activeIngredient(in: part.id), current.id == row.id else { return }
                        ingredientEntry.set(values.joined(separator: "\n"), for: current)
                        submitIngredient(current.id, advance: true)
                    }, done: { finishIngredient() }).frame(maxWidth: .infinity, minHeight: 44)
                    rowActions(part, rowID: row.id, ingredient: true)
                }.id("ingredient-input-\(part.id)")
                Divider()
            }
            ForEach(after) { row in ingredientDisplay(row, in: part); Divider() }
            Button("Paste Ingredients", systemImage: "doc.on.clipboard") { finishIngredient(); focus = nil; bulkSection = RecipeBulkSection(id: part.id) }
                .buttonStyle(RecipeInlineAction()).accessibilityIdentifier("recipe-paste-ingredients")
            Button("Ingredient", systemImage: "plus") { addIngredient(part.id) }.buttonStyle(RecipeInlineAction()).accessibilityIdentifier("recipe-add-ingredient")
        }
    }
    private func ingredientDisplay(_ row: RecipeIngredient, in part: RecipeComponent) -> some View {
        HStack(alignment: .top, spacing: SGTheme.Space.compact) {
            Button { finishIngredient(); ingredientEntry.begin(row); focus = nil; ingredientFocusedSection = part.id } label: {
                RecipeIngredientLabel(row: row).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, SGTheme.Space.stack).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(IngredientLineFormatter.accessibilityLine(row) + ". Ingredient.")
                .accessibilityHint("Edits the ingredient as one line").accessibilityIdentifier("recipe-ingredient-row-\(row.id)")
            rowActions(part, rowID: row.id, ingredient: true)
        }
    }
    private func activeIngredient(in section: UUID) -> RecipeIngredient? {
        parts.first { $0.id == section }?.ingredients.first { $0.id == ingredientEntry.editingID }
    }
    private func methodSection(_ part: RecipeComponent) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if parts.count > 1 { Text(part.title?.isEmpty == false ? part.title! : "Untitled section").font(.title3.bold()).accessibilityAddTraits(.isHeader) }
            ForEach(Array(part.steps.enumerated()), id: \.element.id) { i,row in
                HStack(alignment: .top, spacing: SGTheme.Space.small) {
                    Text("\(stepOffset(part.id)+i+1)").font(.title3.bold()).foregroundStyle(.secondary).frame(minWidth: 24).padding(.top, 10).accessibilityLabel("Step \(stepOffset(part.id)+i+1)")
                    TextField("What happens next?", text: step(part.id,row.id), axis: .vertical).lineLimit(3...20).font(SGTheme.TypeRole.reading).lineSpacing(6).focused($focus, equals: .step(row.id)).padding(.vertical, SGTheme.Space.small).accessibilityIdentifier("recipe-step-text")
                    rowActions(part, rowID: row.id, ingredient: false)
                }
            }
            Button("Step", systemImage: "plus") { let row = RecipeStep(); update(part.id) { $0.steps.append(row) }; focus = .step(row.id) }.buttonStyle(RecipeInlineAction()).accessibilityIdentifier("recipe-add-step")
        }
    }
    /// The Components this Recipe was built from. Removing a line never changes the ingredients or steps.
    @ViewBuilder private var madeWith: some View {
        if let items = content.madeWith, !items.isEmpty {
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                SGEyebrow(text: "Made with")
                ForEach(items) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(SGTheme.TypeRole.body)
                            if let detail = item.detail { Text(detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                        SGIconButton(title: "Remove \(item.title) from Made with", symbol: "xmark") { content.madeWith?.removeAll { $0.id == item.id } }
                    }.frame(minHeight: SGTheme.Size.minimumTap)
                }
            }.accessibilityElement(children: .contain).accessibilityIdentifier("recipe-edit-made-with")
            Divider()
        }
    }
    private var attribution: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.group) {
            DisclosureGroup("Details & source") {
                VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                    // A labelled row like Cuisine, Diet and Source; choosing happens in its menu.
                    Menu {
                        Picker("Course", selection: optional(\.course)) { Text("None").tag(""); ForEach(DishCategory.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) } }
                    } label: {
                        SGDetailLabel(title: "Course", value: content.course.flatMap { DishCategory(rawValue: $0)?.label } ?? "None", symbol: "chevron.up.chevron.down")
                    }.buttonStyle(.plain).accessibilityLabel("Course").accessibilityValue(content.course.flatMap { DishCategory(rawValue: $0)?.label } ?? "None").accessibilityIdentifier("recipe-course")
                    SGDetailRow(title: "Cuisine", value: content.cuisine ?? "None") { choosingCuisine = true }.accessibilityIdentifier("recipe-cuisine")
                    SGDetailRow(title: "Diet", value: CookingProductOptions.diets.filter(content.dietTags.contains).map(\.label).joined(separator: ", ")) { choosingDiet = true }
                        .accessibilityIdentifier("recipe-diet")
                    // The same Source choices as a cook (owner request, December 26, 2026).
                    SGDetailRow(title: "Source", value: RecipeSource.draft(content).map { RecipeSource.summary($0) } ?? "None") {
                        source = RecipeSource.draft(content); choosingSource = true
                    }.accessibilityIdentifier("recipe-source")
                    // A copied Recipe always credits its original creator (the server keeps the name too).
                    if creatorLocked, let creator = RecipeSharingPolicy.originalCreator(content) {
                        LabeledContent("Original creator", value: creator).frame(minHeight: 44).accessibilityIdentifier("recipe-original-creator")
                    } else {
                        TextField("Original creator · optional", text: optional(\.originalCreator))
                    }
                }.padding(.top, 12)
            }
            DisclosureGroup("Recipe tips") {
                TextField("Anything helpful for next time…", text: optional(\.tips), axis: .vertical).padding(.vertical, SGTheme.Space.stack)
            }
            Toggle("Share with Sous Chefs", isOn: $shared).accessibilityIdentifier("recipe-sharing")
            // The same Tag a Sous Chef control as a cook. A private Recipe can't be opened by anyone tagged.
            if shared && savedTags != nil && request != nil {
                CookedWithSelection(selected: $tags, editing: true, existingPeople: taggedPeople, inRecipe: true)
            }
        }
    }
    private func rowActions(_ part: RecipeComponent, rowID: UUID, ingredient: Bool) -> some View {
        let ids = ingredient ? part.ingredients.map(\.id) : part.steps.map(\.id)
        let i = ids.firstIndex(of: rowID) ?? 0
        let subject = ingredient ? part.ingredients.first { $0.id == rowID }?.name : part.steps.first { $0.id == rowID }?.instruction
        return RecipeRowActions(label: (ingredient ? "Ingredient actions" : "Step actions") + ", " + (subject?.isEmpty == false ? subject! : "new row"), canUp: i>0, canDown: i+1<ids.count,
            up: { update(part.id) { if ingredient { $0.ingredients.swapAt(i,i-1) } else { $0.steps.swapAt(i,i-1) } } },
            down: { update(part.id) { if ingredient { $0.ingredients.swapAt(i,i+1) } else { $0.steps.swapAt(i,i+1) } } },
            destinations: parts.filter { $0.id != part.id }.map { ($0.id,$0.title ?? "Untitled section") },
            move: { destination in content.moveRecipeRow(rowID, from: part.id, to: destination, ingredient: ingredient) },
            remove: { ingredientEntry.forget(rowID); update(part.id) { if ingredient { $0.ingredients.removeAll { $0.id == rowID } } else { $0.steps.removeAll { $0.id == rowID } } } },
            editDetails: ingredient ? { openIngredientDetails(part.id,rowID) } : nil)
    }
    private func stepOffset(_ id: UUID) -> Int { parts.prefix { $0.id != id }.reduce(0) { $0 + $1.steps.count } }
    private func update(_ id: UUID, _ change: (inout RecipeComponent) -> Void) { if let i = content.components?.firstIndex(where: { $0.id == id }) { change(&content.components![i]) } }
    private func addIngredient(_ id: UUID) {
        finishIngredient()
        if let existing = parts.first(where: { $0.id == id })?.ingredients.last, existing.isBlank {
            ingredientEntry.begin(existing); focus = nil; ingredientFocusedSection = id; return
        }
        let row = RecipeIngredient(); update(id) { $0.ingredients.append(row) }
        ingredientEntry.begin(row); focus = nil; ingredientFocusedSection = id
    }
    private func openIngredientDetails(_ partID: UUID, _ rowID: UUID) {
        if ingredientEntry.editingID != rowID { finishIngredient() }
        guard let row = parts.first(where: { $0.id == partID })?.ingredients.first(where: { $0.id == rowID }) else { return }
        let resolved = ingredientEntry.resolved(row)
        update(partID) { section in if let i = section.ingredients.firstIndex(where: { $0.id == rowID }) { section.ingredients[i] = resolved } }
        ingredientEntry.editingID = nil; ingredientFocusedSection = nil; focus = nil; ingredientDetails = resolved
    }
    private func finishIngredient() { if let id = ingredientEntry.editingID { submitIngredient(id, advance: false) }; ingredientFocusedSection = nil }
    private func submitIngredient(_ id: UUID, advance: Bool) {
        let section = parts.first { $0.ingredients.contains { $0.id == id } }?.id
        let next = ingredientEntry.submit(id, in: &content, advance: advance)
        if advance, next != nil, let section { ingredientFocusedSection = section }
    }
    private func step(_ part: UUID, _ id: UUID) -> Binding<String> { Binding(get: { parts.first { $0.id == part }?.steps.first { $0.id == id }?.instruction ?? "" }, set: { value in update(part) { if let i = $0.steps.firstIndex(where: { $0.id == id }) { $0.steps[i].instruction = value } } }) }
    private func optional(_ path: WritableKeyPath<RecipeContent,String?>) -> Binding<String> { Binding(get: { content[keyPath:path] ?? "" }, set: { content[keyPath:path] = $0.isEmpty ? nil : $0 }) }
    private func loadTags() async {
        guard savedTags == nil, let request else { return }
        guard let recipe, recipe.visibility == "friends" else { savedTags = []; return }
        guard let people = try? await RecipeTags.load(recipe.id, request: request), !Task.isCancelled else { return }
        taggedPeople = people; tags = Set(people.map(\.id)); savedTags = tags
    }
    private func save() async {
        let defaultFailure = "Couldn’t save. Your draft is safe here. Check your connection and cooking sync, then try Save again. If it changed elsewhere, keep your draft while you review that change."
        guard let request else { saveMessage = defaultFailure; return }
        saving = true; saveMessage = nil
        defer { saving = false }
        do {
            var payload = SocialPayload(); payload.recipeID = recipeID; payload.recipeDishID = newDishIdentity; payload.attemptID = recipe == nil ? attemptID : nil; payload.expectedRevision = (savedRecipe ?? recipe)?.revision
            var saved = ingredientEntry.prepared(content)
            if let photoBytes {
                guard let media else { throw AccountFoundationError.accountNotResolved }
                saved.photoID = try await RecipePhotoService.upload(photoBytes, id: photoAssetID, request: request, media: media)
            } else if photoRemoved { saved.photoID = nil; payload.removeRecipePhoto = true }
            payload.recipe = saved; payload.visibility = shared ? "friends" : "private"
            let next = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "save", payload))
            savedRecipe = next
            // Dish and Recipe are one Dish: a new Food Bible Recipe gets its local Dish immediately,
            // only once the server confirms the identity (an older server leaves it Recipe-only).
            if createsDish, let id = newDishIdentity, next.dishID == id { try? DishIdentityStore.ensureDish(id: id, for: next.content, context: modelContext) }
            if RecipeSource.draft(next.content) != recipe.flatMap({ RecipeSource.draft($0.content) }) { try? SourceSharing.fillDish(next.dishID, from: next.content, context: modelContext) }
            if shared, let known = savedTags, tags != known {
                do { try await RecipeTags.save(tags, recipeID: next.id, request: request); savedTags = tags }
                catch is CancellationError { throw CancellationError() }
                catch { saveMessage = "Your Recipe is saved, but the tags weren’t sent. Tap Save to try again."; onSave(next); return }
            }
            try Task.checkCancellation(); PostRecipeRecovery.recipeChanged()
            NotificationCenter.default.post(name: .socialContentChanged, object: nil); onSave(next); dismiss()
        } catch is CancellationError {
        } catch let error as PostgrestError where error.code == "PT422" {
            saveMessage = "This Recipe contains text that can’t be shared. Edit it, or turn off Share with Sous Chefs to save it privately."
        } catch {
            saveMessage = defaultFailure
        }
    }
}
private enum RecipeField: Hashable { case title, section(UUID), step(UUID) }
private struct RecipeRowActions: View {
    let label: String
    let canUp: Bool
    let canDown: Bool
    let up: () -> Void
    let down: () -> Void
    let destinations: [(UUID,String)]
    let move: (UUID) -> Void
    let remove: () -> Void
    var editDetails: (() -> Void)? = nil
    @State private var deleting = false
    var body: some View {
        Menu {
            if let editDetails { Button("Edit Details", systemImage: "slider.horizontal.3", action: editDetails) }
            Button("Move Up", systemImage: "arrow.up", action: up).disabled(!canUp)
            Button("Move Down", systemImage: "arrow.down", action: down).disabled(!canDown)
            if !destinations.isEmpty { Menu("Move to…") { ForEach(destinations, id: \.0) { id,name in Button(name) { move(id) } } } }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = true }
        } label: { SGToolbarIcon(symbol: "ellipsis") }.sgUtilityTint()
            .accessibilityLabel(label).confirmationDialog("Delete this row?", isPresented: $deleting, titleVisibility: .visible) { Button("Delete Row", role: .destructive, action: remove) }
    }
}
struct RecipeInlineAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.font(.body.weight(.medium)).frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle()).foregroundStyle(SGTheme.ColorToken.accent).opacity(configuration.isPressed ? 0.6 : 1) }
}

private struct RecipeBulkSection: Identifiable { let id: UUID }

private enum RecipeAllergenSelection: String, Identifiable { case contains, possible; var id: String { rawValue } }
