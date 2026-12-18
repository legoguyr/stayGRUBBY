import SwiftUI
import SwiftData

/// Standalone Cuisine choice for editors (sheet with Cancel).
struct CuisinePicker: View {
    @Binding var selection: Cuisine?
    var allowsCreation = true
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            CuisineOptions(selection: $selection, allowsCreation: allowsCreation)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// Searchable Cuisine list shared by editors and the Grub Rank Cuisine filter.
/// Editing: single choice that dismisses its sheet. Filtering (`filterSelection`):
/// multi-select toggles that never dismiss; the user taps Done.
struct CuisineOptions: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.sgCloseFilterSheet) private var closeFilters
    @Query private var dishes: [Dish]
    @Binding var selection: Cuisine?
    var allowsCreation = true
    private var filterSelection: Binding<Set<String>>?
    @State private var search = ""
    @State private var showsAIDisclosure = false
    @Environment(\.cuisineClassifyRequest) private var classifyRequest
    private var ai: CuisineAI { .shared }

    init(selection: Binding<Cuisine?>, allowsCreation: Bool = true) {
        _selection = selection; self.allowsCreation = allowsCreation
    }
    init(filterSelection: Binding<Set<String>>) {
        _selection = .constant(nil); allowsCreation = false; self.filterSelection = filterSelection
    }
    private func isSelected(_ cuisine: Cuisine) -> Bool {
        filterSelection.map { $0.wrappedValue.contains(cuisine.id) } ?? (selection?.id == cuisine.id)
    }

    private var saved: [Cuisine] { dishes.compactMap(\.cuisine) }
    /// Filtering lists only cuisines the user's cooked Dishes count under (set or suggested),
    /// plus anything already selected; editors list the full catalog.
    private var available: [Cuisine] {
        let all = CuisineCatalog.options(saved: saved + [selection].compactMap { $0 })
        guard let filterSelection else { return all }
        let present = Set(dishes.filter { !$0.attempts.isEmpty }
            .flatMap { CuisineInference.filterCuisines(name: $0.name, saved: $0.cuisine) }.map(\.id))
            .union(filterSelection.wrappedValue)
        return all.filter { present.contains($0.id) }
    }
    private var options: [Cuisine] {
        let all = available
        let key = CuisineCatalog.key(search)
        if key.isEmpty { return all }
        let exact = CuisineCatalog.existing(search, saved: saved)
        return all.filter { CuisineCatalog.key($0.label).contains(key) || $0.id == exact?.id }
    }
    var body: some View {
            List {
                if filterSelection == nil {
                    Button(allowsCreation ? "No cuisine" : "All cuisines") { choose(nil) }
                        .accessibilityIdentifier("cuisine-clear")
                }
                if filterSelection != nil, classifyRequest != nil, ai.scope != nil { aiSection }
                if filterSelection != nil, available.isEmpty {
                    Text("No cuisines in your Grub Rank yet.").foregroundStyle(.secondary)
                }
                Section(search.isEmpty ? "Cuisines" : "Results") {
                    ForEach(options) { cuisine in
                        Button { choose(cuisine) } label: {
                            HStack {
                                Text(cuisine.label).foregroundStyle(SGTheme.ColorToken.primaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                if isSelected(cuisine) { Image(systemName: "checkmark").accessibilityLabel("Selected") }
                            }.frame(minHeight: SGTheme.Size.minimumTap)
                        }
                        .accessibilityAddTraits(isSelected(cuisine) ? .isSelected : [])
                        .accessibilityIdentifier("cuisine-option-\(cuisine.id)")
                    }
                }
                if allowsCreation, CuisineCatalog.existing(search, saved: saved) == nil,
                   let custom = CuisineCatalog.resolve(search, saved: saved) {
                    Button { choose(custom) } label: { Label("Add “\(custom.label)”", systemImage: "plus") }
                        .accessibilityIdentifier("cuisine-add")
                }
                if CuisineCatalog.display(search).unicodeScalars.count > CuisineCatalog.maximumLabelLength {
                    Text("Use 80 characters or fewer.").foregroundStyle(.secondary)
                }
            }
            // Shared search field (not system `.searchable`): its lingering search presentation in a
            // sheet could swallow taps after dismissal. Same X behavior as every library search.
            .safeAreaInset(edge: .top) {
                SGSearchField(placeholder: "Search cuisines", text: $search, identifier: "cuisine-search")
                    .padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.small).background(SGTheme.ColorToken.background)
            }
            .scrollDismissesKeyboard(.interactively)
            .alert("Sort cuisines with AI?", isPresented: $showsAIDisclosure) {
                Button("Turn On") { ai.turnOn() }.accessibilityIdentifier("cuisine-ai-continue")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("StayGrubby sends the names of your Dishes (not photos, notes, Recipes or rankings) to Google Gemini to suggest their cuisines. Google may use what is sent to improve its products and it may be reviewed by people. Cuisines you set yourself always win. You can turn this off here at any time.")
            }
            .navigationTitle("Cuisine").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let filterSelection {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Clear") { filterSelection.wrappedValue = [] }
                            .disabled(filterSelection.wrappedValue.isEmpty).accessibilityIdentifier("filter-group-clear")
                    }
                }
                if let closeFilters {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", action: closeFilters).accessibilityIdentifier("filters-done") }
                }
            }
    }
    @ViewBuilder private var aiSection: some View {
        Section {
            if ai.isConsented {
                HStack {
                    Label(ai.isWorking ? "Sorting cuisines with AI…" : "AI cuisine sorting is on", systemImage: "sparkles")
                        .foregroundStyle(SGTheme.ColorToken.primaryText)
                    Spacer()
                    if ai.isWorking { ProgressView() }
                }.frame(minHeight: SGTheme.Size.minimumTap)
                Button("Turn Off AI Sorting", role: .destructive) { ai.turnOff() }.accessibilityIdentifier("cuisine-ai-off")
            } else {
                Button { showsAIDisclosure = true } label: {
                    Label("Sort Cuisines with AI", systemImage: "sparkles").frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading)
                        .contentShape(Rectangle())
                }.accessibilityIdentifier("cuisine-ai-on")
            }
        } footer: {
            Text(ai.isConsented ? "AI sorts your Dishes by what they are, and one Dish can count under several cuisines. A cuisine you set always counts." : "Without AI, cuisines are guessed on your phone from Dish names.")
        }
    }
    private func choose(_ cuisine: Cuisine?) {
        if let filterSelection, let cuisine {
            if filterSelection.wrappedValue.contains(cuisine.id) { filterSelection.wrappedValue.remove(cuisine.id) }
            else { filterSelection.wrappedValue.insert(cuisine.id) }
            return
        }
        selection = cuisine; dismiss()
    }
}
