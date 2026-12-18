import Foundation
import SwiftData
import Testing
@testable import StayGrubby

@MainActor struct RecipePhotoLinkTests {
    @Test func exactVersionAndOwnedPhotoHaveIndependentDeterministicIdentity() throws {
        let f = try CookingReRankingWorkflowTests().fixture(2)
        defer { withExtendedLifetime(f) {} }
        let first = f.cooks[0], second = f.cooks[1], dish = try #require(first.dish)
        second.dish = dish
        func media(_ cook: CookingAttempt) -> CookingMedia {
            let id = UUID(); let m = CookingMedia(id: id, displayFilename: id.uuidString+".jpg", thumbnailFilename: id.uuidString+"-thumb.jpg", pixelWidth: 10, pixelHeight: 10)
            f.context.insert(m); m.attempt = cook; cook.media.append(m); return m
        }
        let firstImage = media(first), secondImage = media(second), ownedPhoto = UUID()
        try f.context.save()
        let before = try CookingGraphExport.snapshot(context: f.context)
        #expect(RecipePhotoPolicy.fallbackCook(ownedPhoto: ownedPhoto, cook: first, dish: dish, exactLink: true) == nil)
        #expect(RecipePhotoPolicy.fallbackCook(ownedPhoto: nil, cook: first, dish: dish, exactLink: true)?.primaryImage?.id == firstImage.id)
        #expect(RecipePhotoPolicy.fallbackCook(ownedPhoto: nil, cook: second, dish: dish, exactLink: true)?.primaryImage?.id == secondImage.id)
        // An exact link whose cook is gone falls back to the viewer's own Dish photo, never an empty frame.
        #expect(RecipePhotoPolicy.fallbackCook(ownedPhoto: nil, cook: nil, dish: dish, exactLink: true)?.id == dish.cookbookRepresentativeCook?.id)
        #expect(RecipePhotoPolicy.fallbackCook(ownedPhoto: nil, cook: nil, dish: nil, exactLink: true) == nil)
        #expect(RecipePhotoPolicy.fallbackCook(ownedPhoto: nil, cook: nil, dish: dish, exactLink: false)?.id == dish.cookbookRepresentativeCook?.id)
        #expect(try CookingGraphExport.snapshot(context: f.context) == before)
        // Replacing a Recipe photo changes no cook-owned identity/media.
        #expect(RecipePhotoPolicy.fallbackCook(ownedPhoto: UUID(), cook: second, dish: dish, exactLink: true) == nil)
        #expect(first.primaryImage?.id == firstImage.id && second.primaryImage?.id == secondImage.id)
    }

    /// Grub Rank → Recipes rows (December 17, 2026) show the Dish's best-ranked cook's score: the first of the
    /// Dish's cooks in the list's frozen order. Display only; nothing is re-ranked or written.
    @Test func recipeRowScoreUsesTheDishsBestRankedCook() throws {
        let f = try CookingReRankingWorkflowTests().fixture(3)
        defer { withExtendedLifetime(f) {} }
        let dish = try #require(f.cooks[0].dish)
        f.cooks[2].dish = dish
        try f.context.save()
        let before = try CookingGraphExport.snapshot(context: f.context)
        let ordered = f.list.orderedItems.map(\.id)
        let mine = Set([f.cooks[0].rankedItemID, f.cooks[2].rankedItemID])
        #expect(dish.cookbookBestRankedItem?.id == ordered.first { mine.contains($0) })
        let other = try #require(f.cooks[1].dish)
        #expect(other.cookbookBestRankedItem?.id == f.cooks[1].rankedItemID)
        #expect(try CookingGraphExport.snapshot(context: f.context) == before)
    }
}
