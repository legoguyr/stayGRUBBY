import SwiftUI

/// Receives a persisted cook once its comparison session has been saved.
/// Private rank/history stay outside the reusable exported card.
struct CookingRankingResultView: View {
    let attempt: CookingAttempt
    var event: RankingCompletionSnapshot? = nil
    let onClose: () -> Void
    #if DEBUG
    /// Isolated review can exercise a recoverable renderer failure without
    /// removing the canonical asset or changing the approved renderer.
    var previewRenderer: ((ShareCardModel, URL?) throws -> RenderedDishShareCard)? = nil
    #endif
    @Environment(\.sgReduceMotion) private var reduceMotion
    @Environment(\.cookingMediaRoot) private var mediaRoot
    @Environment(\.socialPublication) private var publication
    @Environment(\.scoreMilestoneScope) private var milestoneScope
    @State private var card: RenderedDishShareCard?
    @State private var previewError: String?
    @State private var appeared = false
    @State private var fileRevision = 0
    @State private var milestone = false
    @State private var showingMilestone = false
    private struct PreviewRequest: Equatable {
        let model: ShareCardModel
        let fileRevision: Int
    }

    private var model: ShareCardModel { .make(for: attempt, event: event) }
    private var scores: ScoreUnlockState { ScoreUnlockPolicy.state(for: attempt) }
    private var rank: Int? {
        attempt.rankedItem?.list?.orderedItems.firstIndex { $0.id == attempt.rankedItemID }.map { $0 + 1 }
    }
    private var isRerank: Bool { event?.position(of: attempt.rankedItemID) != nil }
    private var movement: Int? {
        guard let previous = event?.position(of: attempt.rankedItemID), let rank,
              previous != rank else { return nil }
        return previous - rank
    }

    /// The first score unlock follows this cook's own result (UI defect queue G): the result shows the
    /// newly unlocked score and rank first, and Continue opens the milestone. Claiming is unchanged.
    private var milestonePending: Bool { milestone && scores.isUnlocked && attempt.rankedItem?.list != nil }
    var body: some View {
        if showingMilestone, milestonePending, let list = attempt.rankedItem?.list {
            ScoreUnlockMilestoneView(list: list, onClose: onClose)
                .safeAreaInset(edge: .top) { SocialPublicationStatus(itemID: attempt.rankedItemID, compact: true) }
        } else {
        ScrollView {
            VStack(spacing: SGTheme.Space.large) {
                VStack(spacing: SGTheme.Space.xSmall) {
                    Image(systemName: "checkmark.circle").font(.title2).foregroundStyle(SGTheme.ColorToken.accent)
                        .accessibilityHidden(true)
                    SGEyebrow(text: rank == 1 ? "Signature Dish" : "Saved in your Grub Rank")
                    // A re-rank (the cook was already in this Grub Rank) reports an update, not a new ranking.
                    Text(isRerank ? "Re-ranked" : "Your dish is ranked!").font(SGTheme.TypeRole.hero)
                        .accessibilityIdentifier("result-headline")
                    Text(scores.isUnlocked ? "Here’s how it did." : scores.completionText)
                        .font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                }.multilineTextAlignment(.center)
                VStack(spacing: SGTheme.Space.small) {
                    Text(model.title).font(SGTheme.TypeRole.title)
                        .multilineTextAlignment(.center).accessibilityIdentifier("result-dish-title")
                    if let version = model.versionSubtitle {
                        Text(version).font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).accessibilityIdentifier("result-version")
                    }
                    if let achievement = model.achievement {
                        Label(achievement.title, systemImage: achievement.symbol)
                            .font(SGTheme.TypeRole.headline).foregroundStyle(SGTheme.ColorToken.accent)
                            .multilineTextAlignment(.center).accessibilityIdentifier("result-achievement")
                    }
                    // Accessible score text complements the raster preview.
                    SGScore(text: model.scoreText, role: .outOfTen, identifier: "result-score")
                    if let rank {
                        Text("#\(rank) overall").font(SGTheme.TypeRole.headline)
                            .accessibilityIdentifier("result-rank")
                    }
                    if let movement {
                        Label("\(movement > 0 ? "Up" : "Down") \(abs(movement)) \(abs(movement) == 1 ? "spot" : "spots")",
                              systemImage: movement > 0 ? "arrow.up" : "arrow.down")
                            .font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                            .accessibilityIdentifier("result-movement")
                    }
                    Text("Your overall position and movement stay in the app.")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).accessibilityIdentifier("result-rank-privacy")
                }.frame(maxWidth: .infinity).sgCard()
                if model.scoreText != nil {
                    VStack(spacing: SGTheme.Space.small) {
                        Text("Your share card").font(SGTheme.TypeRole.headline)
                        if let card, card.model == model {
                            ShareCardPreview(card: card, label: [model.title, model.versionSubtitle,
                                model.scoreText.map { "\($0) out of 10" }, model.achievement?.title]
                                .compactMap { $0 }.joined(separator: ", "), identifier: "ranking-share-preview")
                        } else if let previewError {
                            SharePreviewFailure(message: previewError) { fileRevision += 1 }
                        } else { ProgressView("Preparing your card") }
                    }
                }
                if scores.isUnlocked, model.achievement == .newNumberOne {
                    Text("Your Signature Dishes have a new leader. Share your updated Top 3 below.")
                        .font(SGTheme.TypeRole.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: SGTheme.Size.sharingContentMaximum).padding(SGTheme.Space.large).frame(maxWidth: .infinity)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 8)
        }
        .sensoryFeedback(.success, trigger: appeared)
        .accessibilityIdentifier("ranking-result")
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: SGTheme.Space.small) {
                SocialPublicationStatus(itemID: attempt.rankedItemID, compact: true)
                if publication?.status(attempt.rankedItemID) == nil { SocialShareAction(attempt: attempt) }
                DishShareAction(model: model, prominent: true, identifier: "result-share-dish", currentModel: { self.model })
                if scores.isUnlocked, model.achievement == .newNumberOne {
                    TopThreeShareAction(list: attempt.rankedItem?.list, title: "Share Updated Top 3", identifier: "result-share-updated-top-three")
                }
                Button {
                    if milestonePending { withAnimation(reduceMotion ? nil : SGTheme.Motion.standard) { showingMilestone = true } }
                    else { onClose() }
                } label: { Text(milestonePending ? "Continue" : "Done").frame(maxWidth: .infinity) }
                    .buttonStyle(SGButtonStyle()).accessibilityIdentifier("ranking-result-close")
            }
            .frame(maxWidth: SGTheme.Size.sharingContentMaximum).padding(SGTheme.Space.medium).frame(maxWidth: .infinity)
            .background(SGTheme.ColorToken.background)
        }
        .background(SGTheme.ColorToken.background)
        .task(id: PreviewRequest(model: model, fileRevision: fileRevision)) {
            card = nil; previewError = nil
            if model.scoreText != nil {
                do { card = try renderPreview() }
                catch { previewError = error.localizedDescription }
            }
            if let list = attempt.rankedItem?.list, TopThreeShareCardModel.make(in: list) != nil {
                // Claimed once: a later preview refresh must not withdraw a pending milestone.
                if !milestone { milestone = ScoreUnlockMilestones.claim(scope: milestoneScope,
                    previous: event?.eligibleRankedEntryCount, current: scores) }
            }
            withAnimation(reduceMotion ? nil : SGTheme.Motion.standard) { appeared = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .cookingPhotoFilesRestored)) { notification in
            if notification.object as? URL == mediaRoot,
               notification.userInfo?["mediaID"] as? UUID == model.photo?.id { fileRevision += 1 }
        }
        }
    }

    private func renderPreview() throws -> RenderedDishShareCard {
        #if DEBUG
        if let previewRenderer { return try previewRenderer(model, mediaRoot) }
        #endif
        return try ShareCardRenderer.render(model: model, mediaRoot: mediaRoot)
    }

}
