import Foundation
import Supabase
import Testing
@testable import StayGrubby

/// Another person's Kitchen (December 25, 2026): the `api.kitchen` wire shape and what a shared cook may show.
@MainActor struct SharedKitchenTests {
    private func post(score: String?, rank: Int? = nil, of total: Int? = nil) -> SocialPost {
        SocialPost(id: UUID(), author: .init(id: UUID(), displayName: "Jack", username: "jack", relationship: .friends), title: "Ground Beef over Rice",
                   versionTitle: nil, scoreText: score, achievement: nil, createdAt: 1_797_500_000, photoPath: nil, published: true, isAuthor: false,
                   moderationState: "active", rankAtSharing: rank, rankedCountAtSharing: total)
    }

    @Test func loadsTheSummaryForThatPerson() async throws {
        let person = UUID(), shared = SharedKitchen(sousChefCount: 11, dishCount: 1, cookCount: 2, signature: [], recent: [post(score: nil)])
        var asked: (String, String, UUID?)?
        let kitchen = try await SharedKitchen.load(person) { endpoint, action, payload in
            asked = (endpoint, action, payload.peerID); return try JSONEncoder().encode(shared)
        }
        #expect(asked?.0 == "kitchen" && asked?.1 == "summary" && asked?.2 == person)
        #expect(kitchen.sousChefCount == 11 && kitchen.dishCount == 1 && kitchen.cookCount == 2 && kitchen.recent.count == 1)
    }

    @Test func theSousRemakesTotalIsOptional() throws {
        func count(_ extra: String) throws -> Int? {
            try JSONDecoder().decode(SharedKitchen.self, from: Data(#"{"sousChefCount":1,"dishCount":0,"cookCount":0,"signature":[],"recent":[]\#(extra)}"#.utf8)).sousRemakeCount
        }
        #expect(try count(#","sousRemakeCount":28"#) == 28)
        #expect(try count("") == nil)
    }

    @Test func aSousChefsPageMarksYourOwnRow() throws {
        let me = UUID(uuidString: "10000000-0000-0000-0000-000000000099")!
        let json = #"{"people":[{"id":"10000000-0000-0000-0000-000000000099","displayName":"Guy","username":"guy","avatarPath":null,"relationship":"none"}],"selfID":"10000000-0000-0000-0000-000000000099","nextCursor":null}"#
        let page = try JSONDecoder().decode(SharedSousChefsPage.self, from: Data(json.utf8))
        #expect(page.selfID == me && page.people.first?.id == me && page.nextCursor == nil)
    }

    @Test func aCookSharedWithoutAScoreShowsNeitherAScoreNorALock() {
        let food = KitchenFood(post(score: nil), rank: nil)
        #expect(food.scoreText == nil && !food.showsLock && food.rank == nil)
        #expect(food.accessibilityLabel == "Ground Beef over Rice")
        #expect(KitchenFood(post(score: "8.6"), rank: 1).accessibilityLabel == "Rank 1, Ground Beef over Rice, score 8.6")
    }

    @Test func onlyARefusalReadsAsAClosedKitchen() {
        #expect(SharedKitchen.isClosed(PostgrestError(code: "42501", message: "Kitchen unavailable")))
        #expect(!SharedKitchen.isClosed(PostgrestError(code: "PGRST202", message: "missing")))
        #expect(!SharedKitchen.isClosed(URLError(.notConnectedToInternet)))
    }
}
