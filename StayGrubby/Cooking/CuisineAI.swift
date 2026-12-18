import Foundation
import Observation
import SwiftUI

/// Opt-in AI cuisine sorting (owner request, December 13, 2026).
///
/// With the user's consent, the names of cooked Dishes are sent in small batches to the authenticated
/// `cuisine-classify` Edge Function (Google Gemini) and the catalog cuisines it returns (up to three per
/// Dish) are cached on this device for the account. Only Dish names are sent: never photos, notes,
/// Recipes, ranks or scores. Results are suggestions: they never overwrite or get saved as the Dish's
/// Cuisine. A Dish counts under the user's Cuisine plus these AI cuisines (December 17, 2026); with no
/// user Cuisine, under the AI cuisines, else the on-device lexicon.
@MainActor @Observable final class CuisineAI {
    static let shared = CuisineAI()
    static let batchSize = 50
    static let maximumCachedNames = 3000
    /// After a failure, wait before trying again; no retry loops.
    static let failureCooldown: TimeInterval = 10 * 60

    private(set) var scope: String?
    private(set) var isConsented = false
    private(set) var isWorking = false
    /// Normalized Dish name → catalog Cuisine IDs (empty when the model could not tell).
    private(set) var results: [String: [String]] = [:]
    @ObservationIgnored private var lastFailure: Date?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    // MARK: Per-account storage (UserDefaults, removed with the account and on Turn Off)
    nonisolated static func consentKey(_ scope: String) -> String { "staygrubby.cuisine-ai-consent.v1.\(scope)" }
    /// v2 (December 17, 2026): wider catalog and prompt, so every name is asked again once.
    nonisolated static func resultsKey(_ scope: String) -> String { "staygrubby.cuisine-ai-results.v2.\(scope)" }
    nonisolated static func legacyResultsKeys(_ scope: String) -> [String] { ["staygrubby.cuisine-ai-results.v1.\(scope)"] }
    nonisolated static func validScope(_ scope: String?) -> String? {
        guard let scope, scope.hasPrefix("account.") || scope.hasPrefix("development.") else { return nil }
        return scope
    }
    /// Called with local account data deletion.
    nonisolated static func removeStoredData(accountID: UUID, defaults: UserDefaults = .standard) {
        let scope = "account.\(accountID.uuidString.lowercased())"
        defaults.removeObject(forKey: consentKey(scope)); defaults.removeObject(forKey: resultsKey(scope))
        legacyResultsKeys(scope).forEach(defaults.removeObject(forKey:))
    }

    func activate(scope newScope: String?) {
        let valid = Self.validScope(newScope)
        guard valid != scope else { return }
        scope = valid; lastFailure = nil; isWorking = false
        guard let valid else { isConsented = false; results = [:]; return }
        isConsented = defaults.bool(forKey: Self.consentKey(valid))
        Self.legacyResultsKeys(valid).forEach(defaults.removeObject(forKey:))
        results = (defaults.dictionary(forKey: Self.resultsKey(valid)) as? [String: [String]]) ?? [:]
    }
    func turnOn() {
        guard let scope else { return }
        defaults.set(true, forKey: Self.consentKey(scope)); isConsented = true; lastFailure = nil
    }
    func turnOff() {
        guard let scope else { return }
        defaults.removeObject(forKey: Self.consentKey(scope)); defaults.removeObject(forKey: Self.resultsKey(scope))
        Self.legacyResultsKeys(scope).forEach(defaults.removeObject(forKey:))
        isConsented = false; results = [:]
    }

    static func key(_ name: String) -> String { CuisineCatalog.key(name).lowercased() }

    /// The AI's catalog cuisines for a Dish name, or nil when it has none (not asked or could not tell).
    func cuisines(for name: String) -> [Cuisine]? {
        guard isConsented, let ids = results[Self.key(name)], !ids.isEmpty else { return nil }
        let found = ids.compactMap { id in CuisineCatalog.predefined.first { $0.id == id } }
        return found.isEmpty ? nil : found
    }

    /// Names still to classify: consented and not already answered. Dishes with a user Cuisine are
    /// included too, so they can also count under the other cuisines they belong to.
    func pending(_ names: [String]) -> [String] {
        guard isConsented else { return [] }
        var seen = Set<String>()
        return names.compactMap { name in
            let key = Self.key(name)
            guard !key.isEmpty, results[key] == nil, seen.insert(key).inserted else { return nil }
            let clean = name.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : String($0) }.joined()
            return String(clean.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        }
    }

    /// Classifies pending names in batches. Any failure stops this pass and starts the cooldown;
    /// the lexicon keeps working meanwhile.
    func classify(_ names: [String], request: CuisineClassifyRequest?) async {
        guard let request, let scope, isConsented, !isWorking, !names.isEmpty else { return }
        if let lastFailure, Date().timeIntervalSince(lastFailure) < Self.failureCooldown { return }
        isWorking = true; defer { if self.scope == scope { isWorking = false } }
        for start in stride(from: 0, to: names.count, by: Self.batchSize) {
            let batch = Array(names[start..<min(start + Self.batchSize, names.count)])
            do {
                let labels = try await request(batch)
                guard self.scope == scope, isConsented, labels.count == batch.count else { return }
                for (name, row) in zip(batch, labels) {
                    results[Self.key(name)] = row.compactMap { label in CuisineCatalog.predefined.first { $0.label == label }?.id }
                }
                save(scope)
            } catch {
                if self.scope == scope { lastFailure = Date() }
                return
            }
        }
    }
    private func save(_ scope: String) {
        if results.count > Self.maximumCachedNames {
            results = Dictionary(uniqueKeysWithValues: results.prefix(Self.maximumCachedNames).map { ($0.key, $0.value) })
        }
        defaults.set(results, forKey: Self.resultsKey(scope))
    }

    #if DEBUG
    func setForTesting(scope: String?, consented: Bool, results: [String: [String]]) {
        self.scope = scope; isConsented = consented; self.results = results; lastFailure = nil; isWorking = false
    }
    #endif
}

typealias CuisineClassifyRequest = @MainActor @Sendable ([String]) async throws -> [[String]]
private struct CuisineClassifyRequestKey: EnvironmentKey { static let defaultValue: CuisineClassifyRequest? = nil }
extension EnvironmentValues {
    var cuisineClassifyRequest: CuisineClassifyRequest? {
        get { self[CuisineClassifyRequestKey.self] }
        set { self[CuisineClassifyRequestKey.self] = newValue }
    }
}

/// Runs AI cuisine sorting for the Dishes on screen when the user has turned it on.
struct CuisineAIRefresh: ViewModifier {
    let dishes: [Dish]
    @Environment(\.scoreMilestoneScope) private var scope
    @Environment(\.cuisineClassifyRequest) private var request
    private var ai: CuisineAI { .shared }
    func body(content: Content) -> some View {
        let pending = ai.pending(dishes.filter { !$0.attempts.isEmpty }.map(\.name))
        content
            .task(id: scope) { ai.activate(scope: scope) }
            .task(id: pending) { await ai.classify(pending, request: request) }
    }
}
