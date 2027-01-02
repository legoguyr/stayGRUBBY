import SwiftUI

/// Readable content shared by every Recipe surface: the Recipe reader, a shared post's Recipe, Recipe
/// History and Cook snapshots. Serving scaling (`RecipeScaling`) and list-marker cleanup
/// (`RecipeTextNormalizer`) are value-only projections; the saved Recipe is never changed here.
/// Order: facts (times, yield and servings) → the host's actions → Videos (January 1, 2027) → Ingredients → Method.
struct RecipeReadingBody<Actions: View>: View {
    let content: RecipeContent
    var videoEditing: RecipeVideoEditing? = nil
    @ViewBuilder var actions: Actions
    @State private var servings: Int?
    @State private var assumedBase: Int?
    @State private var units = RecipeUnitMode.original
    private var yield: RecipeYield { RecipeYield.parse(content.yield) }
    private var base: Int { yield.isStated ? yield.base : (assumedBase ?? yield.base) }
    private var displayed: RecipeContent {
        let scaled = RecipeScaling.content(content, from: base, to: servings ?? base, yield: yield)
        return RecipeUnits.showsControl && units != .original ? RecipeUnits.content(scaled, mode: units, servings: nil) : scaled
    }
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.large) {
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                RecipeFactsPanel(content: content, yield: yield, assumedBase: $assumedBase, servings: $servings)
                actions
            }
            RecipeVideosSection(videos: content.videos ?? [], editing: videoEditing)
            if RecipeUnits.showsControl { unitControl }
            VStack(alignment: .leading, spacing: SGTheme.Space.compact) {
                SGSectionHeader(title: "Ingredients") { countLabel(ingredientCount, "ingredient") }
                ForEach(displayed.orderedComponents) { part in
                    VStack(alignment: .leading, spacing: 0) {
                        sectionTitle(part)
                        ForEach(part.ingredients) { ingredient in
                            ingredientRow(ingredient).padding(.vertical, SGTheme.Space.small)
                            Divider().accessibilityHidden(true)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                SGSectionHeader(title: "Method") { countLabel(stepCount, "step") }.accessibilityIdentifier("recipe-method-heading")
                ForEach(displayed.orderedComponents) { part in
                    VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
                        sectionTitle(part)
                        ForEach(Array(part.steps.enumerated()), id: \.element.id) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: SGTheme.Space.medium) {
                                Text("\(offset(part.id)+index+1)").font(.title2.bold()).foregroundStyle(SGTheme.ColorToken.accent).frame(minWidth: 25, alignment: .leading)
                                Text(step.instruction).font(SGTheme.TypeRole.reading).lineSpacing(7).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                            }.accessibilityElement(children: .combine).accessibilityLabel("Step \(offset(part.id)+index+1). \(step.instruction)")
                        }
                    }
                }
            }
            if let tips = content.tips, !tips.isEmpty {
                VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
                    SGEyebrow(text: "Recipe tips")
                    Text(tips).font(SGTheme.TypeRole.reading).lineSpacing(6).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !content.dietTags.isEmpty {
                Text("Diet as written: " + CookingProductOptions.diets.filter(content.dietTags.contains).map(\.label).joined(separator: ", "))
                    .font(SGTheme.TypeRole.body).accessibilityIdentifier("recipe-diet-information")
            }
            if let allergens = content.allergens, !allergens.contains.isEmpty || !allergens.possible.isEmpty {
                // The same plain Contains line as a cook (December 9, 2026); the food-safety note lives in the
                // Community Guidelines rather than being repeated under every Recipe.
                VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                    ContainsLine(items: allergens.contains.compactMap { Allergen(rawValue: $0)?.label }, identifier: "recipe-contains")
                    ContainsLine("Possible", items: allergens.possible.compactMap { Allergen(rawValue: $0)?.label }, identifier: "recipe-possible")
                }.accessibilityElement(children: .contain).accessibilityIdentifier("recipe-allergen-information")
            }
        }.textSelection(.enabled)
    }
    private var ingredientCount: Int { content.orderedComponents.reduce(0) { $0 + $1.ingredients.count } }
    private var stepCount: Int { content.orderedComponents.reduce(0) { $0 + $1.steps.count } }
    @ViewBuilder private func countLabel(_ count: Int, _ noun: String) -> some View {
        if count > 0 { Text(count == 1 ? "1 \(noun)" : "\(count) \(noun)s").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).monospacedDigit() }
    }
    private var unitControl: some View {
        Menu { Picker("Units", selection: $units) { ForEach(RecipeUnitMode.allCases) { Text($0.rawValue).tag($0) } } }
            label: { SGBrowseControlLabel(title: units == .original ? "Units" : units.rawValue, symbol: "arrow.left.arrow.right", active: units != .original) }
            .accessibilityLabel("Units, \(units.rawValue)").accessibilityIdentifier("recipe-units")
    }
    @ViewBuilder private func sectionTitle(_ part: RecipeComponent) -> some View {
        if content.orderedComponents.count > 1 { Text(part.title?.isEmpty == false ? part.title! : "Untitled section").font(.title3.bold()).accessibilityAddTraits(.isHeader).padding(.top, 4) }
    }
    private func ingredientRow(_ row: RecipeIngredient) -> some View {
        RecipeIngredientLabel(row: row).accessibilityElement(children: .ignore).accessibilityLabel(IngredientLineFormatter.accessibilityLine(row))
    }
    private func offset(_ id: UUID) -> Int { content.orderedComponents.prefix { $0.id != id }.reduce(0) { $0+$1.steps.count } }
}
extension RecipeReadingBody where Actions == EmptyView {
    init(content: RecipeContent) { self.init(content: content) { EmptyView() } }
}
