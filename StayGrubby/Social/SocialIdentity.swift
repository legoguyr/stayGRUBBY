import Foundation

nonisolated struct SocialIdentity: Codable, Equatable, Sendable {
    var displayName: String
    var username: String?
    var discoverable: Bool
    var avatarPath: String? = nil
    var automaticallyShareNewDishes: Bool? = nil
    /// Who can open what you share (public sharing, December 13, 2026): "public" (anyone signed in, through
    /// a link or your Kitchen; The Pass stays Sous Chefs only) or "sous_chefs". Nil from an older backend.
    var shareAudience: String? = nil
    /// Public: the cooks and Recipes you share open for anyone signed in. Search is separate: every profile
    /// is findable by username (owner decision, December 13, 2026); only blocks hide someone.
    var isPublic: Bool { shareAudience != "sous_chefs" }
    var sharingDefault: Bool { isConfigured && automaticallyShareNewDishes == true }
    var isConfigured: Bool { username != nil }
    var handle: String { username.map { "@" + $0 } ?? "Choose a username" }
}

nonisolated enum SocialIdentityRules {
    static func name(_ value: String) -> String { value.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    static func username(_ value: String) -> String {
        var result = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if result.hasPrefix("@") { result.removeFirst() }
        return result
    }
    static let reserved: Set<String> = ["staygrubby", "staygrubbyapp", "admin", "administrator", "support", "privacy", "help", "moderator", "system", "official", "staygrubbysupport"]
    static func valid(name value: String, username handle: String) -> Bool {
        let clean = name(value), user = username(handle)
        return (1...50).contains(clean.unicodeScalars.count) && !clean.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
            && (3...24).contains(user.count) && user.range(of: "^[a-z0-9]+(_[a-z0-9]+)*$", options: .regularExpression) != nil
            && !reserved.contains(user.replacingOccurrences(of: "_", with: ""))
    }
}

/// Social payloads never contain the private CookingGraph or credentials.
nonisolated struct SocialPayload: Codable, Sendable {
    var displayName: String?
    var username: String?
    var discoverable: Bool?
    var peerID: UUID?
    var query: String?
    var afterUsername: String?
    var targetType: String?
    var targetID: UUID?
    var reason: String?
    var context: String?
    var postID: UUID?
    var attemptID: UUID?
    var previousAttemptID: UUID?
    var expectedRevision: Int?
    var confirmed: Bool?
    var includePhoto: Bool?
    var beforeTime: Double?
    var beforeID: UUID?
    var order: String?
    var beforeScore: Double?
    /// Discover: the first page's moment (epoch seconds), the page offset, and Recipe kind (recipe | component).
    var asOf: Double?
    var offset: Int?
    var kind: String?
    var commentID: UUID?
    var body: String?
    var assetID: UUID?
    var avatarPath: String?
    var automaticallyShareNewDishes: Bool?
    var shareAudience: String?
    var eventID: UUID?
    var originID: UUID?
    var participantIDs: [UUID]?
    /// Tagging: the owner saw that everything but Private Notes fills in for the people tagged.
    var shareDetails: Bool?
    var selectionToken: String?
    var includeAttribution: Bool?
    var dishID: UUID?
    var course: String?
    var cuisine: String?
    var recipeID: UUID?
    var sourceRevision: Int?
    var photoHash: String?
    var photoBytes: Int?
    var removeRecipePhoto: Bool?
    var recipe: RecipeContent?
    var visibility: String?
    var postDescription: String?
    var omitScore: Bool?
    var includeRankSnapshot: Bool?
    var includeRecipe: Bool?
    /// D1 Set as Main compare-and-swap value; nil means no explicit Main was chosen.
    var expectedMainID: UUID?
    /// The Dish identity a Recipe belongs to (`recipes.dish_id`).
    var recipeDishID: UUID?
    /// Staff moderation (`api.moderation_review`): report, decision and queue cursor. `afterTime` is the
    /// server's own `createdAt` text, sent back unchanged so the cursor keeps full precision.
    var reportID: UUID?
    var decision: String?
    var afterID: UUID?
    var afterTime: String?
    /// `recipes.components`: only Components that share a word with `query`.
    var match: Bool?
}

/// Sets who can open shared posts and Recipes (`social_identity audience`): Public or Sous Chefs only.
/// It never hides the profile from search: every profile is findable by username (owner decision,
/// December 13, 2026), so the identity save always sends `discoverable = true`.
@MainActor enum SocialAudience {
    static func apply(public isPublic: Bool, displayName: String, username: String, request: SocialRequest) async throws -> SocialIdentity {
        _ = try await request("social_identity", "save", .init(displayName: displayName, username: username, discoverable: true))
        let saved = try JSONDecoder().decode(SocialIdentity.self, from: await request("social_identity", "audience", .init(shareAudience: isPublic ? "public" : "sous_chefs")))
        markAnswered(username) // An explicit choice also answers the one-time public-sharing notice.
        return saved
    }
    nonisolated static let answeredKey = "staygrubby.publicSharingNotice.answered"
    static func markAnswered(_ username: String) {
        let defaults = UserDefaults.standard
        var names = (defaults.string(forKey: answeredKey) ?? "").split(separator: ",").map(String.init)
        if !names.contains(username) { names.append(username); defaults.set(names.joined(separator: ","), forKey: answeredKey) }
    }
}
