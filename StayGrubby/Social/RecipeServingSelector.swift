import SwiftUI

/// The one serving control for every Recipe reader (TestFlight feedback, December 8, 2026).
///
/// Shows the count being cooked, what the Recipe states as written, and Reset back to it. When a Recipe does
/// not state its yield, the starting count is labelled as a starting point the reader can change; it is
/// never saved or shown as the Recipe's own yield. View-only: nothing here writes.
struct RecipeServingSelector: View {
    let yield: RecipeYield
    /// The starting count the reader chose for a Recipe without a stated yield.
    @Binding var assumedBase: Int?
    /// The count being cooked; nil means as written.
    @Binding var servings: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var base: Int { yield.isStated ? yield.base : (assumedBase ?? yield.base) }
    private var count: Int { servings ?? base }
    private var scaled: Bool { count != base }
    private var noun: String { yield.label(count).dropFirst(String(count).count + 1).description }

    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.compact) {
            HStack(alignment: .center, spacing: SGTheme.Space.medium) {
                VStack(alignment: .leading, spacing: 2) {
                    SGEyebrow(text: yield.countsServings ? "Servings" : "Makes")
                    HStack(alignment: .firstTextBaseline, spacing: SGTheme.Space.xSmall) {
                        Text("\(count)").font(SGTheme.TypeRole.score).contentTransition(.numericText()).monospacedDigit()
                        Text(noun).font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                    }
                }
                // The Stepper speaks the label and count; the visible text is not read twice.
                .accessibilityHidden(true)
                Spacer(minLength: 0)
                Stepper(yield.countsServings ? "Servings" : "Makes \(noun)",
                        value: Binding(get: { count }, set: { servings = $0 == base ? nil : $0 }), in: yield.bounds)
                    .labelsHidden().fixedSize()
                    .accessibilityIdentifier("recipe-servings")
            }
            HStack(alignment: .firstTextBaseline, spacing: SGTheme.Space.compact) {
                Text(caption).font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("recipe-servings-caption")
                Spacer(minLength: 0)
                if scaled {
                    Button("Reset") { servings = nil }
                        .font(SGTheme.TypeRole.body.weight(.semibold)).tint(SGTheme.ColorToken.accent)
                        .frame(minHeight: SGTheme.Size.minimumTap)
                        .accessibilityLabel(yield.isStated ? "Reset to \(yield.label(base)) as written" : "Reset to \(base) servings").accessibilityIdentifier("recipe-servings-reset")
                }
            }
            if !yield.isStated {
                Menu {
                    Picker("Recipe serves", selection: Binding(get: { base }, set: { assumedBase = $0; servings = nil })) {
                        ForEach(1...12, id: \.self) { Text($0 == 1 ? "1 serving" : "\($0) servings").tag($0) }
                    }
                } label: {
                    SGBrowseControlLabel(title: "Recipe serves \(base)", symbol: "person.2", active: assumedBase != nil)
                }
                .accessibilityLabel("Recipe serves \(base). Change the starting servings")
                .accessibilityIdentifier("recipe-servings-base")
            }
        }
        .sgCard()
        .animation(reduceMotion ? nil : SGTheme.Motion.quick, value: count)
    }

    private var caption: String {
        if !yield.isStated {
            return scaled ? "Scaled from \(base). Amounts are rounded to measurable sizes."
                          : "This Recipe doesn’t list servings, so amounts start from \(base)."
        }
        return scaled ? "Scaled from \(yield.label(base)) as written. Amounts are rounded to measurable sizes."
                      : "As written."
    }
}
