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
        // An accepted snapshot means the journal has drained (publication waits on that).
        for operation in try SyncJournal.pending(context) { operation.acknowledgedRevision = binding.acceptedRevision }
        try context.save()
        return binding
    }
    /// Waits (bounded) for the coordinator's own backoff task, not a fixed sleep.
    private func eventually(_ timeout: Duration = .seconds(3), _ condition: () -> Bool) async {
        let clock = ContinuousClock(), end = clock.now + timeout
        while !condition(), clock.now < end { try? await Task.sleep(for: .milliseconds(10)) }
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
        let review = SocialReview(), worker = SocialPublicationCoordinator(retryDelays: [])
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
        let worker = SocialPublicationCoordinator(retryDelays: []), review = SocialReview()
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

    @Test func syncRaceRetriesAutomaticallyThenPostsWithLightNotice() async throws {
        let container = try memory(), context = container.mainContext
        _ = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let review = SocialReview(), worker = SocialPublicationCoordinator(retryDelays: [.milliseconds(300), .milliseconds(300)])
        var prepares = 0
        let request: SocialRequest = { endpoint, action, payload in
            if endpoint == "social_content" && action == "prepare" {
                prepares += 1
                if prepares == 1 { throw PostgrestError(code: "PT409", message: "Wait for cooking sync") }
            }
            return try await review.request(endpoint, action, payload)
        }
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        await worker.retryNow() // Let the connect pass finish so each later pass is counted exactly.
        let item = UUID(); worker.record(itemID: item, includePhoto: false)
        let cook = try create(context, itemID: item); worker.privateSaveFinished(cook)
        _ = try accept(context, owner: owner)
        await worker.retryNow()
        await eventually { prepares == 1 && worker.status(item) == .pending }
        #expect(prepares == 1, "\(prepares)")
        #expect(worker.status(item) == .pending && worker.notice == nil) // Not failed: a retry is scheduled.
        await eventually { worker.status(item) == .shared }
        #expect(worker.status(item) == .shared && prepares == 2 && review.posts.count == 1)
        #expect(worker.notice?.kind == .posted && worker.notice?.itemID == item)
        worker.disconnect()
    }
    @Test func exhaustedRetriesFailOnceAndUserRetryStartsAgain() async throws {
        let container = try memory(), context = container.mainContext
        _ = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let review = SocialReview(), worker = SocialPublicationCoordinator(retryDelays: [.milliseconds(10), .milliseconds(10)])
        var prepares = 0, offline = true
        let request: SocialRequest = { endpoint, action, payload in
            if endpoint == "social_content" && action == "prepare" {
                prepares += 1
                if offline { throw URLError(.timedOut) }
            }
            return try await review.request(endpoint, action, payload)
        }
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        await worker.retryNow() // Let the connect pass finish so each later pass is counted exactly.
        let item = UUID(); worker.record(itemID: item, includePhoto: false)
        let cook = try create(context, itemID: item); worker.privateSaveFinished(cook)
        _ = try accept(context, owner: owner)
        await worker.retryNow()
        await eventually { worker.status(item) == .failed }
        #expect(worker.status(item) == .failed && prepares == 3) // First try + two bounded retries, then stop.
        #expect(worker.notice?.kind == .notPosted)
        try? await Task.sleep(for: .milliseconds(80))
        #expect(prepares == 3) // No further automatic loop.
        offline = false; worker.retryByUser(item)
        #expect(worker.notice == nil)
        await eventually { worker.status(item) == .shared }
        #expect(worker.status(item) == .shared && review.posts.count == 1 && worker.notice?.kind == .posted)
        worker.disconnect()
    }
    @Test func waitsForSyncJournalWithoutFailing() async throws {
        let container = try memory(), context = container.mainContext
        _ = try CookingStore.prepare(context: context)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), owner = UUID()
        defer { try? FileManager.default.removeItem(at: root) }
        let review = SocialReview(), worker = SocialPublicationCoordinator(retryDelays: [])
        var prepares = 0
        let request: SocialRequest = { endpoint, action, payload in
            if endpoint == "social_content" && action == "prepare" { prepares += 1 }
            return try await review.request(endpoint, action, payload)
        }
        worker.connect(context: context, root: root, accountID: owner, request: request, media: nil, sync: nil)
        await worker.retryNow() // Let the connect pass finish so each later pass is counted exactly.
        let item = UUID(); worker.record(itemID: item, includePhoto: false)
        let other = try create(context)
        let cook = try create(context, itemID: item); worker.privateSaveFinished(cook)
        let binding = try accept(context, owner: owner)
        var edit = CookingDraft(attempt: other); edit.notes = "Unsynced private note" // Its journal operation is not synced yet.
        try CookingStore.edit(other, draft: edit, context: context)
        #expect(!(try SyncJournal.pending(context)).isEmpty)
        #expect(CookPublicationReadiness.revision(for: cook, binding: binding) != nil)
        await worker.retryNow()
        #expect(prepares == 0 && worker.status(item) == .pending && review.posts.isEmpty)
        _ = try accept(context, owner: owner)
        await worker.retryNow()
        #expect(prepares == 1 && worker.status(item) == .shared && review.posts.count == 1)
        worker.disconnect()
    }
    @Test func retryPolicyClassifiesTransientErrorsOnly() {
        #expect(SocialPublicationCoordinator.retryable(PostgrestError(code: "PT409", message: "Wait for cooking sync")))
        #expect(SocialPublicationCoordinator.retryable(URLError(.timedOut)))
        #expect(SocialPublicationCoordinator.retryable(SocialPublicationCoordinator.PublicationWait.photoNotReady))
        #expect(!SocialPublicationCoordinator.retryable(PostgrestError(code: "PT422", message: "Text needs review")))
        #expect(!SocialPublicationCoordinator.retryable(AccountFoundationError.invalidResolution))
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
