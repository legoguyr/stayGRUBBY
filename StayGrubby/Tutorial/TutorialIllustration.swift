import SwiftUI

/// The illustration for one tutorial page, drawn with the app's own tokens, score component and tab
/// icons. `step` advances the short demonstration; Reduce Motion (or `animated: false`, e.g. for
/// marketing renders) shows the finished state with no movement.
struct TutorialIllustration: View {
    let page: TutorialPage
    var animated = true
    @Environment(\.sgReduceMotion) private var reduceMotion
    @State private var step = 0
    /// This or that is interactive: tapping a card picks it (no ranking is recorded anywhere).
    @State private var picked: Int?

    private var still: Bool { reduceMotion || !animated }
    private var shown: Int { still ? Self.finalStep : step }
    static let finalStep = 3

    var body: some View {
        content
            .frame(maxWidth: 340)
            .padding(SGTheme.Space.medium)
            .background(SGTheme.ColorToken.surface, in: RoundedRectangle(cornerRadius: SGTheme.Radius.hero))
            .overlay { RoundedRectangle(cornerRadius: SGTheme.Radius.hero).stroke(SGTheme.ColorToken.border) }
            .accessibilityElement(children: page == .ranking ? .contain : .ignore)
            .accessibilityLabel(page.illustrationLabel)
            .accessibilityIdentifier("tutorial-illustration-\(page.rawValue)")
            .task(id: still) {
                guard !still, picked == nil else { return }
                step = 0
                // A short loop: reveal, hold on the finished state, start again.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(step == Self.finalStep ? 2200 : 750))
                    guard !Task.isCancelled else { return }
                    withAnimation(SGTheme.Motion.standard) { step = step == Self.finalStep ? 0 : step + 1 }
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .thePass: thePass
        case .ranking: thisOrThat
        case .recipes: recipes
        case .sousChefs: sousChefs
        }
    }

    // MARK: Pages

    private var thisOrThat: some View {
        VStack(spacing: SGTheme.Space.small) {
            Text("Which was better?").font(SGTheme.TypeRole.headline)
            HStack(spacing: SGTheme.Space.small) {
                pick(0, "Mushroom Risotto", symbol: "fork.knife")
                Text("or").font(SGTheme.TypeRole.eyebrow).foregroundStyle(.secondary).accessibilityHidden(true)
                pick(1, "Pan-Seared Duck Breast", symbol: "flame")
            }
            HStack(spacing: SGTheme.Space.xSmall) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule().fill(index < (picked == nil ? shown : 3) ? SGTheme.Brand.red : SGTheme.ColorToken.separator).frame(height: 4)
                }
            }.padding(.top, SGTheme.Space.xSmall)
            Text(picked != nil ? "Nice pick. That’s all ranking takes." : shown >= 3 ? "Got it. One more?" : "Tap the one you liked more")
                .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).contentTransition(.opacity)
        }
    }

    private func pick(_ index: Int, _ name: String, symbol: String) -> some View {
        let chosen = picked.map { $0 == index } ?? (index == 0 && shown >= 2)
        let faded = picked.map { $0 != index } ?? (index == 1 && shown >= 2)
        return Button {
            if reduceMotion { picked = index } else { withAnimation(SGTheme.Motion.standard) { picked = index } }
        } label: { choice(name, symbol: symbol, chosen: chosen, faded: faded) }
        .buttonStyle(.plain)
        .accessibilityLabel(name).accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("tutorial-pick-\(index)")
    }

    private func choice(_ name: String, symbol: String, chosen: Bool, faded: Bool = false) -> some View {
        VStack(spacing: SGTheme.Space.xSmall) {
            Tile(symbol: symbol, size: 84)
            Text(name).font(SGTheme.TypeRole.body.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
        }
        .padding(SGTheme.Space.small).frame(maxWidth: .infinity)
        .background(SGTheme.ColorToken.background, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card))
        .overlay {
            RoundedRectangle(cornerRadius: SGTheme.Radius.card)
                .stroke(chosen ? SGTheme.Brand.red : SGTheme.ColorToken.border, lineWidth: chosen ? SGTheme.Size.selectedBorder : SGTheme.Size.border)
        }
        .overlay(alignment: .topTrailing) {
            if chosen { Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(SGTheme.Brand.red).padding(SGTheme.Space.xSmall).transition(.scale.combined(with: .opacity)) }
        }
        .scaleEffect(chosen ? 1.03 : 1).opacity(faded ? 0.55 : 1)
    }

    private var thePass: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            HStack(spacing: SGTheme.Space.xSmall) {
                Image("TabPassFill").renderingMode(.template).resizable().scaledToFit().frame(width: 20, height: 20)
                    .foregroundStyle(SGTheme.ColorToken.accent)
                Text("The Pass").font(SGTheme.TypeRole.section)
            }
            VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                HStack(spacing: SGTheme.Space.xSmall) {
                    SocialAvatar(name: "Maya", path: nil, size: 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Maya").font(SGTheme.TypeRole.headline)
                        Text("@maya").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    }
                    Spacer()
                    SGScore(text: "9.4", role: .pill)
                }
                Tile(symbol: "camera", size: nil).frame(height: 96)
                Text("Herb-Crusted Rack of Lamb").font(SGTheme.TypeRole.headline).lineLimit(1)
                Text("Sunday dinner, finally nailed the crust.").font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                HStack(spacing: SGTheme.Space.xSmall) {
                    Text("🙌").font(.title3).scaleEffect(shown >= 2 ? 1.15 : 1)
                    Text(shown >= 1 ? "\(shown >= 2 ? 4 : 3) Hands" : "Give Hands").font(SGTheme.TypeRole.secondary.weight(.semibold))
                        .contentTransition(.numericText())
                    Spacer()
                    Label(shown >= 3 ? "2" : "1", systemImage: "bubble.right").font(SGTheme.TypeRole.secondary)
                        .foregroundStyle(.secondary).contentTransition(.numericText())
                }
            }
            .padding(SGTheme.Space.small)
            .background(SGTheme.ColorToken.background, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card))
        }
    }

    /// The one Recipe box: a plain paragraph goes in, a formatted Recipe comes out.
    private var recipes: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            Text("RECIPE").font(SGTheme.TypeRole.eyebrow).foregroundStyle(SGTheme.ColorToken.accent)
            Text(TutorialPage.exampleRecipeText)
                .font(SGTheme.TypeRole.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(SGTheme.Space.small).frame(maxWidth: .infinity, alignment: .leading)
                .background(SGTheme.ColorToken.background, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field))
                .overlay { RoundedRectangle(cornerRadius: SGTheme.Radius.field).stroke(SGTheme.ColorToken.border) }
            if shown >= 1 {
                Image(systemName: "arrow.down").font(SGTheme.TypeRole.headline).foregroundStyle(SGTheme.ColorToken.accent)
                    .frame(maxWidth: .infinity).transition(.opacity)
            }
            if shown >= 2 {
                HStack(spacing: SGTheme.Space.small) {
                    Tile(symbol: "book.closed", size: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(TutorialPage.exampleRecipeTitle).font(SGTheme.TypeRole.headline).lineLimit(1)
                        Text("Serves 4 · \(TutorialPage.exampleRecipeSummary)").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if shown >= 3 {
                        Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(SGTheme.Brand.red)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(SGTheme.Space.small).frame(maxWidth: .infinity, alignment: .leading)
                .background(SGTheme.ColorToken.background, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var sousChefs: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.small) {
            HStack(spacing: SGTheme.Space.xSmall) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                Text("maya").font(SGTheme.TypeRole.body)
                Spacer()
            }
            .padding(SGTheme.Space.small)
            .background(SGTheme.ColorToken.background, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field))
            HStack(spacing: SGTheme.Space.small) {
                SocialAvatar(name: "Maya", path: nil, size: 36)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Maya").font(SGTheme.TypeRole.headline)
                    Text("@maya").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                }
                Spacer()
                Text(shown >= 2 ? "Sous Chefs" : shown >= 1 ? "Requested" : "Request")
                    .font(SGTheme.TypeRole.secondary.weight(.semibold))
                    .foregroundStyle(shown == 0 ? SGTheme.ColorToken.onAccent : .primary)
                    .padding(.horizontal, SGTheme.Space.small).padding(.vertical, SGTheme.Space.xSmall)
                    .background(shown == 0 ? SGTheme.ColorToken.buttonAccent : SGTheme.ColorToken.elevatedSurface, in: Capsule())
                    .contentTransition(.opacity)
            }
            .padding(SGTheme.Space.small)
            .background(SGTheme.ColorToken.background, in: RoundedRectangle(cornerRadius: SGTheme.Radius.card))
            if shown >= 3 {
                HStack(spacing: SGTheme.Space.xSmall) {
                    Text("Cooked with").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                    SocialAvatar(name: "Maya", path: nil, size: 24)
                    Text("@maya 🧑‍🍳").font(SGTheme.TypeRole.secondary.weight(.semibold))
                    Spacer()
                }
                .padding(SGTheme.Space.small)
                .background(SGTheme.ColorToken.background, in: RoundedRectangle(cornerRadius: SGTheme.Radius.field))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

/// A plain photo stand-in: no stock imagery or gradients, just the surface and a quiet symbol.
private struct Tile: View {
    let symbol: String
    let size: CGFloat?
    var body: some View {
        RoundedRectangle(cornerRadius: SGTheme.Radius.field)
            .fill(SGTheme.ColorToken.elevatedSurface)
            .overlay { Image(systemName: symbol).font(.title2).foregroundStyle(SGTheme.ColorToken.placeholderMark) }
            .frame(width: size, height: size)
            .frame(maxWidth: size == nil ? .infinity : nil)
    }
}
