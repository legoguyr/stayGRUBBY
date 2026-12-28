#if DEBUG
import Foundation

/// Review presentation and media are permitted only for an explicit isolated store.
/// This never writes defaults or changes the device's accessibility preferences.
nonisolated struct DebugReviewConfiguration {
    static let current = Self(arguments: ProcessInfo.processInfo.arguments,
                              environment: ProcessInfo.processInfo.environment)
    let storeID: UUID?
    let light: Bool
    let dark: Bool
    let reduceMotion: Bool
    let largeType: Bool
    let developmentPersona: Bool
    let socialReview: Bool
    let discoveryFixture: Bool
    let comparisonMode: String?
    let sharingMode: String?
    let scoreUnlockCount: Int?
    /// Server feature flags simulated for an isolated review store (`--feature-flag <key>`, repeatable).
    let featureFlags: Set<String>
    /// `--start-grub-rank`: open on Grub Rank instead of The Pass, for UI tests about Grub Rank.
    let startsOnGrubRank: Bool

    init(arguments: [String], environment: [String: String] = [:]) {
        var token = environment["GRUB_TEST_STORE"]
        if let index = arguments.firstIndex(of: "--ui-test-store") {
            token = arguments.indices.contains(index + 1) ? arguments[index + 1] : nil
        }
        storeID = token.flatMap(UUID.init(uuidString:))
        let isolated = storeID != nil
        light = isolated && arguments.contains("--test-light")
        dark = isolated && arguments.contains("--test-dark")
        reduceMotion = isolated && arguments.contains("--test-reduce-motion")
        largeType = isolated && arguments.contains("--test-large-type")
        developmentPersona = isolated && arguments.contains("--development-persona")
        socialReview = isolated && (developmentPersona || arguments.contains("--social-review"))
        discoveryFixture = isolated && arguments.contains("--discovery-fixture")
        if isolated, let index = arguments.firstIndex(of: "--comparison-fixture"),
           arguments.indices.contains(index + 1), ["11", "10", "01", "00"].contains(arguments[index + 1]) {
            comparisonMode = arguments[index + 1]
        } else { comparisonMode = nil }
        if isolated, let index = arguments.firstIndex(of: "--sharing-fixture"),
           arguments.indices.contains(index + 1),
           ["photo", "plain", "fallback", "long", "result", "detail", "new-leader"].contains(arguments[index + 1]) {
            sharingMode = arguments[index + 1]
        } else { sharingMode = nil }
        if isolated, let index = arguments.firstIndex(of: "--score-unlock-fixture"),
           arguments.indices.contains(index + 1), let count = Int(arguments[index + 1]),
           [0, 1, ScoreUnlockPolicy.requiredRankedEntryCount - 1, ScoreUnlockPolicy.requiredRankedEntryCount,
            ScoreUnlockPolicy.requiredRankedEntryCount + 2].contains(count) {
            scoreUnlockCount = count
        } else { scoreUnlockCount = nil }
        startsOnGrubRank = isolated && arguments.contains("--start-grub-rank")
        featureFlags = isolated ? Set(arguments.indices.dropLast().filter { arguments[$0] == "--feature-flag" }.map { arguments[$0 + 1] }) : []
    }

    func storeURL(in temporaryDirectory: URL) -> URL? {
        storeID.map { temporaryDirectory.appendingPathComponent("ui-test-\($0.uuidString)\(developmentPersona ? "-persona" : "").store") }
    }

    func mediaRoot(in temporaryDirectory: URL) -> URL? {
        storeID.map { temporaryDirectory.appendingPathComponent("ui-test-\($0.uuidString)\(developmentPersona ? "-persona" : "")-media", isDirectory: true) }
    }
}
#endif
