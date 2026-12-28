#if DEBUG
import Foundation
import SwiftData
import Testing
@testable import StayGrubby

@MainActor struct SharedCookingTests {
    @Test func prefillCopiesOnlySafeAttribution() throws {
        let bytes = Data(#"{"title":"Soup inspired by a friend","course":"soup","cuisine":{"id":"french","label":"French"},"source":{"type":"cookbook","name":"A cookbook","author":"Recipe Author","recipe":"Soup","page":"42"},"notes":"private","score":"9.9","allergens":["milk"],"photoPath":"private/object.jpg"}"#.utf8)
        let metadata = try JSONDecoder().decode(SharedCookingMetadata.self, from: bytes), draft = metadata.draft()
        #expect(draft.dishName == "Soup inspired by a friend" && draft.category == .soup)
        #expect(draft.cuisine?.id == "french" && draft.source?.cookbookAuthors == "Recipe Author")
        #expect(draft.notes.isEmpty && draft.contains.isEmpty && draft.dietary.isEmpty && draft.allergy.isEmpty && !draft.hasPhoto)
    }
    /// Rank It from a tag: everything the tagger shared is filled in, the cook as made wins over the Recipe as
    /// written, and Private Notes stay empty even if a server ever sent some.
    @Test func tagClaimFillsEverythingExceptPrivateNotes() throws {
        let bytes = Data(#"{"id":"10000000-0000-0000-0000-000000000001","itemID":"10000000-0000-0000-0000-000000000002","kind":"together","completed":false,"metadata":{"title":"Soup"},"postID":"10000000-0000-0000-0000-000000000003","recipeID":"10000000-0000-0000-0000-000000000004","recipeSnapshot":{"title":"Lemon Soup","ingredients":[],"steps":[],"dietary":["vegan"],"allergens":{"contains":["wheat"],"possible":[],"reviewIngredients":[]}},"details":{"title":"Lemon soup","course":"soup","cuisine":{"id":"french","label":"French"},"cookName":"Extra lemon","description":"So good","cookedAt":1234,"dietary":["vegetarian"],"contains":["milk"],"tags":["Weeknight"],"source":{"type":"friendFamily","friendName":"Nonna","friendNote":"SECRET"},"privateNotes":"SECRET","notes":"SECRET"}}"#.utf8)
        let claim = try JSONDecoder().decode(SocialCookingClaim.self, from: bytes), draft = claim.draft()
        #expect(draft.dishName == "Lemon soup" && draft.category == .soup && draft.cuisine?.id == "french" && draft.versionTitle == "Extra lemon")
        #expect(draft.publicDescription == "So good" && draft.cookedAt == Date(timeIntervalSinceReferenceDate: 1234) && draft.customTags == ["Weeknight"])
        #expect(draft.dietary == [.vegetarian] && draft.contains == [.milk] && !draft.prefilledFromRecipe)
        #expect(draft.source?.type == .friendFamily && draft.source?.friendName == "Nonna" && draft.source?.friendNote == "")
        #expect(draft.privateNotes.isEmpty && draft.notes.isEmpty && claim.recipeID != nil && claim.postID != nil)
    }
    @Test func recipeCopyKeepsTheCreatorsCreditAndNotTheirPhoto() {
        var recipe = RecipeContent(title: "Soup"); recipe.photoID = UUID()
        let copy = TaggedPrefill.copy(of: recipe, creatorName: "Friendly Cook")
        #expect(copy.originalCreator == "Friendly Cook" && copy.photoID == nil && copy.title == "Soup")
        recipe.originalCreator = "First Cook"
        #expect(TaggedPrefill.copy(of: recipe, creatorName: "Friendly Cook").originalCreator == "First Cook")
    }
    @Test func onlyTagsThatCanStillBeRankedOfferRankIt() throws {
        let actor = SocialPerson(id: UUID(), displayName: "Friend", username: "friend", relationship: .friends), target = UUID()
        var notice = SocialNotification(id: UUID(), kind: "invited", actor: actor, targetID: target, postID: nil, createdAt: 1, read: false, title: "Soup", canRank: true)
        #expect(notice.rankable == .cook(eventID: target) && notice.message == "tagged you in Soup")
        notice.canRank = false; #expect(notice.rankable == nil)
        var recipe = SocialNotification(id: UUID(), kind: "recipe_shared", actor: actor, targetID: target, postID: nil, createdAt: 1, read: false, title: "Soup", canRank: true, tagged: true)
        #expect(recipe.rankable == .recipe(id: target, reservation: recipe.id) && recipe.message == "tagged you in the Recipe Soup")
        recipe.tagged = nil; #expect(recipe.rankable == nil && recipe.message == "sent you the Recipe Soup")
        // An older server sends none of the new keys.
        let legacy = Data(#"{"id":"10000000-0000-0000-0000-000000000001","kind":"invited","actor":{"id":"10000000-0000-0000-0000-000000000002","displayName":"Friend","username":"friend","relationship":"friends"},"targetID":"10000000-0000-0000-0000-000000000003","postID":null,"createdAt":1,"read":false}"#.utf8)
        let old = try JSONDecoder().decode(SocialNotification.self, from: legacy)
        #expect(old.rankable == nil && old.message == "tagged you in a shared cook")
    }
    /// Tickets name the food and show its photo (owner request, December 28, 2026).
    @Test func ticketsNameTheFoodTheyAreAbout() throws {
        let json = #"{"id":"10000000-0000-0000-0000-000000000001","kind":"like","actor":{"id":"10000000-0000-0000-0000-000000000002","displayName":"Friend","username":"friend","relationship":"friends"},"targetID":"10000000-0000-0000-0000-000000000003","postID":"10000000-0000-0000-0000-000000000003","createdAt":1,"read":false,"title":"Short Rib","photoPath":"a/b.jpg"}"#
        var notice = try JSONDecoder().decode(SocialNotification.self, from: Data(json.utf8))
        #expect(notice.message == "gave your Short Rib Hands 🙌" && notice.photoPath == "a/b.jpg" && notice.symbol == nil)
        notice.title = " "; #expect(notice.message == "gave your cooking Hands 🙌")
        for kind in ["request", "accepted", "invited", "joined", "recreated", "comment", "recipe_shared", "post_shared"] {
            let other = SocialNotification(id: UUID(), kind: kind, actor: notice.actor, targetID: UUID(), postID: nil, createdAt: 1, read: false, title: "Short Rib")
            #expect(other.symbol != nil)
            #expect(["request", "accepted"].contains(kind) != other.message.contains("Short Rib"))
        }
    }
    @Test func journalIsOwnerBoundDurableAndExcludedFromBackup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID(), item = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let intent = CookingSocialIntent(id: item, eventID: item, participants: [UUID()], originID: UUID())
        try CookingSocialJournal(version: 1, accountID: owner, intents: [intent]).save(root: root)
        #expect(try CookingSocialJournal.load(root: root, accountID: owner).intents == [intent])
        #expect(try CookingSocialJournal.url(root).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(throws: SyncFoundationError.self) { try CookingSocialJournal.load(root: root, accountID: UUID()) }
    }
    @Test func noInviteUntilPrivateSaveAndRetryNeverDuplicatesPrivateCooking() async throws {
        let container = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext, list = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID(), peer = UUID(), item = UUID(), origin = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        var offline = true, events = Set<UUID>(), completed = Set<UUID>()
        let request: SocialRequest = { endpoint, action, payload in
            #expect(endpoint == "social_cooking")
            if offline { throw URLError(.notConnectedToInternet) }
            if action == "complete", let id = payload.originID { completed.insert(id) }
            if action == "create", let id = payload.eventID { events.insert(id); #expect(payload.participantIDs == [peer] && payload.confirmed == true) }
            return Data("{}".utf8)
        }
        let worker = SharedCookingCoordinator(); worker.connect(context: context, root: root, owner: owner, request: request, sync: nil)
        try worker.record(itemID: item, participants: [peer], originID: origin)
        await worker.retryNow(); #expect(events.isEmpty && completed.isEmpty && list.items.isEmpty)
        var draft = CookingDraft(); draft.dishName = "My own shared soup"
        let session = RankingEngine(itemID: item, orderedIDs: [], reaction: .fine)
        let cook = try CookingStore.create(draft: draft, session: session, context: context)
        let before = try CookingGraphExport.snapshot(context: context)
        await worker.retryNow(); #expect(worker.failed && events.isEmpty)
        #expect(try CookingGraphExport.snapshot(context: context) == before)
        worker.disconnect(); offline = false
        worker.connect(context: context, root: root, owner: owner, request: request, sync: nil)
        await worker.retryNow(); await worker.retryNow()
        #expect(events == [item] && completed == [origin] && worker.intents.isEmpty)
        #expect(try CookingGraphExport.snapshot(context: context) == before)
        #expect(cook.rankedItemID == item && list.items.count == 1 && list.comparisons.isEmpty)
        worker.disconnect()
    }
    @Test func switchingAccountDiscardsLateOriginReplyBeforeInvitation() async throws {
        let container = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext, list = try CookingStore.prepare(context: context)
        var draft = CookingDraft(); draft.dishName = "Owner cook"
        let item = UUID(), session = RankingEngine(itemID: item, orderedIDs: list.orderedItems.map(\.id), reaction: .fine)
        _ = try CookingStore.create(draft: draft, session: session, context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let worker = SharedCookingCoordinator(); var creates = 0
        worker.connect(context: context, root: root, owner: UUID(), request: { _, action, _ in
            if action == "complete" { worker.disconnect() } else { creates += 1 }
            return Data("{}".utf8)
        }, sync: nil)
        try worker.record(itemID: item, participants: [UUID()], originID: UUID()); await worker.retryNow()
        #expect(creates == 0 && worker.intents.isEmpty)
    }
    @Test func notificationUsesSafeCanonicalDestination() throws {
        let notice = SocialNotification(id: UUID(), kind: "comment", actor: .init(id: UUID(), displayName: "Friend", username: "friend", relationship: .friends), targetID: UUID(), postID: UUID(), createdAt: 100, read: false)
        let decoded = try JSONDecoder().decode(SocialNotification.self, from: JSONEncoder().encode(notice))
        #expect(decoded == notice && decoded.message == "commented on your cooking")
        let json = String(decoding: try JSONEncoder().encode(notice), as: UTF8.self)
        #expect(!json.contains("score") && !json.contains("notes") && !json.contains("photoPath"))
    }
    @Test func sourceAndJoinedCookUseIndependentRankingEvidence() throws {
        let a = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let b = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let source = try CookingStore.prepare(context: a.mainContext), recipient = try CookingStore.prepare(context: b.mainContext)
        func cook(_ name: String, list: RankingList, context: ModelContext) throws -> CookingAttempt {
            var draft = CookingDraft(); draft.dishName = name
            var session = RankingEngine(itemID: UUID(), orderedIDs: list.orderedItems.map(\.id), reaction: .fine)
            while session.nextOpponent != nil { session.answer(.newItem) }
            return try CookingStore.create(draft: draft, session: session, context: context)
        }
        let original = try cook("Original cooking", list: source, context: a.mainContext)
        _ = try cook("Original second cook", list: source, context: a.mainContext)
        let before = try CookingGraphExport.snapshot(context: a.mainContext)
        _ = try cook("Recipient baseline", list: recipient, context: b.mainContext)
        let joined = try cook(original.dish!.name, list: recipient, context: b.mainContext)
        #expect(original.id != joined.id && original.rankedItemID != joined.rankedItemID)
        #expect(!recipient.comparisons.isEmpty && !source.comparisons.isEmpty)
        #expect(Set(source.comparisons.map(\.id)).isDisjoint(with: Set(recipient.comparisons.map(\.id))))
        #expect(try CookingGraphExport.snapshot(context: a.mainContext) == before)
        #expect(!ScoreUnlockPolicy.state(for: joined).isUnlocked)
    }
    @Test func resumingUnsavedOriginHonorsNewPrivateAndParticipantChoices() async throws {
        let container = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext, list = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID(), item = UUID(), origin = UUID(), peer = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let review = SocialReview(), publication = SocialPublicationCoordinator(), shared = SharedCookingCoordinator()
        let request: SocialRequest = { endpoint, action, payload in
            if endpoint == "social_cooking" { return Data("{}".utf8) }
            return try await review.request(endpoint, action, payload)
        }
        publication.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        shared.connect(context: context, root: root, owner: owner, request: request, sync: nil)
        publication.record(itemID: item, includePhoto: true)
        try shared.record(itemID: item, participants: [peer], originID: origin)
        await publication.retryNow(); await shared.retryNow()
        // No private save occurred; reopen the same origin and turn both sharing choices OFF.
        try publication.cancelUnsavedCreation(item)
        try shared.record(itemID: item, participants: [], originID: origin)
        #expect(shared.intents.first?.participants.isEmpty == true)
        var draft = CookingDraft(); draft.dishName = "Resumed privately"
        _ = try CookingStore.create(draft: draft, session: RankingEngine(itemID: item, orderedIDs: list.orderedItems.map(\.id), reaction: .fine), context: context)
        await publication.retryNow(); await shared.retryNow()
        #expect(review.posts.isEmpty && publication.intents.isEmpty && shared.intents.isEmpty)
        publication.disconnect(); shared.disconnect()
    }
    @Test func offlineInvitationCancellationSurvivesRelaunchWithoutSendingInvites() async throws {
        let container = try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let context = container.mainContext, list = try CookingStore.prepare(context: context), item = UUID()
        var draft = CookingDraft(); draft.dishName = "Saved privately"
        _ = try CookingStore.create(draft: draft, session: RankingEngine(itemID: item, orderedIDs: list.orderedItems.map(\.id), reaction: .fine), context: context)
        let before = try CookingGraphExport.snapshot(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        var offline = true, creates = 0, cancels = 0
        let request: SocialRequest = { _, action, _ in
            if offline { throw URLError(.notConnectedToInternet) }
            if action == "create" { creates += 1 }; if action == "cancel" { cancels += 1 }
            return Data("{}".utf8)
        }
        let worker = SharedCookingCoordinator(); worker.connect(context: context, root: root, owner: owner, request: request, sync: nil)
        try worker.record(itemID: item, participants: [UUID()], originID: nil)
        await worker.retryNow(); await worker.cancelInvitations(item); await worker.retryNow()
        #expect(worker.intents.first?.cancelRequested == true)
        worker.disconnect(); offline = false
        worker.connect(context: context, root: root, owner: owner, request: request, sync: nil)
        await worker.retryNow()
        #expect(creates == 0 && cancels == 1 && worker.intents.isEmpty)
        #expect(try CookingGraphExport.snapshot(context: context) == before)
        worker.disconnect()
    }
}
#endif
