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
    @Test func sousRemakeCountDecodesServerShape() throws {
        let value = try JSONDecoder().decode(SousRemakeCount.self, from: Data(#"{"remakes":28,"cooks":11}"#.utf8))
        #expect(value == SousRemakeCount(remakes: 28, cooks: 11))
    }
    @Test func handsCountReadsNaturally() {
        #expect(SocialHands.count(1) == "1 Hand" && SocialHands.count(0) == "0 Hands" && SocialHands.count(4) == "4 Hands")
    }
}
