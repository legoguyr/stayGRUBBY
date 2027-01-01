import Foundation
import Supabase

@MainActor protocol RecipeImportBackend: AccountBackend { func importRecipeText(_ raw: String) async throws -> Data }
@MainActor protocol ComponentAIBackend: AccountBackend { func askComponentAI(_ ask: ComponentAsk) async throws -> Data }
/// `recipe-import` request. Without a mode it is Paste Recipe; absent keys are not sent.
private nonisolated struct RecipeImportInput: Encodable, Sendable {
    let text: String
    var mode: String? = nil
    var candidates: [ComponentCandidate]? = nil
    var cloudConsent = true
    var contractVersion = 4
}
extension SupabaseAccountBackend: ComponentAIBackend {
    func askComponentAI(_ ask: ComponentAsk) async throws -> Data {
        switch ask {
        case .name(let text): try await invokeRecipeImport(.init(text: text, mode: "name"))
        case .combine(let text): try await invokeRecipeImport(.init(text: text, mode: "combine"))
        case .ideas(let text, let candidates): try await invokeRecipeImport(.init(text: text, mode: "ideas", candidates: candidates))
        }
    }
}
extension SupabaseAccountBackend: RecipeImportBackend {
    func importRecipeText(_ raw: String) async throws -> Data { try await invokeRecipeImport(.init(text: raw)) }
    private func invokeRecipeImport(_ input: RecipeImportInput) async throws -> Data {
        #if DEBUG
        RecipeIntelligenceDiagnostics.shared.sessionValid = client.auth.currentSession.map { !$0.isExpired }
        RecipeIntelligenceDiagnostics.shared.stage = "edge_function"
        #endif
        guard let user = client.auth.currentSession?.user.id else { throw RecipeImportFailure.session }
        let result: Data
        do {
            result = try await client.functions.invoke("recipe-import", options: FunctionInvokeOptions(body: input), decode: { data, response in
                #if DEBUG
                let configured = response.value(forHTTPHeaderField: "x-recipe-configured").map { $0 == "true" }
                Task { @MainActor in RecipeIntelligenceDiagnostics.shared.response(status: response.statusCode, configured: configured) }
                #endif
                return data
            })
        } catch FunctionsError.httpError(let code, let data) {
            #if DEBUG
            RecipeIntelligenceDiagnostics.shared.response(status: code, data: data)
            #endif
            throw RecipeImportFailure.server(status: code, data: data)
        } catch is CancellationError { throw CancellationError() }
        catch {
            try Task.checkCancellation()
            #if DEBUG
            RecipeIntelligenceDiagnostics.shared.result = "network"
            #endif
            throw RecipeImportFailure.network
        }
        try Task.checkCancellation()
        guard client.auth.currentSession?.user.id == user else { throw AccountFoundationError.identityChanged }
        return result
    }
}

@MainActor protocol CuisineClassifyBackend: AccountBackend { func classifyCuisines(_ names: [String]) async throws -> [[String]] }
extension SupabaseAccountBackend: CuisineClassifyBackend {
    /// Opt-in AI cuisine sorting: sends Dish names only (see `CuisineAI`).
    func classifyCuisines(_ names: [String]) async throws -> [[String]] {
        guard let user = client.auth.currentSession?.user.id else { throw RecipeImportFailure.session }
        struct Input: Encodable { let names: [String]; let cloudConsent = true }
        struct Output: Decodable { let cuisines: [[String]] }
        let output: Output = try await client.functions.invoke("cuisine-classify", options: FunctionInvokeOptions(body: Input(names: names)))
        try Task.checkCancellation()
        guard client.auth.currentSession?.user.id == user else { throw AccountFoundationError.identityChanged }
        return output.cuisines
    }
}
