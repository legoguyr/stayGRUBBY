import SwiftUI
import SwiftData
import Supabase
import Network

/// Rank a Dish → Recipe box (owner decision, December 16, 2026; FOOD_ARCHITECTURE §7.1).
///
/// The owner pastes or types a Recipe any way they like in Rank a Dish. Continue goes straight to ranking while
/// the existing Gemini Paste Recipe path formats the text in the background; the Recipe is saved to the new Dish
/// once its cook is saved. It is accepted automatically (owner, December 17, 2026): a small toast confirms it and
/// says it can be reviewed anytime on the Dish's Recipe tab; Edit Recipe is always there.
///
/// - The typed Dish name stays the Dish name; the Recipe's own title never renames the Dish.
/// - The original text is kept on this device and shown only in Edit Recipe (never published or shared).
/// - While formatting is unavailable, the text waits here. A format failure keeps the text and asks the owner
///   to finish it ("Couldn't format it, tap to fix").
/// - Formatting retries on its own with a bounded backoff (and when the connection comes back), so the Recipe
///   appears without reopening the app. Only text that needs the owner (a real format failure) shows a card on the Dish page.
///
/// Growth: one small entry per Recipe box use, local to one account's library (`RecipeIntake.json` beside the
/// shared-cooking outbox). Operational, not canonical: the saved Recipe on the server is the canonical record.
/// Reviewed entries are pruned past `retained`; pending work is never pruned.
nonisolated struct RecipeIntake: Codable, Identifiable, Equatable, Sendable {
    nonisolated enum Stage: String, Codable, Sendable {
        /// Waiting for the Dish's cook to be saved (the owner is still ranking).
        case ranking
        /// Text waiting for formatting (offline, or formatting temporarily unavailable).
        case waiting
        /// Formatted and waiting to be saved to the Dish.
        case formatted
        /// Formatting failed or was declined: the owner finishes it in the editor.
        case needsFix
        /// Saved to the Dish (legacy: before automatic acceptance; treated as accepted).
        case saved
        /// Reviewed with Looks good or Edit.
        case reviewed
    }
    let id: UUID
    /// The Recipe's stable identity, so a retried save never creates a second Recipe.
    let recipeID: UUID
    var dishID: UUID
    var dishName: String
    /// The owner's own words, exactly as entered.
    let raw: String
    let createdAt: Date
    var stage: Stage
    /// False when the owner declined the one-time external-AI notice: the text is never sent to Gemini.
    var formatsWithAI: Bool
    var draft: RecipeContent?
    var message: String?
    /// Formatting failed for good (not a connection problem): the owner finishes it.
    var formatFailed = false
    /// A copy of a tagged Sous Chef's Recipe (Rank It, December 23, 2026): already formatted, saved with
    /// its creator's credit and shared only when the tagger's own Recipe is. Nil for the owner's own text.
    var isCopy: Bool? = nil
    /// The Recipe being copied, so the server records where the copy came from.
    var sourceRecipeID: UUID? = nil
    /// The cook's Source, for a Recipe whose text names none.
    var dishSource: SourceSharing.Carried? = nil

    var title: String { draft?.title.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? dishName }
    var servings: String? { draft?.yield?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty }
    var ingredientCount: Int { draft?.orderedComponents.reduce(0) { $0 + $1.ingredients.count } ?? 0 }
    var stepCount: Int { draft?.orderedComponents.reduce(0) { $0 + $1.steps.count } ?? 0 }
    /// Waiting on the owner: text to finish by hand.
    var needsOwner: Bool { stage == .needsFix }
}

private extension String { nonisolated var nonEmpty: String? { isEmpty ? nil : self } }

nonisolated struct RecipeIntakeJournal: Codable, Sendable {
    static let retained = 100
    let version: Int
    let accountID: UUID
    var items: [RecipeIntake]
    static func url(_ root: URL) -> URL { root.appendingPathComponent("RecipeIntake.json") }
    static func load(root: URL, accountID: UUID) throws -> Self {
        let url = url(root)
        guard (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else { throw SyncFoundationError.wrongAccount }
        guard FileManager.default.fileExists(atPath: url.path) else { return .init(version: 1, accountID: accountID, items: []) }
        let bytes = try Data(contentsOf: url)
        guard bytes.count <= 8_388_608 else { throw SyncFoundationError.wrongAccount }
        let saved = try JSONDecoder().decode(Self.self, from: bytes)
        guard saved.version == 1, saved.accountID == accountID, Set(saved.items.map(\.id)).count == saved.items.count else { throw SyncFoundationError.wrongAccount }
        return saved
    }
    func save(root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var url = Self.url(root)
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues(); values.isExcludedFromBackup = true; try url.setResourceValues(values)
    }
    /// Drops the oldest reviewed entries past `retained`; anything still waiting on work or the owner stays.
    static func pruned(_ items: [RecipeIntake]) -> [RecipeIntake] {
        let reviewed = items.filter { $0.stage == .reviewed }.sorted { $0.createdAt > $1.createdAt }
        guard reviewed.count > retained else { return items }
        let dropped = Set(reviewed.dropFirst(retained).map(\.id))
        return items.filter { !dropped.contains($0.id) }
    }
}

@MainActor @Observable final class RecipeIntakeCoordinator {
    private(set) var items: [RecipeIntake] = []
    /// Entries formatting or saving right now (presentation only).
    private(set) var working = Set<UUID>()
    /// Saved Recipes from this session, so Edit opens at once.
    private(set) var recipes: [UUID: Recipe] = [:]
    @ObservationIgnored private var root: URL?
    @ObservationIgnored private var owner: UUID?
    @ObservationIgnored private var request: SocialRequest?
    @ObservationIgnored private var importRequest: RecipeImportRequest?
    @ObservationIgnored private var scope: String?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    /// Automatic retries after a temporary failure (5 s, 15 s, 30 s, 60 s, then every 2 min while waiting).
    @ObservationIgnored private var backoff = 0
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var online = true
    /// A one-line confirmation for the app-wide toast.
    struct Notice: Identifiable, Equatable { let id = UUID(); let text: String; let failed: Bool }
    private(set) var notice: Notice?
    func dismissNotice(_ id: UUID) { if notice?.id == id { notice = nil } }
    /// The entry whose formatting just failed: a Retry / Cancel pop-up (owner, December 18, 2026). Shown once
    /// per entry until the owner taps Retry, so bounded background retries never stack pop-ups.
    private(set) var failure: UUID?
    @ObservationIgnored private var alerted = Set<UUID>()
    /// Ranking results showing the pop-up themselves (the app-wide one can't present over their sheet).
    private(set) var resultsShowing = 0
    func resultAppeared() { resultsShowing += 1 }
    func resultDisappeared() { resultsShowing = max(0, resultsShowing - 1) }
    func dismissFailure() { failure = nil }
    /// Retry from the pop-up: format again now, with a fresh set of automatic retries.
    func retryFormatting(_ id: UUID) {
        failure = nil; alerted.remove(id)
        update(id) { entry in
            guard entry.formatsWithAI, entry.draft == nil, entry.stage == .needsFix || entry.stage == .waiting else { return }
            entry.formatFailed = false; entry.stage = .waiting; entry.message = RecipeIntakeCopy.waiting
        }
        scheduled?.cancel(); backoff = 0; retry()
    }
    private func alertFailure(_ id: UUID) {
        guard let item = item(id), item.formatsWithAI, item.draft == nil, item.stage != .ranking, !alerted.contains(id) else { return }
        alerted.insert(id); notice = nil; failure = id
    }

    func connect(root: URL, owner: UUID, request: @escaping SocialRequest, importRequest: RecipeImportRequest?, scope: String?) {
        disconnect()
        self.root = root; self.owner = owner; self.request = request; self.importRequest = importRequest; self.scope = scope
        items = (try? RecipeIntakeJournal.load(root: root, accountID: owner).items) ?? []
        // A cook that was never saved (the app closed mid-ranking) has no Dish: its text is dropped.
        let abandoned = items.filter { $0.stage == .ranking }.map(\.id)
        if !abandoned.isEmpty { items.removeAll { abandoned.contains($0.id) }; persist() }
        // Formatting resumes by itself the moment the connection comes back (no reopening the app).
        let path = NWPathMonitor()
        path.pathUpdateHandler = { [weak self] update in
            let satisfied = update.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                let returned = satisfied && !self.online
                self.online = satisfied
                if returned { self.backoff = 0; self.retry() }
            }
        }
        path.start(queue: .global(qos: .utility)); monitor = path
        retry()
    }
    func disconnect() {
        root = nil; owner = nil; request = nil; importRequest = nil; scope = nil
        items = []; working = []; recipes = [:]
        scheduled?.cancel(); scheduled = nil; monitor?.cancel(); monitor = nil; backoff = 0; notice = nil
        failure = nil; alerted = []
    }

    // MARK: Rank a Dish

    /// Continue in Rank a Dish: formatting starts now; the Recipe is saved once the cook is (`cookSaved`).
    @discardableResult
    func begin(dishID: UUID, dishName: String, raw: String, formatsWithAI: Bool) -> UUID? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard root != nil, !text.isEmpty else { return nil }
        var item = RecipeIntake(id: UUID(), recipeID: UUID(), dishID: dishID, dishName: dishName, raw: text, createdAt: .now,
                                stage: .ranking, formatsWithAI: formatsWithAI, draft: nil, message: nil)
        if !formatsWithAI { item.message = RecipeIntakeCopy.declined }
        items.append(item); persist()
        if formatsWithAI { Task { await format(item.id, holdForCook: true) } }
        return item.id
    }
    /// Rank It from a tag: the tagger's Recipe is already formatted, so it only waits for the cook.
    @discardableResult
    func begin(dishID: UUID, dishName: String, copy: RecipeContent, of source: UUID?) -> UUID? {
        guard root != nil else { return nil }
        let item = RecipeIntake(id: UUID(), recipeID: UUID(), dishID: dishID, dishName: dishName, raw: "", createdAt: .now,
                                stage: .ranking, formatsWithAI: true, draft: copy, message: nil, isCopy: true, sourceRecipeID: source)
        items.append(item); persist()
        return item.id
    }
    /// The cook (and so the Dish) is saved: the Recipe can join it.
    func cookSaved(_ id: UUID, dishID: UUID, dishName: String, source: DishSourceDraft? = nil) {
        update(id) { item in
            item.dishID = dishID; item.dishName = dishName
            if item.isCopy != true { item.dishSource = SourceSharing.carried(source) }
            guard item.stage == .ranking else { return }
            item.stage = item.formatFailed || !item.formatsWithAI ? .needsFix : item.draft == nil ? .waiting : .formatted
        }
        if item(id)?.stage == .needsFix { announceFix(id) }
        backoff = 0; retry()
    }
    private func announceFix(_ id: UUID) {
        guard let item = item(id) else { return }
        // A format that failed gets the Retry / Cancel pop-up instead of a toast.
        if item.formatsWithAI, item.draft == nil { alertFailure(id); return }
        notice = Notice(text: item.formatsWithAI ? RecipeIntakeCopy.fixToast : RecipeIntakeCopy.finishToast, failed: true)
    }
    /// Cancelled before the cook was saved: nothing is kept.
    func discard(_ id: UUID) {
        guard item(id)?.stage == .ranking else { return }
        items.removeAll { $0.id == id }; persist()
    }

    /// The Dish was deleted with its Recipe: its saved text goes too, so no waiting Recipe recreates it.
    func dishDeleted(_ dishID: UUID) {
        let gone = Set(items.filter { $0.dishID == dishID }.map(\.id))
        guard !gone.isEmpty else { return }
        items.removeAll { gone.contains($0.id) }; gone.forEach { recipes[$0] = nil }
        if let failure, gone.contains(failure) { self.failure = nil }
        persist()
    }

    // MARK: Review

    func markReviewed(_ id: UUID) { update(id) { if $0.stage == .saved { $0.stage = .reviewed } } }
    /// The owner saved the Recipe from Edit or from fixing the text: it's reviewed.
    func finished(_ id: UUID, recipe: Recipe) {
        recipes[id] = recipe
        update(id) { $0.stage = .reviewed; $0.message = nil }
    }
    /// The latest Recipe box entry for a Dish that still needs the owner (Dish page nudge).
    func pending(dishID: UUID) -> RecipeIntake? {
        items.last { $0.dishID == dishID && ($0.needsOwner || $0.stage == .waiting || $0.stage == .formatted) }
    }
    func item(_ id: UUID) -> RecipeIntake? { items.first { $0.id == id } }
    /// The owner's original text for Edit Recipe (this device only).
    func originalText(recipeID: UUID) -> String? { items.last { $0.recipeID == recipeID && !$0.raw.isEmpty }?.raw }
    /// A draft for fixing by hand: the formatted draft when there is one, else the whole text in the method.
    func fixDraft(_ item: RecipeIntake) -> RecipeImportResult {
        if let draft = item.draft { return RecipeImportResult(draft: draft, warnings: [], provider: "Gemini") }
        return RecipeImportValidation.manual(item.raw, dishTitle: item.dishName)
    }
    func loadRecipe(_ item: RecipeIntake) async -> Recipe? {
        if let cached = recipes[item.id] { return cached }
        guard let request else { return nil }
        guard let recipe = try? await RecipeService.recipe("get", id: item.recipeID, request: request) else { return nil }
        recipes[item.id] = recipe; return recipe
    }

    // MARK: Work

    /// Formats waiting text and saves formatted Recipes; safe to call often (one pass at a time).
    func retry() {
        guard root != nil else { return }
        if running { again = true; return }
        running = true
        Task {
            repeat { again = false; await process() } while again && root != nil
            running = false
        }
    }
    private func process() async {
        for id in items.map(\.id) {
            guard root != nil, let item = item(id) else { return }
            if item.stage == .waiting, item.formatsWithAI {
                if await format(id, holdForCook: false) == false { scheduleRetry(); return } // Not reachable right now: try again soon.
            }
            if self.item(id)?.stage == .formatted, await save(id) == false { scheduleRetry(); return }
        }
        backoff = 0
    }
    /// Bounded: six automatic tries over about six minutes, then the text simply waits for the
    /// next app open or sync (never an endless loop against the server; owner, December 18, 2026).
    private func scheduleRetry() {
        let delays: [Double] = [5, 15, 30, 60, 120, 120]
        guard backoff < delays.count else { return }
        let delay = delays[backoff]
        backoff += 1
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.retry()
        }
    }
    /// False when formatting can't be reached right now (the text waits).
    @discardableResult private func format(_ id: UUID, holdForCook: Bool) async -> Bool {
        guard let item = item(id), !working.contains(id), item.draft == nil else { return true }
        guard RecipeImportConsent.acknowledged(scope: scope) else {
            update(id) { $0.formatsWithAI = false; if $0.stage != .ranking { $0.stage = .needsFix }; $0.message = RecipeIntakeCopy.declined }
            return true
        }
        working.insert(id); defer { working.remove(id) }
        do {
            let result = try await RecipePasteRequest.format(item.raw, dishTitle: item.dishName, acknowledged: true, request: importRequest)
            update(id) { entry in
                entry.draft = result.draft; entry.message = nil
                if entry.stage != .ranking { entry.stage = .formatted }
            }
            if !holdForCook { return true }
            if self.item(id)?.stage == .formatted { retry() }
            return true
        } catch is CancellationError { return false
        } catch let failure as RecipeImportFailure where RecipeIntakeCopy.isTemporary(failure) {
            update(id) { $0.message = RecipeIntakeCopy.waiting; if $0.stage != .ranking { $0.stage = .waiting } }
            if holdForCook { scheduleRetry() } else { alertFailure(id) }
            return false
        } catch {
            update(id) { entry in
                entry.message = RecipeIntakeCopy.failed; entry.formatFailed = true
                if entry.stage != .ranking { entry.stage = .needsFix }
            }
            if self.item(id)?.stage == .needsFix { announceFix(id) }
            // A hard failure while ranking still waits for the cook, then asks the owner to fix it.
            return true
        }
    }
    /// Saves the formatted Recipe to its Dish (title as formatted; the Dish keeps its own name).
    private func save(_ id: UUID) async -> Bool {
        guard let item = item(id), let draft = item.draft, let request, !working.contains(id) else { return true }
        working.insert(id); defer { working.remove(id) }
        var payload = SocialPayload(); payload.recipeID = item.recipeID; payload.recipeDishID = item.dishID
        var content = IngredientEntryDraft().prepared(draft)
        item.dishSource?.fill(&content); payload.recipe = content
        payload.visibility = item.isCopy != true && RecipeSharingPolicy.initiallyShared(nil) ? "friends" : "private"
        do {
            let recipe: Recipe
            do {
                if let copied = try await saveCopy(item, request: request) { recipe = copied }
                else { recipe = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "save", payload)) }
            }
            catch let error as PostgrestError where error.code == "PT422" {
                // Text that can't be shared still saves privately; the owner can change that in Edit.
                payload.visibility = "private"
                recipe = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "save", payload))
            }
            recipes[id] = recipe
            // Accepted automatically; the owner can review it anytime on the Dish's Recipe tab.
            update(id) { $0.stage = .reviewed; $0.message = nil }
            notice = Notice(text: RecipeIntakeCopy.added, failed: false)
            PostRecipeRecovery.recipeChanged()
            NotificationCenter.default.post(name: .socialContentChanged, object: nil)
            return true
        } catch is CancellationError { return false
        } catch let error as PostgrestError where error.code == "40001" || error.message.contains("already has a Recipe") {
            // The Dish got a Recipe another way: keep the text for the owner instead of retrying forever.
            update(id) { $0.stage = .needsFix; $0.message = RecipeIntakeCopy.failed }
            announceFix(id)
            return true
        } catch {
            update(id) { $0.message = RecipeIntakeCopy.waiting }
            return false
        }
    }
    /// Copies the tagger's Recipe with the server's credited copy, then puts it on the new Dish. Nil when there
    /// is nothing to copy from any more: the Recipe the ranker already saw is saved as their own instead.
    private func saveCopy(_ item: RecipeIntake, request: SocialRequest) async throws -> Recipe? {
        guard item.isCopy == true, let source = item.sourceRecipeID else { return nil }
        // The server copies only a Recipe its owner still shares, so a copy made now may be shared too.
        var sourceShared = false
        do { _ = try await request("recipes", "fork", SocialPayload(targetID: item.recipeID, confirmed: true, recipeID: source)); sourceShared = true }
        catch let error as PostgrestError where error.code == "42501" {
            // Unavailable to copy now, or already copied by an earlier try.
            guard (try? await RecipeService.recipe("get", id: item.recipeID, request: request))?.isOwner == true else { return nil }
        }
        let copy = try JSONDecoder().decode(Recipe.self, from: await request("recipes", "set_dish", SocialPayload(recipeID: item.recipeID, recipeDishID: item.dishID)))
        return sourceShared && RecipeSharingPolicy.initiallyShared(nil) ? try await share(copy, request: request) : copy
    }
    /// The server's copy starts private, which kept View Recipe off the ranker's post (owner report, December 29,
    /// 2026). It is shared like any Recipe added while ranking; text that can't be shared leaves it private.
    private func share(_ copy: Recipe, request: SocialRequest) async throws -> Recipe {
        guard copy.visibility != "friends" else { return copy }
        var payload = SocialPayload(); payload.recipeID = copy.id; payload.expectedRevision = copy.revision
        payload.recipe = copy.content; payload.visibility = "friends"
        do { return try JSONDecoder().decode(Recipe.self, from: await request("recipes", "save", payload)) }
        catch let error as PostgrestError where error.code == "PT422" { return copy }
    }
    private func update(_ id: UUID, _ change: (inout RecipeIntake) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index]); persist()
    }
    private func persist() {
        guard let root, let owner else { return }
        items = RecipeIntakeJournal.pruned(items)
        try? RecipeIntakeJournal(version: 1, accountID: owner, items: items).save(root: root)
    }
}

nonisolated enum RecipeIntakeCopy {
    static let placeholder = "Optional. Paste or type your Recipe any way, we’ll format it while you rank."
    /// Shown inside the empty box under the placeholder (owner, December 18, 2026: the note moved into the box with a tiny example).
    static let example = "Like: Simmer a can of crushed tomatoes with olive oil, garlic and basil for 20 minutes, then salt to taste."
    static let manualPlaceholder = "Optional. Type your ingredients and steps. After ranking you’ll finish it in the Recipe editor, no AI."
    static let waiting = "Your Recipe text is saved. We’ll finish formatting it shortly."
    static let failed = "Couldn’t format it, tap to fix."
    static let declined = "Your Recipe text is saved. Tap to finish it."
    static let added = "Recipe added. Review it anytime on the Dish’s Recipe tab."
    static let fixToast = "Couldn’t format your Recipe. Fix it on the Dish page."
    static let finishToast = "Your Recipe text is saved. Finish it on the Dish page."
    static let failureTitle = "Recipe didn’t format"
    static func failureMessage(_ dishName: String) -> String {
        "Your text for \(dishName) is saved. Tap Retry to try again now, or Cancel to finish it later from the Dish page."
    }
    static func isTemporary(_ failure: RecipeImportFailure) -> Bool {
        switch failure { case .network, .timeout, .rateLimited, .quota, .session, .configuration, .unavailable: true; default: false }
    }
}

private struct RecipeIntakeKey: EnvironmentKey { static let defaultValue: RecipeIntakeCoordinator? = nil }
extension EnvironmentValues {
    var recipeIntake: RecipeIntakeCoordinator? {
        get { self[RecipeIntakeKey.self] } set { self[RecipeIntakeKey.self] = newValue }
    }
}

/// One app-wide owner of Recipe box work, connected to the signed-in account's library like the shared-cooking
/// outbox; it retries when the app becomes active and after cooking sync commits.
struct RecipeIntakeHost: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.cookingMediaRoot) private var root
    @Environment(\.socialRequest) private var request
    @Environment(\.recipeImportRequest) private var importRequest
    @Environment(\.scoreMilestoneScope) private var scope
    @Environment(\.scenePhase) private var phase
    @Environment(\.sgReduceMotion) private var reduceMotion
    @State private var coordinator = RecipeIntakeCoordinator()
    func body(content: Content) -> some View {
        content.environment(\.recipeIntake, coordinator)
            .task(id: root) {
                guard let root, let request else { return }
                var owner = try? SyncJournal.binding(context)?.accountID
                #if DEBUG
                if owner == nil, DebugReviewConfiguration.current.socialReview {
                    owner = UUID(uuidString: "10000000-0000-0000-0000-000000000099")
                }
                #endif
                guard let owner else { return }
                connect(root: root, owner: owner, request: request)
                defer { coordinator.disconnect() }
                try? await Task.sleep(for: .seconds(31_536_000))
            }
            .onChange(of: phase) { _, next in if next == .active { coordinator.retry() } }
            .onReceive(NotificationCenter.default.publisher(for: .cookingSyncWorkCommitted)) { _ in coordinator.retry() }
            // A small confirmation wherever the owner is (same toast as "Dish posted").
            .overlay(alignment: .bottom) {
                if let notice = coordinator.notice {
                    SGToast(text: notice.text, systemImage: notice.failed ? "exclamationmark.circle" : "book", identifier: "recipe-intake-toast")
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .task(id: notice.id) {
                            try? await Task.sleep(for: .seconds(notice.failed ? 6 : 3.5))
                            coordinator.dismissNotice(notice.id)
                        }
                }
            }
            .animation(reduceMotion ? nil : SGTheme.Motion.standard, value: coordinator.notice?.id)
            .modifier(RecipeFormatFailureAlert(coordinator: coordinator, active: coordinator.resultsShowing == 0))
    }
    private func connect(root: URL, owner: UUID, request: @escaping SocialRequest) {
        var formatter: RecipeImportRequest?
        if let importRequest { formatter = { raw in try await importRequest(raw) } }
        coordinator.connect(root: root, owner: owner, request: request, importRequest: formatter, scope: scope)
    }
}

// MARK: - Views

/// The Recipe box in Rank a Dish: AI formatting first, with a quiet "Write it myself" option
/// (owner, December 18, 2026) that keeps the text as typed for the owner to finish in the Recipe editor.
struct RecipeIntakeField: View {
    @Binding var text: String
    var manual: Binding<Bool>? = nil
    private var writesItself: Bool { manual?.wrappedValue ?? false }
    var body: some View {
        VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    VStack(alignment: .leading, spacing: SGTheme.Space.xSmall) {
                        if writesItself { Text(RecipeIntakeCopy.manualPlaceholder) } else {
                            Text(RecipeIntakeCopy.placeholder)
                            Text(RecipeIntakeCopy.example).italic()
                        }
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 8).accessibilityHidden(true).allowsHitTesting(false)
                }
                TextEditor(text: $text).frame(minHeight: 120, maxHeight: 220).scrollContentBackground(.hidden)
                    .accessibilityLabel("Recipe, optional").accessibilityHint(writesItself ? RecipeIntakeCopy.manualPlaceholder : RecipeIntakeCopy.placeholder)
                    .accessibilityIdentifier("cook-recipe-text")
            }
            .font(SGTheme.TypeRole.body).sgField()
            if let manual {
                Button(manual.wrappedValue ? "Format it with AI instead" : "Write it myself instead") { manual.wrappedValue.toggle() }
                    .font(SGTheme.TypeRole.secondary).frame(minHeight: SGTheme.Size.minimumTap)
                    .accessibilityIdentifier("recipe-intake-manual")
            }
        }
    }
}

/// The one-time external-AI notice, shown the first time the Recipe box is used (same words as Paste Recipe).
struct RecipeIntakeConsentSheet: View {
    let allow: () -> Void
    let decline: () -> Void
    @State private var privacy = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SGTheme.Space.group) {
                    Text("Format your Recipe").font(SGTheme.TypeRole.headline)
                    Text("StayGrubby sends the Recipe text you entered through Supabase to Google Gemini, an external AI service, to format it. Google’s unpaid service may use text and responses to improve its products, and human reviewers may review them. Avoid confidential or personal information.")
                    Text("It’s added to the Dish when it’s ready; review it anytime on the Dish’s Recipe tab. Without this, your text is kept and you can finish it yourself.").foregroundStyle(.secondary)
                    Button("Continue") { allow() }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("recipe-intake-consent")
                    Button("Not Now") { decline() }.buttonStyle(SGButtonStyle()).accessibilityIdentifier("recipe-intake-decline")
                    Button("Privacy Policy") { privacy = true }.frame(minHeight: SGTheme.Size.minimumTap)
                }.padding(SGTheme.Space.readingMargin)
            }
            .background(SGTheme.ColorToken.background)
            .sheet(isPresented: $privacy) { PrivacyPolicyView() }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The compact review card: after the ranking result, and as the Review Recipe nudge on the Dish page.
struct RecipeIntakeCard: View {
    let id: UUID
    /// On the Dish page the card is the Review Recipe nudge.
    var onDishPage = false
    @Environment(\.recipeIntake) private var intake
    @State private var editing: RecipeEditing?
    @State private var opening = false
    private struct RecipeEditing: Identifiable { let id = UUID(); var recipe: Recipe?; var draft: RecipeImportResult? }
    var body: some View {
        if let intake, let item = intake.item(id), item.stage != .reviewed {
            content(item, working: intake.working.contains(id))
                .padding(SGTheme.Space.medium).sgCard()
                .accessibilityElement(children: .contain).accessibilityIdentifier("recipe-intake-card")
                .sheet(item: $editing) { edit in
                    if let recipe = edit.recipe {
                        RecipeEditor(recipe: recipe) { intake.finished(id, recipe: $0) }
                    } else if let draft = edit.draft {
                        RecipeEditor(dishID: item.dishID, draft: draft.draft, importReview: .init(raw: item.raw, warnings: draft.warnings)) { intake.finished(id, recipe: $0) }
                    }
                }
        }
    }
    @ViewBuilder private func content(_ item: RecipeIntake, working: Bool) -> some View {
        switch item.stage {
        case .saved:
            VStack(alignment: .leading, spacing: SGTheme.Space.small) {
                SGEyebrow(text: onDishPage ? "Review Recipe" : "Your Recipe")
                Text(item.title).font(SGTheme.TypeRole.headline).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("recipe-intake-title")
                Text(summary(item)).font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary).accessibilityIdentifier("recipe-intake-summary")
                HStack(spacing: SGTheme.Space.small) {
                    Button("Edit") { Task { await edit(item) } }.buttonStyle(SGButtonStyle()).disabled(opening).accessibilityIdentifier("recipe-intake-edit")
                    Button("Looks good") { intake?.markReviewed(id) }.buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("recipe-intake-looks-good")
                }
            }
        case .needsFix:
            Button { editing = .init(draft: intake?.fixDraft(item)) } label: {
                Label(item.message ?? RecipeIntakeCopy.failed, systemImage: "exclamationmark.circle")
                    .font(SGTheme.TypeRole.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: SGTheme.Size.minimumTap, alignment: .leading)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(SGTheme.ColorToken.accent).accessibilityIdentifier("recipe-intake-fix")
        case .waiting where !working:
            Label(item.message ?? RecipeIntakeCopy.waiting, systemImage: "wifi.slash").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("recipe-intake-waiting")
        default:
            HStack(spacing: SGTheme.Space.small) {
                ProgressView()
                Text("Formatting your Recipe…").font(SGTheme.TypeRole.secondary).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("recipe-intake-progress")
        }
    }
    private func summary(_ item: RecipeIntake) -> String {
        [item.servings.map { "Serves \($0)" },
         item.ingredientCount == 1 ? "1 ingredient" : "\(item.ingredientCount) ingredients",
         item.stepCount == 1 ? "1 step" : "\(item.stepCount) steps"].compactMap { $0 }.joined(separator: " · ")
    }
    private func edit(_ item: RecipeIntake) async {
        opening = true; defer { opening = false }
        if let recipe = await intake?.loadRecipe(item) { editing = .init(recipe: recipe) }
    }
}

/// The same small confirmations ("Dish posted", "Recipe added"), drawn inside the ranking result too: the
/// app-wide toasts sit under the result sheet, so without this the owner would never see them there.
struct BackgroundWorkToasts: ViewModifier {
    @Environment(\.socialPublication) private var publication
    @Environment(\.recipeIntake) private var intake
    @Environment(\.sgReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                VStack(spacing: SGTheme.Space.xSmall) {
                    if let notice = publication?.notice {
                        Group {
                            switch notice.kind {
                            case .posted: SGToast(text: "Dish posted", systemImage: "checkmark.circle", identifier: "result-toast-posted")
                            case .notPosted:
                                SGToast(text: "Not posted", actionTitle: "Retry", actionIdentifier: "result-toast-retry",
                                        identifier: "result-toast-not-posted") { publication?.retryByUser(notice.itemID) }
                            }
                        }
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                    if let notice = intake?.notice {
                        SGToast(text: notice.text, systemImage: notice.failed ? "exclamationmark.circle" : "book", identifier: "result-toast-recipe")
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                }
                // At the top, so it never covers the result's Share and Done buttons.
                .padding(.top, SGTheme.Space.xSmall)
            }
            .animation(reduceMotion ? nil : SGTheme.Motion.standard, value: publication?.notice?.id)
            .animation(reduceMotion ? nil : SGTheme.Motion.standard, value: intake?.notice?.id)
            .onAppear { intake?.resultAppeared() }
            .onDisappear { intake?.resultDisappeared() }
            .modifier(RecipeFormatFailureAlert(coordinator: intake, active: true))
    }
}

/// "Recipe didn’t format" with Retry / Cancel (owner, December 18, 2026). Cancel keeps the text for the
/// Dish page; Retry formats again now. Drawn by the app and by the ranking result, whichever is on top.
struct RecipeFormatFailureAlert: ViewModifier {
    let coordinator: RecipeIntakeCoordinator?
    let active: Bool
    func body(content: Content) -> some View {
        let id = coordinator?.failure
        content.alert(RecipeIntakeCopy.failureTitle, isPresented: Binding(get: { active && id != nil }, set: { if !$0 { coordinator?.dismissFailure() } })) {
            Button("Retry") { if let id { coordinator?.retryFormatting(id) } }.accessibilityIdentifier("recipe-format-retry")
            Button("Cancel", role: .cancel) { coordinator?.dismissFailure() }.accessibilityIdentifier("recipe-format-cancel")
        } message: {
            Text(RecipeIntakeCopy.failureMessage(id.flatMap { coordinator?.item($0)?.dishName } ?? "this Dish"))
        }
    }
}
