import SwiftUI

/// First-time tutorial (Build 7; UI_ARCHITECTURE §14). Content is plain data so the same pages, copy and
/// illustrations can be reused for the website, Instagram and App Store screenshots (render any page's
/// `TutorialIllustration` with `ImageRenderer`). Nothing here reads or writes the library, ranks anything
/// or makes a request: every name and score below is illustrative.
nonisolated enum TutorialPage: Int, CaseIterable, Identifiable, Sendable {
    /// The four main things, in tab order (owner steer, December 18, 2026): The Pass, ranking a Dish,
    /// Recipes (the one Recipe box) and Sous Chefs.
    case thePass, ranking, recipes, sousChefs

    var id: Int { rawValue }
    var eyebrow: String {
        switch self {
        case .thePass: "The Pass"
        case .ranking: "Grub Rank"
        case .recipes: "Recipes"
        case .sousChefs: "Sous Chefs"
        }
    }
    var title: String {
        switch self {
        case .thePass: "Fresh off The Pass."
        case .ranking: "This or that?"
        case .recipes: "One box. Any Recipe."
        case .sousChefs: "Bring your Sous Chefs."
        }
    }
    var message: String {
        switch self {
        case .thePass:
            "The Pass shows what your Sous Chefs are cooking. Post a cook you’re proud of and they can Give Hands 🙌 and comment."
        case .ranking:
            "Rank a Dish by picking between two things you’ve made. No stars, no sliders. Your picks build your Grub Rank, and your top three are your Signature Dishes."
        case .recipes:
            "Paste or type your Recipe in one box, any way you like. Even a quick paragraph works. We turn it into ingredients and steps for you to check."
        case .sousChefs:
            "Find friends by their @username and send a Request. Once you’re Sous Chefs, their cooks land on The Pass, and you can Tag a Sous Chef 🧑‍🍳 when you cook together."
        }
    }
    /// VoiceOver description of the illustration (the copy above stays the primary explanation).
    var illustrationLabel: String {
        switch self {
        case .thePass: "Example: a Sous Chef’s Herb-Crusted Rack of Lamb on The Pass, getting Hands."
        case .ranking: "Example: Mushroom Risotto or Pan-Seared Duck Breast. One is chosen."
        case .recipes: "Example: a simple tomato sauce typed as one paragraph in the Recipe box, turned into a Recipe with \(Self.exampleRecipeSummary)."
        case .sousChefs: "Example: sending a Request to @maya, becoming Sous Chefs, then tagging her on a cook."
        }
    }
    var isLast: Bool { self == Self.allCases.last }

    /// The Recipes page shows what you can write in the Recipe box: one plain paragraph.
    static let exampleRecipeText = "Warm some olive oil, add 3 sliced garlic cloves for a minute, then a 28 oz can of crushed tomatoes, a pinch of salt and chili flakes. Simmer 20 minutes and finish with torn basil."
    static let exampleRecipeTitle = "Simple Tomato Sauce"
    static let exampleRecipeSummary = "6 ingredients · 4 steps"
}

/// Once per account (Build 7). A genuinely new account (setup required: no cooks, no username) is marked
/// `pending` when setup begins and sees the kitchen tour right after it; closing the app mid-tour resumes the
/// tour, never setup. Every other account is marked `done` the first time it is evaluated, so existing
/// users bypass it automatically and session restoration never shows it. Replay lives in Settings and
/// records nothing. On-device only: no request, no library writes.
nonisolated enum FirstRunTutorial {
    enum State: Int { case undecided, pending, done }
    static let version = 1
    static func key(_ scope: String) -> String { "staygrubby.tutorial.v\(version).\(scope)" }
    static func state(_ scope: String, defaults: UserDefaults = .standard) -> State {
        State(rawValue: defaults.integer(forKey: key(scope))) ?? .undecided
    }
    static func isPending(_ scope: String, defaults: UserDefaults = .standard) -> Bool { state(scope, defaults: defaults) == .pending }
    /// A new account starting required setup.
    static func begin(_ scope: String, defaults: UserDefaults = .standard) {
        if state(scope, defaults: defaults) == .undecided { defaults.set(State.pending.rawValue, forKey: key(scope)) }
    }
    /// An existing account: never shown (keeps a pending tour of an interrupted new account).
    static func bypass(_ scope: String, defaults: UserDefaults = .standard) {
        if state(scope, defaults: defaults) == .undecided { complete(scope, defaults: defaults) }
    }
    /// Get Started or Skip.
    static func complete(_ scope: String, defaults: UserDefaults = .standard) { defaults.set(State.done.rawValue, forKey: key(scope)) }
}
