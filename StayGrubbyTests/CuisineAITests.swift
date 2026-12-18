import Foundation
import Testing
@testable import StayGrubby

@MainActor @Suite(.serialized) struct CuisineAITests {
    private func store() -> (CuisineAI, UserDefaults) {
        let defaults = UserDefaults(suiteName: "cuisine-ai-\(UUID().uuidString)")!
        return (CuisineAI(defaults: defaults), defaults)
    }

    @Test func nothingIsSentWithoutConsentOrScope() async {
        let (ai, _) = store()
        var calls = 0
        let request: CuisineClassifyRequest = { names in calls += 1; return names.map { _ in ["Italian"] } }
        await ai.classify(["Pasta"], request: request)                    // No scope.
        ai.activate(scope: "account.\(UUID().uuidString.lowercased())")
        #expect(ai.pending(["Pasta"]).isEmpty)                    // Not consented.
        await ai.classify(["Pasta"], request: request)
        ai.activate(scope: "guest")                                        // Not an account scope.
        #expect(ai.scope == nil)
        #expect(calls == 0)
    }

    @Test func classifiesUnknownNamesInBatchesAndCachesPerAccount() async {
        let (ai, defaults) = store()
        let scope = "account.\(UUID().uuidString.lowercased())"
        ai.activate(scope: scope); ai.turnOn()
        let pending = ai.pending(["Pasta alla Norma", "pasta  alla norma", "Lasagna", "Korean Tacos"])
        #expect(pending == ["Pasta alla Norma", "Lasagna", "Korean Tacos"])   // Lasagna too, even with a user Cuisine.
        var batches: [[String]] = []
        await ai.classify(pending + (0..<60).map { "Dish \($0)" }, request: { names in
            batches.append(names); return names.map { $0 == "Korean Tacos" ? ["Korean", "Mexican", "Martian"] : $0.hasPrefix("Pasta") ? ["Italian"] : [] }
        })
        #expect(batches.map(\.count) == [50, 13])
        #expect(ai.cuisines(for: "PASTA ALLA NORMA")?.map(\.id) == ["italian"])
        #expect(ai.cuisines(for: "Korean Tacos")?.map(\.id) == ["korean", "mexican"])
        #expect(ai.cuisines(for: "Dish 3") == nil)                          // Answered, but nothing to tell.
        #expect(ai.pending(["Dish 3"]).isEmpty)                    // Not asked again.
        let reopened = CuisineAI(defaults: defaults); reopened.activate(scope: scope)
        #expect(reopened.isConsented && reopened.cuisines(for: "Korean Tacos") != nil)
        reopened.activate(scope: "account.\(UUID().uuidString.lowercased())")
        #expect(!reopened.isConsented && reopened.cuisines(for: "Korean Tacos") == nil)   // Other account isolated.
    }

    @Test func failureStopsThePassAndCoolsDown() async {
        let (ai, _) = store()
        ai.activate(scope: "account.\(UUID().uuidString.lowercased())"); ai.turnOn()
        var calls = 0
        let failing: CuisineClassifyRequest = { _ in calls += 1; throw URLError(.notConnectedToInternet) }
        await ai.classify((0..<120).map { "Dish \($0)" }, request: failing)
        await ai.classify(["Pasta"], request: failing)
        #expect(calls == 1)
        #expect(!ai.isWorking)
    }

    @Test func turnOffForgetsResultsAndConsent() async {
        let (ai, defaults) = store()
        let scope = "account.\(UUID().uuidString.lowercased())"
        ai.activate(scope: scope); ai.turnOn()
        await ai.classify(["Pho"], request: { $0.map { _ in ["Vietnamese"] } })
        ai.turnOff()
        #expect(!ai.isConsented && ai.cuisines(for: "Pho") == nil)
        #expect(defaults.object(forKey: CuisineAI.resultsKey(scope)) == nil && defaults.object(forKey: CuisineAI.consentKey(scope)) == nil)
    }

    @Test func accountDeletionRemovesStoredData() {
        let defaults = UserDefaults(suiteName: "cuisine-ai-\(UUID().uuidString)")!
        let id = UUID(), scope = "account.\(id.uuidString.lowercased())"
        defaults.set(true, forKey: CuisineAI.consentKey(scope)); defaults.set(["pho": ["vietnamese"]], forKey: CuisineAI.resultsKey(scope))
        defaults.set(["pho": ["vietnamese"]], forKey: "staygrubby.cuisine-ai-results.v1.\(scope)")
        CuisineAI.removeStoredData(accountID: id, defaults: defaults)
        #expect(defaults.object(forKey: CuisineAI.consentKey(scope)) == nil && defaults.object(forKey: CuisineAI.resultsKey(scope)) == nil)
        #expect(defaults.object(forKey: "staygrubby.cuisine-ai-results.v1.\(scope)") == nil)
    }

    @Test func serverTaxonomyMatchesTheAppCatalog() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("supabase/functions/cuisine-classify/taxonomy.ts")
        let text = try String(contentsOf: file, encoding: .utf8)
        let quoted = CuisineCatalog.predefined.map { "\"\($0.label)\"" }.joined(separator: ", ")
        #expect(text.contains("[\(quoted)]"))
    }

    @Test func upgradeForgetsVersionOneResultsButKeepsConsent() {
        let defaults = UserDefaults(suiteName: "cuisine-ai-\(UUID().uuidString)")!
        let scope = "account.\(UUID().uuidString.lowercased())"
        defaults.set(true, forKey: CuisineAI.consentKey(scope))
        defaults.set(["tuna tostada": [String]()], forKey: "staygrubby.cuisine-ai-results.v1.\(scope)")
        let ai = CuisineAI(defaults: defaults); ai.activate(scope: scope)
        #expect(ai.isConsented && ai.pending(["Tuna Tostada"]) == ["Tuna Tostada"])   // Asked again with the wider prompt.
        #expect(defaults.object(forKey: "staygrubby.cuisine-ai-results.v1.\(scope)") == nil)
    }

    @Test func precedenceIsUserThenAIThenLexicon() {
        let shared = CuisineAI.shared
        defer { shared.setForTesting(scope: nil, consented: false, results: [:]) }
        shared.setForTesting(scope: "account.test", consented: true, results: ["french toast": ["american"], "zzq stew": ["korean"], "fish tacos": []])
        #expect(CuisineInference.filterCuisines(name: "French Toast", saved: nil).map(\.id) == ["american"])          // AI over lexicon.
        #expect(CuisineInference.filterCuisines(name: "French Toast", saved: CuisineCatalog.resolve("Greek")).map(\.id) == ["greek", "american"])  // User's first, AI adds.
        #expect(CuisineInference.filterCuisines(name: "French Toast", saved: CuisineCatalog.resolve("American")).map(\.id) == ["american"])     // No duplicates.
        #expect(CuisineInference.filterCuisines(name: "Fish Tacos", saved: CuisineCatalog.resolve("Greek")).map(\.id) == ["greek"])            // Lexicon never adds to a user's choice.
        #expect(CuisineInference.filterCuisines(name: "Kugel", saved: Cuisine(id: "custom:jewish", label: "Jewish")).map(\.id) == ["jewish"])  // Old custom → catalog.
        #expect(CuisineInference.filterCuisines(name: "ZZQ Stew", saved: nil).map(\.id) == ["korean"])
        #expect(CuisineInference.filterCuisines(name: "Fish Tacos", saved: nil).map(\.id) == ["mexican"])             // AI unsure → lexicon.
        #expect(CuisineInference.editorSuggestions(for: "ZZQ Stew").map(\.id) == ["korean"])
        shared.setForTesting(scope: "account.test", consented: false, results: ["zzq stew": ["korean"]])
        #expect(CuisineInference.filterCuisines(name: "ZZQ Stew", saved: nil).isEmpty)                               // Off → ignored.
    }
}
