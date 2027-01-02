import SwiftUI

// One Recipe page (owner request, December 26, 2026: "Lego system"). The Recipe itself, the revision a post
// shared, the one a cook used, an old revision in Recipe History and a tagged or attached Recipe are all this
// page in the same order; each host adds only what that copy can do. A historical copy says so under its
// name, and nothing here edits or fetches: hosts pass content they were already allowed to read.

struct RecipePage<Byline: View, Stats: View, Actions: View, More: View, Footer: View>: View {
    let content: RecipeContent
    /// Nil when the host already shows the photo (the Dish page).
    var hero: FoodHero.Photo? = nil
    var heroIdentifier = "recipe-hero"
    var eyebrow: String? = nil
    /// Hidden on the Dish page when the Recipe has the Dish's own name.
    var showsTitle = true
    var titleFont = SGTheme.TypeRole.hero
    /// Names the title, description and credit for this copy ("recipe", "shared-recipe", "recipe-snapshot").
    var identifiers = RecipePageIdentifiers()
    /// "Created by …": the original creator only, never who passed it along (owner decision, December 23, 2026).
    var credit: String? = nil
    /// What makes this copy different ("Revision 2. The current Recipe may have changed.").
    var note: String? = nil
    /// Set only for the Recipe's owner on its current revision.
    var videoEditing: RecipeVideoEditing? = nil
    /// The viewer's own Recipe (not a copy of someone's).
    var isMine = false
    @ViewBuilder var byline: Byline
    @ViewBuilder var stats: Stats
    @ViewBuilder var actions: Actions
    @ViewBuilder var more: More
    @ViewBuilder var footer: Footer
    private var facts: String {
        [content.cuisine, content.course.flatMap { DishCategory(rawValue: $0)?.label }].compactMap { $0 }.joined(separator: " · ")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.large) {
            if let hero { FoodHero(photo: hero, name: content.title, identifier: heroIdentifier) }
            VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
                if let eyebrow { SGEyebrow(text: eyebrow).accessibilityIdentifier("recipe-not-cooked") }
                if showsTitle {
                    Text(content.title).font(titleFont).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier(identifiers.title)
                }
                if !facts.isEmpty { Text(facts).font(SGTheme.TypeRole.body).foregroundStyle(.secondary) }
                if let source = FoodSource(content, isMine: isMine) { SourceSummary(source: source) }
                if let credit { Text("Created by \(credit)").font(SGTheme.TypeRole.body).accessibilityIdentifier(identifiers.credit) }
                if let note {
                    Text(note).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("recipe-copy-note")
                }
                byline
                if let description = content.description, !description.isEmpty {
                    Text(description).font(SGTheme.TypeRole.reading).lineSpacing(6).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(identifiers.description)
                }
                stats
            }
            // Facts, then the actions, Videos, Ingredients and Method (compact reader, December 9, 2026).
            RecipeReadingBody(content: content, videoEditing: videoEditing) { actions }
            more
            Divider()
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                footer
            }.font(SGTheme.TypeRole.body)
        }
    }
}

struct RecipePageIdentifiers {
    var title = "recipe-title", description = "recipe-description", credit = "recipe-attribution"
    static let shared = Self(title: "shared-recipe-title", description: "shared-recipe-description", credit: "shared-recipe-creator")
    static let snapshot = Self(title: "recipe-snapshot-title", description: "recipe-snapshot-description", credit: "recipe-snapshot-creator")
}

/// A read-only copy of a Recipe on its own page: only the content, an optional note and optional actions.
struct RecipeCopyPage<Actions: View, Footer: View>: View {
    let content: RecipeContent
    var hero: FoodHero.Photo? = nil
    var identifiers = RecipePageIdentifiers.snapshot
    var credit: String? = nil
    var note: String? = nil
    @ViewBuilder var actions: Actions
    @ViewBuilder var footer: Footer
    var body: some View {
        RecipePage(content: content, hero: hero ?? content.photoID.map { .recipe(RecipePhoto(id: $0, name: content.title)) }, identifiers: identifiers,
                   credit: credit ?? RecipeSharingPolicy.originalCreator(content), note: note) { EmptyView() } stats: { EmptyView() } actions: { actions } more: { MadeWithLines(items: content.madeWith ?? []) } footer: { footer }
    }
}
extension RecipeCopyPage where Actions == EmptyView, Footer == EmptyView {
    init(content: RecipeContent) { self.init(content: content, actions: { EmptyView() }, footer: { EmptyView() }) }
}
