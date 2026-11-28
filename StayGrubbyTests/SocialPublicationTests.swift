#if DEBUG
import Foundation
import SwiftData
import Observation
import Testing
import Supabase
@testable import StayGrubby

@MainActor struct SocialPublicationTests {
    private func memory() throws -> ModelContainer {
        try ModelContainer(for: AppPersistence.schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
    }
    private func create(_ context: ModelContext, itemID: UUID = UUID()) throws -> CookingAttempt {
        let list = try CookingStore.globalRanking(context: context)
        var draft = CookingDraft(); draft.dishName = "Private soup"
        var session = RankingEngine(itemID: itemID, orderedIDs: list.orderedItems.map(\.id), reaction: .fine)
        while session.nextOpponent != nil { session.answer(.newItem) }
        return try CookingStore.create(draft: draft, session: session, context: context)
    }
    private func accept(_ context: ModelContext, owner: UUID) throws -> SyncStoreBinding {
        let binding: SyncStoreBinding
        if let existing = try SyncJournal.binding(context) { binding = existing }
        else { binding = SyncStoreBinding(accountID: owner, restorationRequired: false); context.insert(binding) }
        binding.enabled = true
        binding.acceptedSnapshotData = try CookingGraphExport.snapshot(context: context).encoded()
        binding.acceptedRevision += 1
        try context.save()
        return binding
    }

    @Test func exactCookBecomesReadyOnReceiptWhileUnrelatedWorkRemains() throws {
        let container = try memory(), context = container.mainContext, owner = UUID()
        _ = try CookingStore.prepare(context: context)
        let old = try create(context)
        let binding = try accept(context, owner: owner)
        let new = try create(context)
        #expect(CookPublicationReadiness.revision(for: new, binding: binding) == nil)
        let observation = ReceiptObservation()
        _ = withObservationTracking {
            CookPublicationReadiness.revision(for: new, binding: binding)
        } onChange: { observation.changed = true }
        _ = try accept(context, owner: owner)
        #expect(observation.changed)
        var edit = CookingDraft(attempt: old); edit.versionTitle = "Unsynced older version"
        try CookingStore.edit(old, draft: edit, context: context)
        #expect(CookPublicationReadiness.revision(for: old, binding: binding) == nil)
        #expect(CookPublicationReadiness.revision(for: new, binding: binding) == binding.acceptedRevision)
        #expect(!(try SyncJournal.pending(context)).isEmpty)
    }
    private final class ReceiptObservation: @unchecked Sendable { var changed = false }

    @Test func reconcileReturnsAutomaticWinnerAndRetryKeepsOnePost() async throws {
        let review = SocialReview(), attemptID = UUID(), autoID = UUID()
        let request: SocialRequest = { try await review.request($0, $1, $2) }
        let post = try await SocialPostPublisher.publish(attemptID: attemptID, postID: autoID, revision: 0,
                                                         includePhoto: false, photo: nil, request: request, media: nil, scoreLocked: true)
        #expect(try await SocialPostPublisher.existing(attemptID: attemptID, request: request)?.id == post.id)
        let retry = try await SocialPostPublisher.publish(attemptID: attemptID, postID: UUID(), revision: 0,
                                                          includePhoto: false, photo: nil, request: request, media: nil)
        #expect(retry.id == autoID)
        #expect(review.posts.count == 1 && retry.recipeID == nil)
    }
    @Test func overridesWinAndUnknownDefaultIsPrivate() {
        var selection = CookingSharingSelection()
        #expect(!selection.selected)
        selection.override = false
        selection.receive(.init(displayName: "Cook", username: "cook", discoverable: false, automaticallyShareNewDishes: true))
        #expect(!selection.selected)
        selection.override = true
        selection.receive(.init(displayName: "Cook", username: "cook", discoverable: false, automaticallyShareNewDishes: false))
        #expect(selection.selected)
        selection = CookingSharingSelection(); let frozen = selection.selected
        selection.receive(.init(displayName: "Cook", username: "cook", discoverable: false, automaticallyShareNewDishes: true))
        #expect(!frozen && selection.selected)
    }
    @Test func journalSurvivesRelaunchAndRejectsAnotherAccount() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID(), item = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let journal = SocialPublicationJournal(version: 1, accountID: owner, intents: [.init(id: item, postID: item, includePhoto: false, createdAt: .now)])
        try journal.save(root: root)
        #expect(try SocialPublicationJournal.url(root).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try SocialPublicationJournal.load(root: root, accountID: owner).intents == journal.intents)
        #expect(throws: SyncFoundationError.self) { try SocialPublicationJournal.load(root: root, accountID: UUID()) }
    }
    @Test func onlyPersistedNewIntentPublishesAndFailurePreservesPrivateGraph() async throws {
        let container = try memory(), context = container.mainContext
        let list = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let review = SocialReview(), worker = SocialPublicationCoordinator()
        var offline = true
        let request: SocialRequest = { endpoint, action, payload in
            if endpoint == "social_content" && action == "prepare" && offline { throw URLError(.notConnectedToInternet) }
            return try await review.request(endpoint, action, payload)
        }
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        let item = UUID(); worker.record(itemID: item, includePhoto: false)
        await worker.retryNow()
        #expect(review.posts.isEmpty && list.items.isEmpty) // Form intent is not publication.
        let cook = try create(context, itemID: item)
        _ = try accept(context, owner: owner)
        let before = try CookingGraphExport.snapshot(context: context)
        await worker.retryNow()
        #expect(worker.status(item) == .failed)
        #expect(try CookingGraphExport.snapshot(context: context) == before)
        #expect(review.posts.isEmpty)
        worker.disconnect(); offline = false
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        await worker.retryNow()
        #expect(worker.status(item) == .shared && review.posts.count == 1)
        #expect(review.posts[0].scoreText == nil)
        #expect(try CookingGraphExport.snapshot(context: context) == before)
        await worker.retryNow(); #expect(review.posts.count == 1)
        var edit = CookingDraft(attempt: cook); edit.notes = "Private edit"
        try CookingStore.edit(cook, draft: edit, context: context)
        await worker.retryNow(); #expect(review.posts.count == 1 && worker.intents.isEmpty)
        let rerank = CookingReRankingWorkflow(attempt: cook)
        try rerank.choose(.fine, context: context)
        while rerank.session?.nextOpponent != nil { rerank.answer(.newItem) }
        try rerank.finish(context: context)
        await worker.retryNow(); #expect(review.posts.count == 1 && worker.intents.isEmpty)
        worker.disconnect()
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        await worker.retryNow(); #expect(review.posts.count == 1) // Existing/restored graph is not scanned for publication.
        worker.disconnect()
    }
    @Test func delayedLockedIntentRequiresReviewAfterScoreUnlock() async throws {
        let container = try memory(), context = container.mainContext
        _ = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let worker = SocialPublicationCoordinator(), review = SocialReview()
        var offline = true
        let request: SocialRequest = { endpoint, action, payload in
            if offline { throw URLError(.notConnectedToInternet) }
            return try await review.request(endpoint, action, payload)
        }
        let owner = UUID()
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        let item = UUID(); worker.record(itemID: item, includePhoto: false)
        let cook = try create(context, itemID: item); worker.privateSaveFinished(cook)
        _ = try accept(context, owner: owner)
        await worker.retryNow(); #expect(worker.status(item) == .failed)
        for _ in 0..<9 { _ = try create(context) }
        #expect(ScoreUnlockPolicy.state(for: cook).isUnlocked)
        _ = try accept(context, owner: owner)
        offline = false; await worker.retryNow()
        #expect(worker.status(item) == .review && review.posts.isEmpty)
        _ = try await SocialPostPublisher.publish(attemptID: cook.id, postID: item, revision: 0, includePhoto: false, photo: nil, request: request, media: nil)
        worker.sharedManually(item)
        #expect(worker.status(item) == .shared && review.posts.count == 1)
        worker.disconnect()
    }
    @Test func screenedAutomaticShareDoesNotReplayAfterRelaunch() async throws {
        let container = try memory(), context = container.mainContext
        _ = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let worker = SocialPublicationCoordinator()
        var attempts = 0
        // Counts publication attempts only (the Recipe-attachment lookup is a separate read).
        let request: SocialRequest = { endpoint, action, _ in
            if endpoint == "social_content" && action == "prepare" { attempts += 1 }
            throw PostgrestError(code: "PT422", message: "Text needs review")
        }
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        let item = UUID()
        #expect(worker.record(itemID: item, includePhoto: false))
        let cook = try create(context, itemID: item)
        worker.privateSaveFinished(cook)
        _ = try accept(context, owner: owner)
        let before = try CookingGraphExport.snapshot(context: context)
        await worker.retryNow()
        #expect(worker.status(item) == .contentReview)
        #expect(attempts == 1)
        worker.disconnect()
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        await worker.retryNow()
        #expect(worker.status(item) == .contentReview)
        #expect(attempts == 1)
        #expect(try CookingGraphExport.snapshot(context: context) == before)
        worker.disconnect()
    }

    @Test func failedSocialPhotoRetryUsesOnePostAndNoPrivateWrites() async throws {
        let review = SocialReview(), item = UUID(), attempt = UUID()
        let request: SocialRequest = { try await review.request($0, $1, $2) }
        await #expect(throws: URLError.self) {
            try await SocialPostPublisher.publish(attemptID: attempt, postID: item, revision: 0, includePhoto: true, photo: SocialReview.avatarFixture,
                request: request, media: { _ in throw URLError(.notConnectedToInternet) })
        }
        #expect(review.posts.count == 1 && !review.posts[0].published)
        let post = try await SocialPostPublisher.publish(attemptID: attempt, postID: item, revision: 0, includePhoto: true, photo: SocialReview.avatarFixture,
            request: request, media: { _ in Data() })
        #expect(post.published && review.posts.count == 1)
    }
}
#endif
