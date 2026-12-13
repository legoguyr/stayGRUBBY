import Foundation
import SwiftData
import SwiftUI
import Supabase

/// One publication implementation shared by manual composition and completed-cook intents.
@MainActor enum SocialPostPublisher {
    static func ready(context: ModelContext, sync: CookingSyncCoordinator?) -> Bool {
        // A visible cooking form holds hydration, not structured upload. Do not wait on photo backup
        // or .current while that lease is held; server expectedRevision remains authoritative.
        guard !context.hasChanges, (try? SyncJournal.pending(context).isEmpty) == true else { return false }
        return sync?.status != .conflict && sync?.status != .needsReview && sync?.status != .signInRequired
    }
    static func existing(attemptID: UUID, request: SocialRequest) async throws -> SocialPost? {
        let data = try await request("social_content", "source", .init(attemptID: attemptID))
        return try JSONDecoder().decode(SocialPostsPage.self, from: data).posts.first
    }
    static func publish(attemptID: UUID, postID: UUID, revision: Int, includePhoto: Bool, photo: Data?,
                        request: SocialRequest, media: SocialMediaRequest?, postDescription: String? = nil, sharedRecipe: Recipe? = nil, scoreLocked: Bool = false,
                        prepared: (SocialPost) throws -> Void = { _ in }) async throws -> SocialPost {
        if includePhoto {
            guard let photo, media != nil, SocialMediaRules.validJPEG(photo) else { throw AccountFoundationError.invalidResolution }
        }
        var payload = SocialPayload(postID: postID, attemptID: attemptID, expectedRevision: revision, confirmed: true, includePhoto: includePhoto, includeAttribution: true, postDescription: postDescription)
        payload.omitScore = scoreLocked
        payload.includeRankSnapshot = true
        payload.includeRecipe = sharedRecipe != nil; payload.recipeID = sharedRecipe?.id; payload.sourceRevision = sharedRecipe?.revision
        func prepare() async throws -> SocialPost {
            let response = try await request("social_content", "prepare", payload)
            guard let post = try JSONDecoder().decode(SocialPostsPage.self, from: response).posts.first else { throw AccountFoundationError.invalidResolution }
            return post
        }
        var post = try await prepare()
        // The server keeps one active snapshot per cook. An unpublished draft left by an interrupted
        // earlier share (Nov 11 2026 incident) can disagree with this share's photo choice; retire it
        // and prepare once more with a fresh identity instead of failing.
        if !post.published, (post.photoPath != nil) != includePhoto {
            _ = try await request("social_content", "cancelDraft", .init(postID: post.id))
            payload.postID = UUID()
            post = try await prepare()
        }
        try Task.checkCancellation(); try prepared(post)
        if post.published { return post }
        if let path = post.photoPath {
            guard includePhoto, let photo, let media, SocialMediaRules.validJPEG(photo) else { throw AccountFoundationError.invalidResolution }
            _ = try await media(.upload(path: path, bytes: photo))
        }
        let result = try await request("social_content", "publish", .init(postID: post.id))
        guard let published = try JSONDecoder().decode(SocialPostsPage.self, from: result).posts.first, published.published else { throw AccountFoundationError.invalidResolution }
        try Task.checkCancellation(); return published
    }
}

nonisolated struct SocialPublicationIntent: Codable, Equatable, Identifiable, Sendable {
    let id: UUID // Newly allocated RankedItem identity, known before the private transaction.
    var postID: UUID
    let includePhoto: Bool
    let createdAt: Date
    var contentReviewRequired: Bool? = nil
    var scoreWasLocked: Bool? = nil // Unknown older records are treated conservatively as locked.
}
nonisolated struct SocialPublicationJournal: Codable, Sendable {
    let version: Int
    let accountID: UUID
    var intents: [SocialPublicationIntent]
    static func url(_ root: URL) -> URL { root.appendingPathComponent("SocialPublicationOutbox.json") }
    static func load(root: URL, accountID: UUID) throws -> Self {
        let file = url(root)
        guard (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else { throw SyncFoundationError.wrongAccount }
        guard FileManager.default.fileExists(atPath: file.path) else { return .init(version: 1, accountID: accountID, intents: []) }
        let bytes = try Data(contentsOf: file)
        guard bytes.count <= 2_097_152 else { throw SyncFoundationError.wrongAccount }
        let saved = try JSONDecoder().decode(Self.self, from: bytes)
        guard saved.version == 1, saved.accountID == accountID, Set(saved.intents.map(\.id)).count == saved.intents.count else { throw SyncFoundationError.wrongAccount }
        return saved
    }
    func save(root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var file = Self.url(root)
        try JSONEncoder().encode(self).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try file.setResourceValues(values)
    }
}

/// Background publication of completed-cook intents (reliable background posting, December 13, 2026).
/// An intent waits — staying pending, never failed — until cooking sync has settled (no unsynced journal
/// work, no unsaved edits, no push in flight, photo bytes on disk). Sync-race and network failures retry on
/// a bounded backoff; only exhausted or non-retryable failures become `failed`. Progress is reported with a
/// light `notice` ("Dish posted" / "Not posted · Retry") that the app-wide host shows as a toast.
@MainActor @Observable final class SocialPublicationCoordinator {
    enum Status: Equatable { case pending, sharing, failed, review, contentReview, shared }
    struct Notice: Equatable, Identifiable {
        enum Kind: Equatable { case posted, notPosted }
        let id = UUID()
        let kind: Kind
        let itemID: UUID
    }
    /// The photo file is written just after the private save; a share waits for it rather than failing.
    enum PublicationWait: Error { case photoNotReady }
    /// Transient conditions that resolve on their own: the server's "Wait for cooking sync" (PT409, the
    /// sync revision moved between the accepted snapshot and prepare), network/timeouts, provider cooldown
    /// or server errors, and a photo that is not written yet. Content review (PT422) is never retried.
    nonisolated static func retryable(_ error: Error) -> Bool {
        if error is URLError || error is PublicationWait { return true }
        if let error = error as? PostgrestError { return error.code == "PT409" || SyncRetryPolicy.cooldown(from: error) != nil }
        if let error = error as? HTTPError { return error.response.statusCode >= 500 || error.response.statusCode == 429 }
        return SyncRetryPolicy.cooldown(from: error) != nil
    }
    private(set) var notice: Notice?
    private(set) var intents: [SocialPublicationIntent] = []
    private var completed = Set<UUID>()
    private var failed = Set<UUID>()
    private var publishing: UUID?
    private var reviewRequired = Set<UUID>()
    private(set) var storageFailed = false
    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var root: URL?
    @ObservationIgnored private var owner: UUID?
    @ObservationIgnored private var request: SocialRequest?
    @ObservationIgnored private var media: SocialMediaRequest?
    @ObservationIgnored private var sync: CookingSyncCoordinator?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var requestedAgain = false
    @ObservationIgnored private var writable = true
    @ObservationIgnored private let settle: Duration
    @ObservationIgnored private let retryDelays: [Duration]
    @ObservationIgnored private var tries: [UUID: Int] = [:]
    @ObservationIgnored private var announced = Set<UUID>()
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    @ObservationIgnored private var backoffTask: Task<Void, Never>?
    /// `settle` debounces back-to-back sync commits; `retryDelays` bounds automatic retries per intent
    /// per app session (five tries over about two minutes). Tests pass shorter values.
    init(settle: Duration = .milliseconds(1500),
         retryDelays: [Duration] = [.seconds(2), .seconds(5), .seconds(15), .seconds(30), .seconds(60)]) {
        self.settle = settle; self.retryDelays = retryDelays
    }
    func connect(context: ModelContext, root: URL, accountID: UUID, request: @escaping SocialRequest,
                 media: SocialMediaRequest?, sync: CookingSyncCoordinator?) {
        disconnect(); self.context = context; self.root = root; owner = accountID
        self.request = request; self.media = media; self.sync = sync
        do { intents = try SocialPublicationJournal.load(root: root, accountID: accountID).intents }
        catch { storageFailed = true; writable = false }
        retry()
    }
    func disconnect() {
        generation = UUID(); task?.cancel(); task = nil
        settleTask?.cancel(); settleTask = nil; backoffTask?.cancel(); backoffTask = nil
        tries = [:]; announced = []; notice = nil
        context = nil; root = nil; owner = nil; request = nil; media = nil; sync = nil
        intents = []; completed = []; failed = []; reviewRequired = []; publishing = nil; storageFailed = false; writable = true
    }
    /// Called only by genuine new-cook creation; never by edit, re-rank, hydration or restore.
    @discardableResult func record(itemID: UUID, includePhoto: Bool) -> Bool {
        guard owner != nil else { return false }
        if let index = intents.firstIndex(where: { $0.id == itemID }) {
            if ((try? context?.fetch(FetchDescriptor<CookingAttempt>())) ?? []).contains(where: { $0.rankedItemID == itemID }) { return true }
            // A resumed origin reuses its reserved UUID; its unsaved choice may have changed.
            let old = intents[index]
            intents[index] = .init(id: itemID, postID: old.postID, includePhoto: includePhoto, createdAt: old.createdAt)
            do { try persist() } catch { storageFailed = true; failed.insert(itemID) }
            return true
        }
        guard !completed.contains(itemID) else { return true }
        intents.append(.init(id: itemID, postID: itemID, includePhoto: includePhoto, createdAt: .now))
        do { try persist() } catch { storageFailed = true; failed.insert(itemID) }
        return true
    }
    func cancelUnsavedCreation(_ itemID: UUID) throws {
        guard intents.contains(where: { $0.id == itemID }), owner != nil, let context,
              !(try context.fetch(FetchDescriptor<CookingAttempt>())).contains(where: { $0.rankedItemID == itemID }) else { return }
        let previous = intents
        intents.removeAll { $0.id == itemID }
        do { try persist(); failed.remove(itemID); reviewRequired.remove(itemID) }
        catch { intents = previous; storageFailed = true; throw error }
    }
    func privateSaveFinished(_ attempt: CookingAttempt) {
        guard let index = intents.firstIndex(where: { $0.id == attempt.rankedItemID }) else { return }
        intents[index].scoreWasLocked = !ScoreUnlockPolicy.state(for: attempt).isUnlocked
        do { try persist() } catch { storageFailed = true; failed.insert(attempt.rankedItemID) }
    }
    func sharedManually(_ item: UUID) {
        guard intents.contains(where: { $0.id == item }) else { return }
        intents.removeAll { $0.id == item }; completed.insert(item); failed.remove(item); reviewRequired.remove(item)
        do { try persist() } catch { storageFailed = true }
    }
    func status(_ item: UUID) -> Status? {
        if completed.contains(item) { return .shared }
        guard let intent = intents.first(where: { $0.id == item }) else { return nil }
        if intent.contentReviewRequired == true { return .contentReview }
        if reviewRequired.contains(item) { return .review }
        if failed.contains(item) || storageFailed { return .failed }
        return publishing == item ? .sharing : .pending
    }
    var pendingAttempts: [CookingAttempt] {
        let ids = Set(intents.map(\.id))
        return ((try? context?.fetch(FetchDescriptor<CookingAttempt>())) ?? []).filter { ids.contains($0.rankedItemID) }
    }
    func retry() {
        guard task == nil else { requestedAgain = true; return }
        requestedAgain = false
        let token = generation
        task = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == token {
                    self.task = nil
                    if self.requestedAgain { self.requestedAgain = false; self.retry() }
                }
            }
            await self.process(token: token)
        }
    }
    func retryNow() async { retry(); await task?.value }
    /// Sync-triggered attempts wait for the sync work to settle: each new commit, accepted revision or
    /// sync status restarts the short delay, so a burst of saves (cook, comparisons, photo backup) lands first.
    func retryAfterSyncSettles() {
        settleTask?.cancel()
        let token = generation, delay = settle
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.generation == token else { return }
            self.settleTask = nil; self.retry()
        }
    }
    /// The person's own Retry (toast or Pending shares) starts a fresh round of automatic tries.
    func retryByUser(_ item: UUID? = nil) {
        if let item { tries[item] = nil; announced.remove(item); failed.remove(item) }
        else { for id in failed { tries[id] = nil; announced.remove(id) }; failed.removeAll() }
        if notice?.kind == .notPosted { notice = nil }
        retry()
    }
    func dismissNotice(_ id: UUID) { if notice?.id == id { notice = nil } }
    private func scheduleBackoff(after delay: Duration) {
        guard backoffTask == nil else { return }
        let token = generation
        backoffTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, self.generation == token else { return }
            self.backoffTask = nil; self.retry()
        }
    }
    /// Retryable failures stay pending until the bounded tries are spent; then (or for any other error)
    /// the intent is failed and announced once. A failed intent still retries on later triggers.
    private func recordFailure(_ item: UUID, error: Error) {
        let count = (tries[item] ?? 0) + 1
        tries[item] = count
        if Self.retryable(error), count <= retryDelays.count {
            scheduleBackoff(after: retryDelays[count - 1]); return
        }
        failed.insert(item)
        if !announced.contains(item) { announced.insert(item); notice = .init(kind: .notPosted, itemID: item) }
    }
    private func process(token: UUID) async {
        guard let context, let request else { return }
        do { try persist(); storageFailed = false } catch { storageFailed = true; return }
        guard sync?.status != .signInRequired else { return }
        // Wait on the real condition: the server accepts a post only at the account's current sync
        // revision, so publishing while local work is unsynced or a push is in flight would race it.
        // The intent stays pending; the next sync commit, accepted revision or status change retries.
        guard SocialPostPublisher.ready(context: context, sync: sync), sync?.status != .syncing else { return }
        for intent in intents {
            guard token == generation, !Task.isCancelled else { return }
            guard intent.contentReviewRequired != true else { continue }
            guard let attempt = (try? context.fetch(FetchDescriptor<CookingAttempt>()))?.first(where: { $0.rankedItemID == intent.id }),
                  let revision = CookPublicationReadiness.revision(for: attempt, binding: try? SyncJournal.binding(context))
            else { continue }
            if intent.scoreWasLocked != false && ScoreUnlockPolicy.state(for: attempt).isUnlocked {
                reviewRequired.insert(intent.id); continue
            }
            publishing = intent.id; failed.remove(intent.id)
            do {
                let bytes = intent.includePhoto ? attempt.primaryImage.flatMap { LocalPhotoStore.data(for: $0, thumbnail: false, rootURL: root) } : nil
                if intent.includePhoto, bytes == nil { throw PublicationWait.photoNotReady }
                // Same Recipe the composer attaches by default: the cook's or Dish's own Recipe, only when it is
                // already shared with Sous Chefs (a private Recipe is never attached here, so nothing is re-shared).
                let attachment = RecipeAttachmentModel()
                await attachment.resolve(attemptID: attempt.id, postID: nil, dish: attempt.dish, request: request, cache: nil)
                _ = try await SocialPostPublisher.publish(attemptID: attempt.id, postID: intent.postID, revision: revision,
                    includePhoto: intent.includePhoto, photo: bytes, request: request, media: media, sharedRecipe: attachment.selection,
                    scoreLocked: intent.scoreWasLocked != false, prepared: { post in
                        guard token == self.generation else { throw CancellationError() }
                        if let index = self.intents.firstIndex(where: { $0.id == intent.id }) {
                            self.intents[index].postID = post.id; try self.persist()
                        }
                    })
                guard token == generation, !Task.isCancelled else { return }
                intents.removeAll { $0.id == intent.id }; completed.insert(intent.id); tries[intent.id] = nil
                notice = .init(kind: .posted, itemID: intent.id); try persist()
                NotificationCenter.default.post(name: .socialContentChanged, object: nil)
            } catch is CancellationError { return }
            catch let error as PostgrestError where error.code == "PT422" {
                if token == generation, let index = intents.firstIndex(where: { $0.id == intent.id }) {
                    intents[index].contentReviewRequired = true
                    do { try persist() } catch { storageFailed = true }
                }
            } catch { if token == generation { recordFailure(intent.id, error: error) } }
            if token == generation { publishing = nil }
        }
    }
    func keepPrivate(_ item: UUID) async {
        guard let intent = intents.first(where: { $0.id == item }), publishing != item else { return }
        let token = generation
        if let request {
            do { _ = try await request("social_content", "delete", .init(postID: intent.postID)) }
            catch { if token == generation { failed.insert(item) }; return }
            guard token == generation else { return }
            await SocialPhotoCleanup.run(request: request, media: media, afterRetirement: true)
        }
        guard token == generation else { return }
        intents.removeAll { $0.id == item }; failed.remove(item)
        do { try persist() } catch { storageFailed = true }
    }
    private func persist() throws {
        guard writable, let root, let owner else { throw SyncFoundationError.wrongAccount }
        try SocialPublicationJournal(version: 1, accountID: owner, intents: intents).save(root: root)
    }
}

private struct SocialPublicationKey: EnvironmentKey { static let defaultValue: SocialPublicationCoordinator? = nil }
extension EnvironmentValues {
    var socialPublication: SocialPublicationCoordinator? { get { self[SocialPublicationKey.self] } set { self[SocialPublicationKey.self] = newValue } }
}
struct SocialPublicationHost: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.cookingMediaRoot) private var root
    @Environment(\.socialRequest) private var request
    @Environment(\.socialMedia) private var media
    @Environment(\.cookingSyncCoordinator) private var sync
    @Environment(\.scenePhase) private var phase
    @Environment(\.sgReduceMotion) private var reduceMotion
    @Query private var bindings: [SyncStoreBinding]
    @State private var coordinator = SocialPublicationCoordinator()
    @State private var sharedCooking = SharedCookingCoordinator()
    func body(content: Content) -> some View {
        content.environment(\.socialPublication, coordinator).environment(\.sharedCooking, sharedCooking)
            .task(id: root) {
                guard let root, let request else { return }
                var owner = try? SyncJournal.binding(context)?.accountID
                #if DEBUG
                if owner == nil, DebugReviewConfiguration.current.socialReview {
                    owner = UUID(uuidString: "10000000-0000-0000-0000-000000000099")
                }
                #endif
                guard let owner else { return }
                coordinator.connect(context: context, root: root, accountID: owner, request: request, media: media, sync: sync)
                sharedCooking.connect(context: context, root: root, owner: owner, request: request, sync: sync)
                defer { coordinator.disconnect(); sharedCooking.disconnect() }
                try? await Task.sleep(for: .seconds(31_536_000))
            }
            .onChange(of: bindings.first?.acceptedRevision) { _, _ in coordinator.retryAfterSyncSettles(); sharedCooking.retry() }
            .onChange(of: sync?.status) { _, _ in coordinator.retryAfterSyncSettles(); sharedCooking.retry() }
            .onChange(of: phase) { _, next in if next == .active { coordinator.retry(); sharedCooking.retry() } }
            .onReceive(NotificationCenter.default.publisher(for: .cookingSyncWorkCommitted)) { _ in coordinator.retryAfterSyncSettles(); sharedCooking.retry() }
            .overlay(alignment: .bottom) {
                if let notice = coordinator.notice {
                    toast(notice)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .task(id: notice.id) {
                            try? await Task.sleep(for: .seconds(notice.kind == .posted ? 2.5 : 6))
                            coordinator.dismissNotice(notice.id)
                        }
                }
            }
            .animation(reduceMotion ? nil : SGTheme.Motion.standard, value: coordinator.notice?.id)
    }
    /// Light, app-wide feedback wherever the person is; a failed share stays recoverable from
    /// Pending shares in Account after the toast leaves.
    @ViewBuilder private func toast(_ notice: SocialPublicationCoordinator.Notice) -> some View {
        switch notice.kind {
        case .posted:
            SGToast(text: "Dish posted", systemImage: "checkmark.circle", identifier: "pass-post-toast-posted")
        case .notPosted:
            SGToast(text: "Not posted", actionTitle: "Retry", actionIdentifier: "pass-post-toast-retry",
                    identifier: "pass-post-toast-not-posted") { coordinator.retryByUser(notice.itemID) }
        }
    }
}

/// Quiet inline status for one automatic share. `compact` (the ranking result) is a single line —
/// "Posting to The Pass…", "Posted to The Pass" or "Not posted · Retry" — never a card; the full form
/// in Account's Pending shares adds Keep private. Review prompts need a choice, so they stay in both.
struct SocialPublicationStatus: View {
    let itemID: UUID
    var compact = false
    @Environment(\.socialPublication) private var coordinator
    var body: some View {
        if let coordinator, let state = coordinator.status(itemID) {
            Group {
                switch state {
                case .shared:
                    Label("Posted to The Pass", systemImage: "checkmark.circle").accessibilityIdentifier("automatic-share-success")
                        .font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.subdued)
                case .sharing, .pending:
                    Text("Posting to The Pass…").accessibilityIdentifier("automatic-share-pending")
                        .font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.subdued)
                case .failed:
                    HStack(spacing: SGTheme.Space.small) {
                        Text("Not posted").font(SGTheme.TypeRole.footnote).foregroundStyle(SGTheme.ColorToken.subdued)
                        Button("Retry") { coordinator.retryByUser(itemID) }.font(SGTheme.TypeRole.footnote.weight(.semibold))
                            .frame(minHeight: SGTheme.Size.minimumTap).accessibilityIdentifier("automatic-share-retry")
                        if !compact {
                            Button("Keep private") { Task { await coordinator.keepPrivate(itemID) } }.font(SGTheme.TypeRole.footnote)
                                .frame(minHeight: SGTheme.Size.minimumTap)
                        }
                    }
                case .review, .contentReview:
                    VStack(alignment: .leading, spacing: 8) {
                        Text(state == .contentReview
                             ? "This post contains text that can’t be shared. Review and edit it, or keep the cook private."
                             : "Your score is now unlocked. Review this pending share before publishing.")
                        if let attempt = coordinator.pendingAttempts.first(where: { $0.rankedItemID == itemID }) {
                            SocialShareAction(attempt: attempt)
                        }
                        Button("Keep this cook private") { Task { await coordinator.keepPrivate(itemID) } }
                    }.font(SGTheme.TypeRole.body).frame(maxWidth: .infinity, alignment: .leading).sgCard()
                }
            }
            .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
            .task { coordinator.retry() }
        }
    }
}

struct SocialPendingShares: View {
    @Environment(\.socialPublication) private var coordinator
    var body: some View {
        if let coordinator, !coordinator.pendingAttempts.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Pending shares").font(SGTheme.TypeRole.headline)
                ForEach(coordinator.pendingAttempts) { attempt in
                    Text(attempt.displayName)
                    SocialPublicationStatus(itemID: attempt.rankedItemID)
                }
            }.sgCard()
        }
    }
}
