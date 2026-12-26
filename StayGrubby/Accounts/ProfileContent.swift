import SwiftUI

/// My Kitchen's cooking sections: the shared Kitchen pieces (`KitchenPage.swift`) filled from the local library.
/// `SharedKitchenContent` fills the same pieces for everyone else.
struct ProfileCookingContent: View {
    let snapshot: ProfileSnapshot
    let ranking: RankingList?
    @Environment(\.openGrubRank) private var openGrubRank
    @Environment(\.socialRequest) private var request
    @State private var sousRemakes: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.large) {
            topFoods
            cookingSnapshot
            if let collections = snapshot.collections { KitchenCollectionsSection(summaries: collections, scores: snapshot.scores) }
            KitchenRecentCooks(foods: snapshot.recentCooks.map { KitchenFood($0) })
        }
    }

    /// Compact Kitchen statistics (Connected UI, November 16, 2026). Both open Grub Rank, which always lists
    /// every ranked cook (Nov 18, 2026). Counts are verified local data, never cloud estimates.
    private var cookingSnapshot: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            HStack(alignment: .top, spacing: SGTheme.Space.small) {
                KitchenStatistic(count: snapshot.dishCount, title: "Dishes Ranked", identifier: "profile-dish-count", hint: "Opens Grub Rank") { openGrubRank(.dishes) }
                KitchenStatistic(count: snapshot.rankedEntryCount, title: "Cooks Ranked", identifier: "profile-entry-count", hint: "Opens Grub Rank") { openGrubRank(.cooks) }
                // Third tile only when Sous Chefs have remade your cooking (hidden at zero).
                if let sousRemakes, sousRemakes > 0 {
                    KitchenStatistic(count: sousRemakes, title: sousRemakes == 1 ? "Sous Remake" : "Sous Remakes", identifier: "sous-remakes",
                                     hint: "Times Sous Chefs cooked their own version of your Dishes and Recipes")
                }
            }
            .task { sousRemakes = await SousRemakeCount.load(.mine, request: request) }
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in
                SousRemakeCache.clear(); Task { sousRemakes = await SousRemakeCount.load(.mine, request: request) }
            }
            if let last = snapshot.lastCookedAt {
                Text("Last cooked \(last.formatted(date: .abbreviated, time: .omitted))")
                    .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).accessibilityIdentifier("profile-last-cooked")
            }
        }.padding(.vertical, SGTheme.Space.xSmall)
    }

    private var topFoods: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.medium) {
            SGSectionHeader(title: "Signature Dishes") {
                TopThreeShareAction(list: ranking, title: "Share Signature Dishes", compact: true, compactLabel: "Share")
            }
            if !snapshot.topFoods.isEmpty {
                KitchenSignatureRow(foods: snapshot.topFoods.map { KitchenFood($0) })
                if snapshot.topFoods.count < 3 {
                    Text("Keep cooking to find your Signature Dishes.")
                        .font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                        .accessibilityIdentifier("profile-building-top-three")
                }
            } else {
                Text("Add your first dish in Grub Rank.")
                    .font(SGTheme.TypeRole.body).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).sgCard().accessibilityIdentifier("profile-empty")
            }
            if !snapshot.scores.isUnlocked { ScoreUnlockProgressBanner(state: snapshot.scores) }
        }
    }
}
