import SwiftUI

struct CookVersionSelectionView: View {
    let dishes: [Dish]
    var query = ""
    var selectedID: UUID?
    var disabled = false
    let onSelect: (CookingAttempt) -> Void
    private var cooks: [CookingAttempt] {
        dishes.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .flatMap { $0.attempts.sorted { $0.sequenceNumber > $1.sequenceNumber } }
            .filter { CookbookSearch.matches([ $0.dish?.name, $0.versionTitle, $0.versionLabel ].compactMap { $0 }.joined(separator: " "), query: query) }
    }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: SGTheme.Space.small) {
                if cooks.isEmpty { ContentUnavailableView.search(text: query) }
                ForEach(cooks) { cook in
                    Button { onSelect(cook) } label: {
                        SGCookRow(photo: .cook(cook.primaryImage), title: cook.dish?.name ?? cook.displayName,
                                  detail: [cook.meaningfulVersionLabel, cook.cookedAt?.formatted(date: .abbreviated, time: .omitted) ?? "Date unknown"].compactMap { $0 }.joined(separator: " · "),
                                  mark: cook.id == selectedID ? .current : .opens)
                    }.buttonStyle(.plain).disabled(disabled).accessibilityValue(cook.id == selectedID ? "Selected" : "Not selected")
                        .accessibilityIdentifier("choose-cook-\(cook.id)")
                }
            }.padding(SGTheme.Space.medium)
        }.background(SGTheme.ColorToken.background)
    }
}
