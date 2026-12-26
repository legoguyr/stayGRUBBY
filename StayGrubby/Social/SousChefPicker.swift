import SwiftUI

/// Who a Sous Chef picker lists and in what order. The people you tag most come first everywhere (tagging in a
/// cook or a Recipe, and sending); everyone else follows in the server's order. The server decides who is
/// eligible; ordering never adds anyone to a list they weren't returned for unless the host says both lists
/// share one eligibility rule (`sharesEligibility`, tagging).
@MainActor @Observable final class SousChefPickerModel {
    private(set) var people: [SocialPerson] = []
    private(set) var cursor: String?
    private(set) var loading = false
    private(set) var failed = false
    @ObservationIgnored private let sharesEligibility: Bool
    private var frequent: [SocialPerson] = []
    @ObservationIgnored private var frequentLoaded = false
    @ObservationIgnored private var generation = UUID()

    init(sharesEligibility: Bool = false) { self.sharesEligibility = sharesEligibility }

    var ordered: [SocialPerson] { Self.order(people, frequent: frequent, sharesEligibility: sharesEligibility) }
    /// Pure, so it is unit-tested.
    nonisolated static func order(_ people: [SocialPerson], frequent: [SocialPerson], sharesEligibility: Bool) -> [SocialPerson] {
        guard !people.isEmpty else { return [] }
        let listed = Set(people.map(\.id))
        let first = sharesEligibility ? frequent : frequent.filter { listed.contains($0.id) }
        let ids = Set(first.map(\.id))
        return first + people.filter { !ids.contains($0.id) }
    }
    /// Name or username, with or without the "@".
    nonisolated static func matches(_ person: SocialPerson, query: String) -> Bool {
        var text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("@") { text.removeFirst() }
        return text.isEmpty || person.displayName.localizedCaseInsensitiveContains(text) || person.username.localizedCaseInsensitiveContains(text)
    }
    func cancel() { generation = UUID(); loading = false }
    func clear() { cancel(); people = []; cursor = nil }

    func load(after: String? = nil, request: SocialRequest?, page fetch: (_ after: String?) async throws -> SocialPeoplePage) async {
        guard let request else { failed = true; return }
        let token = UUID(); generation = token; loading = true; failed = false
        defer { if generation == token { loading = false } }
        // Fetched alongside the first page and applied with it, so the list doesn't reorder in place.
        let ranking: Task<Void, Never>? = after == nil && !frequentLoaded ? Task { await loadFrequent(request) } : nil
        do {
            let next = try await fetch(after)
            await ranking?.value
            guard !Task.isCancelled, generation == token else { return }
            if after == nil { people = [] }
            let ids = Set(people.map(\.id))
            people += next.people.filter { !ids.contains($0.id) }; cursor = next.nextCursor
        } catch is CancellationError {} catch {
            guard generation == token else { return }
            failed = true; if after == nil { people = []; cursor = nil }
        }
    }
    /// Ordering only: any failure (including an older server) keeps the plain list.
    private func loadFrequent(_ request: SocialRequest) async {
        guard let data = try? await request("sous_chef_tags", "frequent", .init()),
              let page = try? JSONDecoder().decode(SocialPeoplePage.self, from: data) else { return }
        frequent = page.people; frequentLoaded = true
    }
}

/// The one list for choosing Sous Chefs: search, the people you tag most first, check circles, Load More, and
/// the host's explanation above and action below.
struct SousChefPicker<Header: View, Footer: View>: View {
    let title: String
    let model: SousChefPickerModel
    @Binding var query: String
    /// Hides the list once the host is finished with it (everything sent).
    var showsPeople = true
    var busy = false
    var emptyMessage = "Your current Sous Chefs will appear here."
    var rowIdentifier: String
    var doneIdentifier: String
    let isSelected: (SocialPerson) -> Bool
    /// Already handled, shown checked and not tappable ("Sent").
    var settled: (SocialPerson) -> Bool = { _ in false }
    let toggle: (SocialPerson) -> Void
    /// Loads the first page (nil) or the one after a cursor.
    let load: (_ after: String?) async -> Void
    let done: () -> Void
    @ViewBuilder var header: Header
    @ViewBuilder var footer: Footer
    @State private var searching = false
    var body: some View {
        NavigationStack {
            SGEditorialList {
                header
                if showsPeople {
                    let shown = model.ordered.filter { SousChefPickerModel.matches($0, query: query) }
                    if model.loading && model.people.isEmpty { SGLoadingState(label: "Loading Sous Chefs") }
                    if model.failed {
                        SGLoadFailure("Couldn’t load your Sous Chefs. Check your connection and retry.", identifier: "sous-chef-picker") { Task { await load(nil) } }
                    } else if !model.loading && shown.isEmpty {
                        ContentUnavailableView(query.isEmpty ? "No Sous Chefs yet" : "No one found", systemImage: "person.2",
                                               description: Text(query.isEmpty ? emptyMessage : "Try another name or username."))
                    }
                    ForEach(shown) { person in
                        SocialPersonSelectionRow(person: person, selected: isSelected(person) || settled(person)) { toggle(person); searching = false }
                            .disabled(busy || settled(person))
                            .accessibilityValue(settled(person) ? "Sent" : isSelected(person) ? "Selected" : "Not selected")
                            .accessibilityIdentifier("\(rowIdentifier)-\(person.id)")
                    }
                    if let cursor = model.cursor { SGLoadMore(loading: model.loading || busy) { Task { await load(cursor) } } }
                }
            }
            .searchable(text: $query, isPresented: $searching, prompt: "Search your Sous Chefs")
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: done).disabled(busy).accessibilityIdentifier(doneIdentifier) } }
            .safeAreaInset(edge: .bottom) { footer }
        }
    }
}
