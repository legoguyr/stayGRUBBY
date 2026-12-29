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
        #expect(credit(SocialProvenance(kind: "recreated", creator: creator)) == "Inspired by @avery")
        #expect(credit(SocialProvenance(kind: "together", people: [creator])) == "")
        #expect(credit(SocialProvenance(kind: "recreated", creator: creator, people: [creator])) == "Inspired by @avery", "Tags never replace the credit")
        #expect(credit(nil) == "")
    }
    private func credit(_ value: SocialProvenance?) -> String { SocialPostPresentation.remakeCredits(value).map(\.text).joined(separator: " · ") }
    /// Up to three tagged people are named; past three it is one name and a count (owner, December 28, 2026).
    @Test func taggedPeopleReadUnderTheCreator() {
        let people = ["Alex", "Sam", "Jo", "Max", "Kim"].map { SocialPerson(id: UUID(), displayName: $0, username: $0.lowercased(), relationship: .friends) }
        let line = { (count: Int) in String(SocialPostPresentation.taggedLine(Array(people.prefix(count))).characters) }
        #expect(line(1) == "with Alex")
        #expect(line(2) == "with Alex and Sam")
        #expect(line(3) == "with Alex, Sam and Jo")
        #expect(line(4) == "with Alex and 3 other Sous Chefs")
        #expect(line(5) == "with Alex and 4 other Sous Chefs")
    }
    @Test func remakeCreditNamesTheLastPersonAndTheFirstCreator() throws {
        let sam = SocialPerson(id: UUID(), displayName: "Sam", username: "sam", relationship: .friends)
        let guy = SocialPerson(id: UUID(), displayName: "Guy", username: "guy", relationship: .friends)
        #expect(credit(SocialProvenance(kind: "recreated", creator: sam, original: guy)) == "Inspired by @sam · Original by @guy")
        #expect(credit(SocialProvenance(kind: "recreated", creator: guy, original: guy)) == "Inspired by @guy")
        #expect(credit(SocialProvenance(kind: "recreated", original: guy)) == "Original by @guy")
        #expect(credit(SocialProvenance(kind: "recreated")) == "")
        let older = try JSONDecoder().decode(SocialProvenance.self, from: Data(#"{"kind":"recreated"}"#.utf8))
        #expect(older.original == nil && older.creator == nil)
    }
    /// Each credit opens its own post; an older server names no post, so the Kitchen opens instead.
    @Test func remakeCreditsCarryTheirPosts() throws {
        let post = UUID(), person = UUID()
        let json = { (extra: String) in Data(#"{"kind":"recreated","creator":{"id":"\#(person)","displayName":"Sam","username":"sam","relationship":"friends"\#(extra)}}"#.utf8) }
        let linked = try JSONDecoder().decode(SocialProvenance.self, from: json(#","postID":"\#(post)""#))
        #expect(SocialPostPresentation.remakeCredits(linked).map(\.postID) == [post])
        let older = try JSONDecoder().decode(SocialProvenance.self, from: json(""))
        #expect(SocialPostPresentation.remakeCredits(older).map(\.postID) == [nil])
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
