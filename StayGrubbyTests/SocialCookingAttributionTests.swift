import Foundation
import Testing
@testable import StayGrubby

/// Make My Version credit and Sous Remakes wording (owner, November 28, 2026).
@MainActor struct SocialCookingAttributionTests {
    @Test func sousRemakesReadConcisely() {
        #expect(SousRemakesLabel.text(1) == "1 Sous Remake")
        #expect(SousRemakesLabel.text(28) == "28 Sous Remakes")
    }
    @Test func remakeCreditUsesTheCreatorsHandle() {
        let creator = SocialPerson(id: UUID(), displayName: "Avery Chen", username: "avery", relationship: .friends)
        #expect(SocialPostPresentation.provenance(SocialProvenance(kind: "recreated", creator: creator)) == "Inspired by @avery")
        #expect(SocialPostPresentation.provenance(SocialProvenance(kind: "together", people: [creator])) == "Cooked with Avery Chen")
    }
    @Test func remakeCreditNamesTheLastPersonAndTheFirstCreator() throws {
        let sam = SocialPerson(id: UUID(), displayName: "Sam", username: "sam", relationship: .friends)
        let guy = SocialPerson(id: UUID(), displayName: "Guy", username: "guy", relationship: .friends)
        #expect(SocialPostPresentation.provenance(SocialProvenance(kind: "recreated", creator: sam, original: guy)) == "Inspired by @sam · Original by @guy")
        #expect(SocialPostPresentation.provenance(SocialProvenance(kind: "recreated", creator: guy, original: guy)) == "Inspired by @guy")
        #expect(SocialPostPresentation.provenance(SocialProvenance(kind: "recreated", original: guy)) == "Original by @guy")
        #expect(SocialPostPresentation.provenance(SocialProvenance(kind: "recreated")) == nil)
        let older = try JSONDecoder().decode(SocialProvenance.self, from: Data(#"{"kind":"recreated"}"#.utf8))
        #expect(older.original == nil && older.creator == nil)
    }
    @Test func recipesCreditTheOriginalCreatorOnly() {
        var content = RecipeContent(title: "Soup")
        #expect(RecipeCookSnapshot(id: UUID(), creatorName: "Sam", snapshot: content, revision: 1).credit == "Sam")
        content.originalCreator = "Guy"
        #expect(RecipeCookSnapshot(id: UUID(), creatorName: "Sam", snapshot: content, revision: 1).credit == "Guy")
        let sam = SocialPerson(id: UUID(), displayName: "Sam", username: "sam", relationship: .friends)
        #expect(SharedRecipe(postID: UUID(), recipeID: UUID(), revision: 1, content: content, creator: sam, cook: sam, isAuthor: false).credit == "Guy")
    }
    @Test func sousRemakeCountDecodesServerShape() throws {
        let value = try JSONDecoder().decode(SousRemakeCount.self, from: Data(#"{"remakes":28,"cooks":11}"#.utf8))
        #expect(value == SousRemakeCount(remakes: 28, cooks: 11))
    }
    @Test func handsCountReadsNaturally() {
        #expect(SocialHands.count(1) == "1 Hand" && SocialHands.count(0) == "0 Hands" && SocialHands.count(4) == "4 Hands")
    }
}
