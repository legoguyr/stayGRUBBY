import Foundation
import Testing
@testable import StayGrubby

/// Feature flags default off; only server-enabled keys turn on.
@MainActor struct FeatureFlagTests {
    @Test func flagsAreOffUnlessTheServerEnablesThem() async {
        #expect(!FeatureFlags.off.isOn(.dishAggregateScores))
        let on = await FeatureFlagService.load { Data(#"{"enabled":["dish_aggregate_scores","unknown_future"]}"#.utf8) }
        #expect(on.isOn(.dishAggregateScores))
        let failing = await FeatureFlagService.load { throw URLError(.notConnectedToInternet) }
        #expect(failing == .off)
        let malformed = await FeatureFlagService.load { Data("{}".utf8) }
        #expect(malformed == .off)
    }
    /// Grub Folders are hidden in the app (owner, December 16, 2026) even while the server keeps the flag on.
    @Test func hiddenFlagsStayOffWhenTheServerEnablesThem() {
        #expect(FeatureFlag.hiddenInApp.contains(.dishCollections))
        let server = FeatureFlags(enabled: ["dish_collections", "recipe_recovery"])
        #expect(!server.isOn(.dishCollections))
        #expect(server.isOn(.recipeRecovery))
    }
}
