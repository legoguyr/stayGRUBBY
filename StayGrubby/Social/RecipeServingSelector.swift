import SwiftUI

/// The Recipe's at-a-glance facts in one compact block (physical iPhone feedback, December 9, 2026):
/// Prep · Cook · Total on one row, then Yield once with serving adjustment beside it. Replaces the
/// separate metric grid and the standalone servings card. View-only: nothing here writes.
struct RecipeFactsPanel: View {
    let content: RecipeContent
    let yield: RecipeYield
    @Binding var assumedBase: Int?
    @Binding var servings: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.stack) {
            RecipeTimeStrip(content: content)
            RecipeServingSelector(writtenYield: content.yield, yield: yield, assumedBase: $assumedBase, servings: $servings)
        }
        .padding(.vertical, SGTheme.Space.stack)
        .overlay(alignment: .top) { SGHairline() }
        .overlay(alignment: .bottom) { SGHairline() }
    }
}

private struct SGHairline: View {
    var body: some View { Rectangle().fill(SGTheme.ColorToken.separator).frame(height: 1).accessibilityHidden(true) }
}

/// Prep, Cook and Total side by side. Only stated times appear; nothing is estimated.
struct RecipeTimeStrip: View {
    let content: RecipeContent
    @Environment(\.dynamicTypeSize) private var size
    private var times: [(title: String, minutes: Int)] {
        [("Prep", content.prepMinutes), ("Cook", content.cookMinutes), ("Total", content.totalMinutes)]
            .compactMap { title, value in value.map { (title, $0) } }
    }
    var body: some View {
        if !times.isEmpty {
            let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: SGTheme.Space.compact))
                                                  : AnyLayout(HStackLayout(alignment: .top, spacing: SGTheme.Space.large))
            layout {
                ForEach(times, id: \.title) { time in
                    RecipeFact(title: time.title, value: Self.text(time.minutes))
                        .accessibilityElement(children: .ignore).accessibilityLabel("\(time.title) \(Self.text(time.minutes))")
                }
            }.accessibilityIdentifier("recipe-times")
        }
    }
    /// "45 min", "1 hr", "1 hr 20 min".
    static func text(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }
}

/// One small-caps label over a semibold value: the shared look of every Recipe fact.
struct RecipeFact: View {
    let title: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.caption2.bold()).tracking(0.8).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.semibold)).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Yield, shown once, with − / + beside it (universal scaling, December 8, 2026; compact, December 9).
///
/// As written, the Recipe's own yield text is shown. Scaled, the line shows the new count, a quiet
/// "Scaled from …" note and Reset. A Recipe that does not state its yield shows the starting count as
/// "not stated" with a menu to change it; it is never presented as the Recipe's yield and never saved.
/// Pan sizes ("9 × 9-inch tray") count batches, never servings.
struct RecipeServingSelector: View {
    var writtenYield: String?
    let yield: RecipeYield
    @Binding var assumedBase: Int?
    @Binding var servings: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var base: Int { yield.isStated ? yield.base : (assumedBase ?? yield.base) }
    private var count: Int { servings ?? base }
    private var scaled: Bool { count != base }
    /// The Recipe's own yield words ("4–6 servings", "9 × 9-inch tray"), else the computed label.
    private var asWritten: String {
        if yield.isStated, let written = writtenYield?.trimmingCharacters(in: .whitespacesAndNewlines), !written.isEmpty {
            return written.replacingOccurrences(of: #"^(?:yields?|makes|serves)\s*:?\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return yield.label(base)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            HStack(alignment: .center, spacing: SGTheme.Space.small) {
                RecipeFact(title: yield.countsServings ? "Serves" : "Makes", value: scaled ? yield.label(count) : asWritten)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("recipe-yield-value")
                    // The Stepper speaks the label and count; the visible text is not read twice.
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Stepper(yield.countsServings ? "Servings" : "Makes",
                        value: Binding(get: { count }, set: { servings = $0 == base ? nil : $0 }), in: yield.bounds)
                    .labelsHidden().fixedSize()
                    .accessibilityIdentifier("recipe-servings")
            }
            if scaled || !yield.isStated { note }
        }
        .animation(reduceMotion ? nil : SGTheme.Motion.quick, value: count)
    }

    /// One quiet line: the starting point (when not stated) or what it is scaled from, then Reset.
    private var note: some View {
        HStack(alignment: .center, spacing: SGTheme.Space.small) {
            if !yield.isStated {
                Menu {
                    Picker("Recipe serves", selection: Binding(get: { base }, set: { assumedBase = $0; servings = nil })) {
                        ForEach(1...12, id: \.self) { Text($0 == 1 ? "1 serving" : "\($0) servings").tag($0) }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("Servings not stated · starting from \(base)")
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }.font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
                .accessibilityLabel("Servings not stated. Starting from \(base). Change the starting servings")
                .accessibilityIdentifier("recipe-servings-base")
            } else {
                Text("Scaled from \(asWritten)").font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("recipe-servings-caption")
            }
            Spacer(minLength: 0)
            if scaled {
                Button("Reset") { servings = nil }
                    .font(SGTheme.TypeRole.footnote.weight(.semibold)).foregroundStyle(SGTheme.ColorToken.accent)
                    .buttonStyle(.plain).frame(minWidth: SGTheme.Size.minimumTap, minHeight: SGTheme.Size.minimumTap)
                    .contentShape(Rectangle())
                    .accessibilityLabel(yield.isStated ? "Reset to \(yield.label(base)) as written" : "Reset to \(base) servings")
                    .accessibilityIdentifier("recipe-servings-reset")
            }
        }
    }
}
