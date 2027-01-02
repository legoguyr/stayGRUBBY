import Foundation
import Observation

nonisolated enum AccountSessionState: Equatable {
    enum RetryStep: Equatable { case restoreSession, provision }
    case guest
    case authorizingApple
    case authenticating
    case signInFailed
    case loadingSession
    case provisioning(AuthenticatedIdentity)
    case resolved(ProvisionedAccount)
    case deletionRequired(AuthenticatedIdentity, UUID)
    case retryRequired(RetryStep, AuthenticatedIdentity?)
}

nonisolated enum AccountDeletionProgress: Equatable {
    case idle, needsAuthorization, authorizingApple, deleting, failed
}

/// Auth/account resolution is separate from library readiness. The application
/// root grants personal access only after the account-specific store is ready.
@MainActor @Observable final class AccountSessionCoordinator {
    private(set) var state: AccountSessionState = .guest
    private(set) var preparedStore: LocalStoreSession?
    private(set) var remoteSignOutFailed = false
    private(set) var isSigningOut = false
    private(set) var offlineResolution = false
    /// Category of the latest sign-in/restore/setup failure (support code only, never server text).
    private(set) var lastFailure: AccountFailureKind?
    private(set) var deletionProgress: AccountDeletionProgress = .idle
    private(set) var pendingLocalDeletionAccountID = AccountDeletionCleanupJournal.pendingAccountID
    var hasPendingAppleRequest: Bool { pendingApple != nil }
    @ObservationIgnored private let backendFactory: @MainActor () throws -> any AccountBackend
    @ObservationIgnored private let stopAccountWork: @MainActor () -> Void
    @ObservationIgnored private var backend: (any AccountBackend)?
    @ObservationIgnored private var observer: Task<Void, Never>?
    @ObservationIgnored private var eventWork: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var identity: AuthenticatedIdentity?
    @ObservationIgnored private var pendingApple: (request: AppleSignInRequest, nonce: AppleSignInNonce)?
    @ObservationIgnored private var pendingDeletionApple: (request: AppleSignInRequest, nonce: AppleSignInNonce)?
    @ObservationIgnored private var authenticationWork: Task<AuthenticatedIdentity, Error>?
    @ObservationIgnored private var startedRestoration = false
    @ObservationIgnored private let nonceFactory: () throws -> AppleSignInNonce

    init(backendFactory: @escaping @MainActor () throws -> any AccountBackend = {
        try SupabaseAccountBackend(configuration: .load())
    }, stopAccountWork: @escaping @MainActor () -> Void = {},
       nonceFactory: @escaping () throws -> AppleSignInNonce = { try .generate() }) {
        self.backendFactory = backendFactory; self.stopAccountWork = stopAccountWork
        self.nonceFactory = nonceFactory
    }
    private func service() throws -> any AccountBackend {
        if let backend { return backend }
        let value = try backendFactory(); backend = value; return value
    }
    private func invalidateAccount() {
        generation += 1; eventWork?.cancel(); eventWork = nil
        preparedStore = nil; identity = nil; stopAccountWork()
        pendingApple = nil
        pendingDeletionApple = nil
        deletionProgress = .idle
        offlineResolution = false
    }
    /// Runs behind onboarding; no saved session means no provisioning/network.
    /// Presentation only: false until this launch's session restore has finished (or never started because a
    /// review store opened instead). Until then the gate shows the opening screen, never the sign-up story.
    private(set) var launchRestorationFinished = false
    func restoreSessionOnLaunch() async {
        guard !startedRestoration else { return }
        startedRestoration = true
        await restoreSession()
        launchRestorationFinished = true
    }
    #if DEBUG
    /// A review store opened at launch instead of restoring a session: nothing is pending, so closing the
    /// review shows the normal gate rather than the opening screen.
    func skipLaunchRestoration() { if !startedRestoration { launchRestorationFinished = true } }
    /// Explicit review mode has no Auth session or production account route.
    func beginDevelopmentReview() -> Bool {
        guard !isSigningOut else { return false }
        switch state {
        case .guest, .signInFailed, .retryRequired(.restoreSession, nil): break
        default: return false
        }
        invalidateAccount(); observer?.cancel(); observer = nil
        startedRestoration = true; state = .guest
        return true
    }
    #endif
    func beginAppleSignIn() -> AppleSignInRequest? {
        guard !isSigningOut else { return nil }
        switch state { case .guest, .signInFailed: break; default: return nil }
        startedRestoration = true
        invalidateAccount(); observer?.cancel(); observer = nil
        remoteSignOutFailed = false
        do {
            let nonce = try nonceFactory()
            let request = AppleSignInRequest(id: UUID(), hashedNonce: nonce.hash)
            pendingApple = (request, nonce); state = .authorizingApple
            return request
        } catch { lastFailure = .unknown; state = .signInFailed; return nil }
    }
    func appleAuthorizationFailed(requestID: UUID, cancelled: Bool) {
        guard pendingApple?.request.id == requestID else { return }
        pendingApple = nil
        state = cancelled ? .guest : .signInFailed
    }
    func completeAppleSignIn(requestID: UUID, identityToken: Data?) async {
        guard let pending = pendingApple, pending.request.id == requestID else { return }
        pendingApple = nil // Single use, including malformed-token and failure paths.
        let current = generation
        do {
            let credentials = try AppleSignInCredentials(identityToken: identityToken, nonce: pending.nonce)
            let service = try service()
            state = .authenticating
            let work = Task { try await service.signInWithApple(credentials) }
            authenticationWork = work
            let authenticated = try await work.value
            guard current == generation, !Task.isCancelled else { return }
            authenticationWork = nil
            identity = authenticated
            observe(service)
            await resolve(authenticated, generation: current, service: service)
        } catch {
            if current == generation { authenticationWork = nil; lastFailure = AccountFailureKind.classify(error); state = .signInFailed }
        }
    }
    func restoreSession() async {
        guard !isSigningOut, authenticationWork == nil, pendingApple == nil else { return }
        invalidateAccount(); observer?.cancel(); observer = nil
        remoteSignOutFailed = false; state = .loadingSession
        let current = generation
        do {
            let service = try service()
            let restored = try await service.restoredIdentity()
            guard current == generation, !Task.isCancelled else { return }
            identity = restored
            observe(service)
            if let restored { await resolve(restored, generation: current, service: service) }
            else { state = .guest }
        } catch {
            guard current == generation, !Task.isCancelled else { return }
            lastFailure = AccountFailureKind.classify(error)
            state = .retryRequired(.restoreSession, nil)
        }
    }
    private func observe(_ service: any AccountBackend) {
        let changes = service.identityChanges()
        observer = Task { [weak self] in
            for await changed in changes {
                guard !Task.isCancelled else { break }
                self?.receive(changed, service: service)
            }
        }
    }
    private func receive(_ changed: AuthenticatedIdentity?, service: any AccountBackend) {
        // Token refresh for the same identity must not issue duplicate provisioning requests.
        guard changed != identity else { return }
        invalidateAccount(); identity = changed
        guard let changed else { state = .guest; return }
        state = .provisioning(changed)
        let current = generation
        eventWork = Task { [weak self] in
            await self?.resolve(changed, generation: current, service: service)
        }
    }
    private func resolve(_ identity: AuthenticatedIdentity, generation current: Int, service: any AccountBackend) async {
        guard current == generation, !Task.isCancelled else { return }
        state = .provisioning(identity)
        do {
            let account = try await service.provision(for: identity)
            try account.validate(for: identity)
            guard current == generation, !Task.isCancelled else { return }
            lastFailure = nil; state = .resolved(account)
        } catch {
            guard current == generation, !Task.isCancelled else { return }
            if let deletion = service as? any AccountDeletionBackend,
               let status = try? await deletion.accountDeletionStatus(), status.pending,
               let accountID = status.accountID, current == generation, !Task.isCancelled {
                deletionProgress = .needsAuthorization
                state = .deletionRequired(identity, accountID)
                return
            }
            if isOfflineConnectionError(error), let library = service as? any AccountLibraryBackend,
               let cached = try? library.offlineAccount(for: identity),
               (try? cached.validate(for: identity)) != nil, cached.libraryState == .initialized {
                offlineResolution = true; state = .resolved(cached); return
            }
            // Never surface arbitrary SDK/server error text that might contain request credentials.
            lastFailure = AccountFailureKind.classify(error)
            state = .retryRequired(.provision, identity)
        }
    }
    func performSocialMedia(_ action: SocialMediaAction) async throws -> Data {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, let service = backend as? any SocialMediaBackend else { throw AccountFoundationError.accountNotResolved }
        if !action.isDownload {
            guard action.paths.allSatisfy({ $0.hasPrefix(account.accountID.uuidString.lowercased() + "/") }) else { throw AccountFoundationError.invalidResolution }
        }
        let current = generation, data = try await service.socialMedia(action)
        try Task.checkCancellation()
        guard generation == current, case .resolved(let latest) = state,
              latest.accountID == account.accountID, latest.authUserID == account.authUserID else { throw AccountFoundationError.identityChanged }
        return data
    }

    func performSocialRequest(endpoint: String, action: String, payload: SocialPayload) async throws -> Data {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, let service = backend as? any SocialBackend else { throw AccountFoundationError.accountNotResolved }
        let current = generation
        let data = try await service.socialRequest(endpoint: endpoint, action: action, payload: payload)
        try Task.checkCancellation()
        guard generation == current, case .resolved(let latest) = state,
              latest.accountID == account.accountID, latest.authUserID == account.authUserID
        else { throw AccountFoundationError.identityChanged }
        return data
    }

    func performRecipeImport(_ raw: String) async throws -> Data {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, let service = backend as? any RecipeImportBackend else { throw RecipeImportFailure.unavailable }
        let current = generation
        let data = try await service.importRecipeText(raw)
        try Task.checkCancellation()
        guard generation == current, case .resolved(let latest) = state, latest.accountID == account.accountID, latest.authUserID == account.authUserID else { throw AccountFoundationError.identityChanged }
        return data
    }

    func performComponentAI(_ ask: ComponentAsk) async throws -> Data {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, let service = backend as? any ComponentAIBackend else { throw RecipeImportFailure.unavailable }
        let current = generation
        let data = try await service.askComponentAI(ask)
        try Task.checkCancellation()
        guard generation == current, case .resolved(let latest) = state, latest.accountID == account.accountID, latest.authUserID == account.authUserID else { throw AccountFoundationError.identityChanged }
        return data
    }

    func performCuisineClassification(_ names: [String]) async throws -> [[String]] {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, let service = backend as? any CuisineClassifyBackend else { throw RecipeImportFailure.unavailable }
        let current = generation
        let result = try await service.classifyCuisines(names)
        try Task.checkCancellation()
        guard generation == current, case .resolved(let latest) = state, latest.accountID == account.accountID, latest.authUserID == account.authUserID else { throw AccountFoundationError.identityChanged }
        return result
    }

    func performYouTube(_ request: YouTubeRequest) async throws -> [YouTubeVideo] {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, let service = backend as? any RecipeVideoBackend else { throw RecipeVideoError.youTubeOff }
        let current = generation
        let result = try await service.youTube(request)
        try Task.checkCancellation()
        guard generation == current, case .resolved(let latest) = state, latest.accountID == account.accountID, latest.authUserID == account.authUserID else { throw AccountFoundationError.identityChanged }
        return result
    }

    func openResolvedLibrary() async throws -> AccountLibrarySnapshot {
        guard case .resolved(let account) = state, let service = backend as? any AccountLibraryBackend else { throw AccountFoundationError.accountNotResolved }
        let current = generation
        let snapshot = try await service.openLibrary(for: account)
        guard current == generation, case .resolved(let latest) = state, latest == account else { throw AccountFoundationError.identityChanged }
        return snapshot
    }
    func applyResolvedOperation(_ envelope: SyncEnvelope) async throws -> SyncReceipt {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, account.accountID == envelope.accountID,
              let service = backend as? any AccountSyncBackend else { throw CookingSyncError.authenticationRequired }
        let current = generation
        let receipt = try await service.applyCookingOperation(envelope)
        try Task.checkCancellation()
        guard current == generation, case .resolved(let latest) = state,
              latest.accountID == envelope.accountID, latest.authUserID == account.authUserID
        else { throw AccountFoundationError.identityChanged }
        return receipt
    }
    /// The cloud library revision only (`provision_account`, read-only for an existing account, a few bytes):
    /// lets sync skip the full `open_account_library` download when nothing changed in the cloud.
    func resolvedCloudRevision() async throws -> Int {
        try Task.checkCancellation()
        guard case .resolved(let account) = state, let service = backend else { throw AccountFoundationError.accountNotResolved }
        let current = generation
        let probe = try await service.provision(for: AuthenticatedIdentity(userID: account.authUserID))
        try Task.checkCancellation()
        guard current == generation, case .resolved(let latest) = state, latest.accountID == account.accountID,
              latest.authUserID == account.authUserID, probe.accountID == account.accountID, probe.authUserID == account.authUserID
        else { throw AccountFoundationError.identityChanged }
        return probe.syncRevision
    }
    func cookingPhotoTransport() throws -> any CookingPhotoTransport {
        guard case .resolved(let account) = state, let service = backend as? any AccountPhotoBackend
        else { throw AccountFoundationError.accountNotResolved }
        let current = generation
        return SessionCookingPhotoTransport(backend: service, authorize: { [weak self] in
            try Task.checkCancellation()
            guard let self, self.generation == current, case .resolved(let latest) = self.state,
                  latest.accountID == account.accountID, latest.authUserID == account.authUserID
            else { throw AccountFoundationError.identityChanged }
        })
    }
    func rememberReadyAccount(_ account: ProvisionedAccount) throws {
        guard case .resolved(let resolved) = state, resolved.accountID == account.accountID,
              resolved.authUserID == account.authUserID, let service = backend as? any AccountLibraryBackend else { throw AccountFoundationError.identityChanged }
        try service.rememberReadyAccount(account)
    }
    func retry() async {
        switch state {
        case .retryRequired(.restoreSession, _): await restoreSession()
        case .retryRequired(.provision, let identity?):
            guard let backend else { await restoreSession(); return }
            generation += 1; eventWork?.cancel()
            await resolve(identity, generation: generation, service: backend)
        default: break
        }
    }
    func requestAccountDeletion() { deletionProgress = .needsAuthorization }
    func cancelAccountDeletionRequest() {
        guard pendingDeletionApple == nil, deletionProgress != .deleting else { return }
        if case .deletionRequired = state { deletionProgress = .needsAuthorization }
        else { deletionProgress = .idle }
    }
    func beginAccountDeletionAuthorization() -> AppleSignInRequest? {
        guard !isSigningOut, deletionProgress == .needsAuthorization || deletionProgress == .failed else { return nil }
        let expected: AuthenticatedIdentity?
        switch state {
        case .resolved(let account): expected = AuthenticatedIdentity(userID: account.authUserID)
        case .deletionRequired(let identity, _): expected = identity
        default: expected = nil
        }
        guard expected == identity else { return nil }
        do {
            let nonce = try nonceFactory(), request = AppleSignInRequest(id: UUID(), hashedNonce: nonce.hash)
            pendingDeletionApple = (request, nonce); deletionProgress = .authorizingApple
            return request
        } catch { deletionProgress = .failed; return nil }
    }
    func accountDeletionAuthorizationFailed(requestID: UUID, cancelled: Bool) {
        guard pendingDeletionApple?.request.id == requestID else { return }
        pendingDeletionApple = nil
        deletionProgress = cancelled ? .needsAuthorization : .failed
    }
    func completeAccountDeletion(requestID: UUID, identityToken: Data?, authorizationCode: Data?) async {
        guard let pending = pendingDeletionApple, pending.request.id == requestID,
              let expected = identity, let service = backend as? any AccountDeletionBackend else { return }
        pendingDeletionApple = nil; deletionProgress = .deleting
        let accountID: UUID
        switch state {
        case .resolved(let account) where account.authUserID == expected.userID: accountID = account.accountID
        case .deletionRequired(let user, let owner) where user == expected: accountID = owner
        default: deletionProgress = .failed; return
        }
        do {
            let credentials = try AppleAccountDeletionCredentials(identityToken: identityToken,
                authorizationCode: authorizationCode, nonce: pending.nonce)
            let authenticated = try await service.signInWithApple(credentials.signIn)
            guard authenticated == expected else { throw AccountFoundationError.identityChanged }
            try await service.deleteCurrentAccount(authorizationCode: credentials.authorizationCode())
            try AccountDeletionCleanupJournal.record(accountID)
            pendingLocalDeletionAccountID = accountID
            invalidateAccount(); observer?.cancel(); observer = nil
            state = .guest; deletionProgress = .idle
            try? await service.signOutLocally()
        } catch {
            deletionProgress = .failed
        }
    }
    func finishPendingLocalDeletion() {
        guard let accountID = pendingLocalDeletionAccountID else { return }
        do {
            try LocalAccountDataDeletion.remove(accountID)
            AccountDeletionCleanupJournal.clear(accountID)
            pendingLocalDeletionAccountID = nil
        } catch { }
    }
    /// Selects the resolved permanent UUID, never the Auth UUID. Part 1 does not mount it.
    @discardableResult func prepareResolvedStore(root: URL? = nil) throws -> LocalStoreSession {
        guard case .resolved(let account) = state, account.authUserID == identity?.userID
        else { throw AccountFoundationError.accountNotResolved }
        if let preparedStore { return preparedStore }
        let session = try LocalStoreStartup.openAccount(account.accountID, root: root)
        preparedStore = session
        return session
    }
    func signOut() async {
        guard !isSigningOut, deletionProgress != .deleting else { return }
        isSigningOut = true
        let authenticating = authenticationWork
        authenticating?.cancel()
        invalidateAccount(); observer?.cancel(); observer = nil
        state = .guest; remoteSignOutFailed = false
        // Regenerable Sous Chef media cached for this account never outlives the session on this device.
        RemoteMediaCacheLocation.removeAll(except: nil)
        let current = generation
        // A cancelled HTTP exchange may still persist a session. Drain it before
        // removing SDK storage, and block new sign-in until local cleanup finishes.
        _ = try? await authenticating?.value
        authenticationWork = nil
        defer { isSigningOut = false }
        guard let backend else { return } // Guest sign-out never creates an SDK client.
        do { try await backend.signOutLocally() }
        catch { if current == generation { remoteSignOutFailed = true } }
        // The root gate is already closed. Cloud rows and account files are retained.
    }
    deinit { observer?.cancel(); eventWork?.cancel(); authenticationWork?.cancel() }
}
