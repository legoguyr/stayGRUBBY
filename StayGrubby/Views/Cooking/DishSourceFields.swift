import SwiftUI
import SwiftData

/// "Where is this Recipe from?": the one Source window, for a Dish and a Recipe (owner-approved design,
/// January 1, 2027). Nothing changes until Done. Hidden older metadata stays in the value draft.
struct DishSourceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialRequest) private var request
    @Environment(\.accountContentCache) private var cache
    @Query private var dishes: [Dish]
    @Binding private var source: DishSourceDraft?
    /// A Recipe can also name a Sous Chef and say it was changed; a Dish has nowhere to keep those.
    private let forRecipe: Bool
    @State private var draft: DishSourceDraft?
    @State private var entries: [CookbookEntry] = []
    @State private var choosingPerson = false
    @State private var people = SousChefPickerModel()
    @State private var query = ""
    init(source: Binding<DishSourceDraft?>, forRecipe: Bool = false) {
        _source = source; self.forRecipe = forRecipe; _draft = State(initialValue: source.wrappedValue)
    }
    private var subject: String { forRecipe ? "Recipe" : "Dish" }
    private var fields: Binding<DishSourceDraft> { Binding(get: { draft ?? DishSourceDraft() }, set: { draft = $0 }) }
    private var incomplete: Bool { draft.map { $0.isSousChef && $0.personID == nil } ?? false }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SGTheme.Space.large) {
                    VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
                        Text("Where is this \(subject) from?").font(SGTheme.TypeRole.section).accessibilityAddTraits(.isHeader)
                        SGFlow(spacing: SGTheme.Space.compact) {
                            ForEach(forRecipe ? CookingProductOptions.recipeSources : CookingProductOptions.sources) { chip($0) }
                        }
                    }
                    if let draft {
                        if draft.choice == .cookbook { books }
                        DishSourceFields(source: fields, choosePerson: { choosingPerson = true })
                        if forRecipe, ![.myOwn, .restaurant].contains(draft.choice) {
                            Divider()
                            Toggle(isOn: fields.changed) {
                                VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                                    Text("I changed the Recipe").font(SGTheme.TypeRole.headline)
                                    Text("Says “Adapted from” instead of “From”").font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                                }
                            }.tint(SGTheme.ColorToken.buttonAccent).padding(.trailing, 2).accessibilityIdentifier("source-changed") // The switch draws 2 points past its frame.
                        }
                        Button("Remove Source", role: .destructive) { source = nil; dismiss() }
                            .font(SGTheme.TypeRole.body).buttonStyle(.borderless).frame(minHeight: SGTheme.Size.minimumTap)
                            .accessibilityIdentifier("source-remove")
                    }
                }.padding(SGTheme.Space.medium).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
            .navigationTitle("Source").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.accessibilityIdentifier("source-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { source = draft; dismiss() }.disabled(incomplete).accessibilityIdentifier("source-done")
                }
            }
            .task { await loadBooks() }
            .sheet(isPresented: $choosingPerson) { picker }
        }.presentationDetents([.large]).presentationDragIndicator(.visible).interactiveDismissDisabled(draft != source)
    }
    private func chip(_ choice: SourceChoice) -> some View {
        let selected = draft?.choice == choice
        return Button {
            // Selecting Online again leaves a legacy Social Media record intact.
            guard !selected else { return }
            draft = DishSourceDraft(choice: choice)
            if choice == .sousChef { choosingPerson = true }
        } label: {
            Label(choice.label, systemImage: choice.symbol).font(SGTheme.TypeRole.body.weight(selected ? .semibold : .regular))
                .padding(.horizontal, SGTheme.Space.stack).padding(.vertical, SGTheme.Space.xSmall).frame(minHeight: SGTheme.Size.minimumTap)
                .foregroundStyle(selected ? SGTheme.ColorToken.onAccent : SGTheme.ColorToken.primaryText)
                .background(selected ? SGTheme.ColorToken.buttonAccent : SGTheme.ColorToken.elevatedSurface, in: Capsule())
                .contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityLabel(choice.label).accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("source-choice-\(choice.rawValue)")
    }
    @ViewBuilder private var books: some View {
        let used = SourceBooks.used(entries: entries, dishes: dishes)
        if !used.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Books you’ve used").font(SGTheme.TypeRole.section).accessibilityAddTraits(.isHeader)
                ForEach(used.prefix(6)) { book in
                    let selected = draft.map { book.contains(title: $0.cookbookTitle, author: $0.cookbookAuthors) } ?? false
                    Button {
                        // Another book starts without the last one's page.
                        if !selected { draft?.cookbookPage = "" }
                        draft?.cookbookTitle = book.title; draft?.cookbookAuthors = book.author ?? ""
                    } label: {
                        HStack(spacing: SGTheme.Space.stack) {
                            VStack(alignment: .leading, spacing: SGTheme.Space.hairline) {
                                Text(book.title).font(SGTheme.TypeRole.headline).multilineTextAlignment(.leading)
                                if let author = book.author { Text(author).font(SGTheme.TypeRole.body).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            if selected { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(SGTheme.ColorToken.accent).accessibilityHidden(true) }
                        }.padding(.vertical, SGTheme.Space.xSmall).frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("source-book-\(book.title)")
                    Divider()
                }
            }
        }
    }
    private var picker: some View {
        SousChefPicker(title: "Choose a Sous Chef", model: people, query: $query, rowIdentifier: "source-sous-chef", doneIdentifier: "source-sous-chef-done",
                       isSelected: { $0.id == draft?.personID },
                       toggle: { person in
                           let changed = draft?.changed ?? false
                           draft = DishSourceDraft(sousChef: person, id: person.id); draft?.changed = changed; choosingPerson = false
                       }, load: { await loadPeople(after: $0) }, done: { choosingPerson = false }) { EmptyView() } footer: { EmptyView() }
            .task { if people.people.isEmpty { await loadPeople(after: nil) } }
    }
    private func loadPeople(after cursor: String?) async {
        guard let request else { return }
        await people.load(after: cursor, request: request) { next in
            try JSONDecoder().decode(SocialPeoplePage.self, from: await request("social_people", "friends", .init(afterUsername: next)))
        }
    }
    private func loadBooks() async { entries = await SourceBooks.entries(cache: cache, request: request) ?? entries }
}

/// The chosen kind's own fields.
struct DishSourceFields: View {
    @Binding var source: DishSourceDraft
    var choosePerson: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
            switch source.choice {
            case .myOwn:
                Text("Your own creation.").font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
            case .online:
                field("Link", text: source.type == .socialMedia ? $source.socialURL : $source.onlineURL, prompt: "https://", identifier: "source-online-url")
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                field("Title there · optional", text: source.type == .socialMedia ? $source.socialDishName : $source.onlineRecipeName, identifier: "source-online-title")
            case .cookbook:
                field("Cookbook", text: $source.cookbookTitle, identifier: "source-cookbook-title")
                let row = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: SGTheme.Space.stack)) : AnyLayout(HStackLayout(spacing: SGTheme.Space.stack))
                row {
                    field("Author", text: $source.cookbookAuthors, identifier: "source-cookbook-author")
                    field("Page", text: $source.cookbookPage, identifier: "source-cookbook-page").keyboardType(.numbersAndPunctuation)
                        .frame(maxWidth: textSize.isAccessibilitySize ? .infinity : 110)
                }
            case .restaurant:
                field("Restaurant", text: $source.restaurantName, identifier: "source-restaurant-name")
                field("City · optional", text: $source.restaurantLocation, identifier: "source-restaurant-city")
            case .friendFamily:
                field("Name · optional", text: $source.friendName, identifier: "source-family-name")
                Text("Only you see the name. Others see “A family Recipe”.").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
            case .sousChef:
                SGDetailRow(title: "Sous Chef", value: source.person?.handle ?? (source.personID == nil ? "Choose" : "Sous Chef"), action: choosePerson)
                    .accessibilityIdentifier("source-sous-chef-choose")
            case .other:
                field("Where it’s from", text: $source.otherName, prompt: "The back of the pasta box", identifier: "source-name")
            }
        }
    }
    private func field(_ title: String, text: Binding<String>, prompt: String = "", identifier: String) -> some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            Text(title).font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(title, text: text, prompt: Text(prompt)).accessibilityLabel(title).accessibilityIdentifier(identifier).sgField()
        }
    }
}
