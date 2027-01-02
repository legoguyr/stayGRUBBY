import Foundation
import Testing
@testable import StayGrubby

@MainActor struct CreateHostTests {
    @Test func freshLaunchOpensThePass() {
        #expect(StayGrubbyTab.launch == .feed)
        #expect(!DebugReviewConfiguration(arguments: ["--start-grub-rank"]).startsOnGrubRank, "Only an isolated review store can start elsewhere")
        #expect(DebugReviewConfiguration(arguments: ["--ui-test-store", UUID().uuidString, "--start-grub-rank"]).startsOnGrubRank)
    }
    @Test func plusOffersOnlyWhatTheKitchenCanDo() {
        #expect(CreateStep.offered(rankedDishCount: 0).map(\.title) == ["New Dish", "New Recipe", "Build a Dish"])
        #expect(CreateStep.offered(rankedDishCount: 1).map(\.title) == ["New Dish", "New Cook", "New Recipe", "Build a Dish"])
        #expect(CreateStep.offered(rankedDishCount: 2).map(\.title) == ["New Dish", "New Cook", "New Recipe", "Build a Dish", "Combine Dishes"])
    }
}
