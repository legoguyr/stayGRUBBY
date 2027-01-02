import SwiftUI

/// Finds Components to build with: yours first, then ones you can open from other cooks, ranked by the database.
/// New Component sits at the top, so a missing part can be made without leaving.
struct ComponentPicker: View {
    /// Recipe IDs already chosen (shown checked).
    var selected: Set<UUID> = []
    /// Being read right now.
    var busy: Set<UUID> = []
    let choose: (UUID) -> Void
    let created: (Recipe) -> Void
    @Environment(\.socialRequest) private var request
    @State private var query = ""
    @State private var entries: [CookbookEntry] = []
    @State private var loading = true
    @State private var failed = false
    @State private var creating = false
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Button { creating = true } label: {
                    SGDestinationLabel(title: "New Component", subtitle: "From a name, a paste or a Recipe you have", symbol: "plus")
                }.buttonStyle(.plain).padding(.vertical, SGTheme.Space.small).accessibilityIdentifier("component-picker-new")
                Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                ForEach(entries) { entry in
                    Button { choose(entry.recipeID) } label: { ComponentRow(entry: entry, selected: selected.contains(entry.recipeID), busy: busy.contains(entry.recipeID)) }
                        .buttonStyle(.plain).accessibilityIdentifier("component-pick-\(entry.recipeID)")
                    Divider().overlay(SGTheme.ColorToken.border).accessibilityHidden(true)
                }
                if loading && entries.isEmpty { SGLoadingState(label: "Finding Components") }
                if failed { SGLoadFailure("Couldn’t load Components.", identifier: "component-picker") { attempt += 1 } }
                else if !loading && entries.isEmpty {
                    Text(query.isEmpty ? "No Components yet. Make your first one above." : "Nothing matches “\(query)”. You can make it above.")
                        .font(SGTheme.TypeRole.body).foregroundStyle(.secondary).padding(.vertical, SGTheme.Space.large).accessibilityIdentifier("component-picker-empty")
                }
            }.padding(.horizontal, SGTheme.Space.medium).frame(maxWidth: SGTheme.Size.contentMaximum).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively).background(SGTheme.ColorToken.background)
        .safeAreaInset(edge: .top, spacing: 0) {
            SGSearchField(placeholder: "Search Components", text: $query, identifier: "component-search")
                .padding(.horizontal, SGTheme.Space.medium).padding(.vertical, SGTheme.Space.xSmall).background(SGTheme.ColorToken.background)
        }
        .task(id: "\(query)|\(attempt)") { await load() }
        .sheet(isPresented: $creating) { NewComponentView(suggestedName: query) { recipe in created(recipe); attempt += 1 } }
    }
    private func load() async {
        guard let request else { failed = true; loading = false; return }
        if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) } // One request per pause in typing.
        guard !Task.isCancelled else { return }
        loading = true; failed = false
        do {
            let next = try await ComponentLibrary.find(query, match: !query.isEmpty, request: request)
            guard !Task.isCancelled else { return }
            entries = next; loading = false
        } catch is CancellationError {} catch { if !Task.isCancelled { failed = true; loading = false } }
    }
}

/// A Component with its maker and how often it is used; checked when chosen.
struct ComponentRow: View {
    let entry: CookbookEntry
    var selected = false
    var busy = false
    private var detail: String {
        [entry.mine == true ? "Yours" : entry.creator.map { "by \($0.displayName)" }, (entry.uses ?? 0) > 0 ? ComponentUse.text(entry.uses ?? 0) : nil,
         entry.cuisine].compactMap { $0 }.joined(separator: " · ")
    }
    var body: some View {
        CookbookRowLayout {
            RecipePhoto(id: entry.photoID, name: entry.recipeTitle, role: .thumbnail).sgPhotoFrame(.thumbnail).accessibilityHidden(true)
        } identity: {
            CookbookRowTitle(text: entry.recipeTitle)
            if !detail.isEmpty { Text(detail).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).sgLineLimit(1) }
        } trailing: {
            if busy { ProgressView() } else {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(selected ? SGTheme.ColorToken.accent : Color.secondary)
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel("\(entry.recipeTitle), \(detail)")
            .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
