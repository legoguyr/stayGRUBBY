import SwiftUI

/// Reusable current leaderboard sharing, distinct from the first-unlock event.
struct TopThreeShareAction: View {
    let list: RankingList?
    var title = "Share My Top 3"
    var identifier = "profile-share-top-three"
    var compact = false
    /// A short visible word beside the compact icon, so it never looks like a neighbouring
    /// icon-only Share (My Kitchen: the header shares the Kitchen link; this shares the image).
    var compactLabel: String? = nil
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @State private var sharing: RenderedDishShareCard?
    @State private var notice: ShareCardNotice?
    private var model: TopThreeShareCardModel? { list.flatMap { .make(in: $0) } }
    var body: some View {
        Group {
            if compact { shareButton.buttonStyle(.plain) }
            else { shareButton.buttonStyle(SGButtonStyle()) }
        }
        .disabled(model == nil).accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
        .accessibilityHint(model == nil ? "Rank \(ScoreUnlockPolicy.requiredRankedEntryCount) cooks to unlock sharing" : "Shares your current top three cooks as an image. Choose Save Image to save it to Photos.")
        .shareCardSheet(card: $sharing, notice: $notice)
        .onChange(of: model) { _, next in if next == nil { sharing = nil } }
    }
    private var shareButton: some View {
        Button {
            guard let current = model else { return }
            do { sharing = try ShareCardRenderer.render(topThree: current, mediaRoot: mediaRoot) }
            catch { notice = .preparationFailed(error.localizedDescription) }
        } label: {
            if compact {
                if let compactLabel {
                    Label(compactLabel, systemImage: model == nil ? "lock.fill" : "square.and.arrow.up")
                        .font(SGTheme.TypeRole.secondary.weight(.semibold)).sgUtilityTint()
                        .frame(minHeight: SGTheme.Size.minimumTap).contentShape(Rectangle())
                } else {
                    SGToolbarIcon(symbol: model == nil ? "lock.fill" : "square.and.arrow.up").sgUtilityTint()
                }
            } else { Label(title, systemImage: model == nil ? "lock.fill" : "square.and.arrow.up").frame(maxWidth: .infinity) }
        }
    }
}
