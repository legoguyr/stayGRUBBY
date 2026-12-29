import Foundation

nonisolated enum SocialRelationship: String, Codable, Sendable {
    case none, incoming, outgoing, friends, blocked
    var label: String {
        switch self { case .none: "Request"; case .incoming: "Respond"; case .outgoing: "Requested"; case .friends: "Sous Chef"; case .blocked: "Blocked" }
    }
}
nonisolated struct SocialPerson: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let displayName: String
    let username: String
    var relationship: SocialRelationship
    var avatarPath: String? = nil
    /// On a remake credit only: this person's post the cook was made from, which the viewer may open.
    var postID: UUID? = nil
    var handle: String { "@" + username }
}
nonisolated struct SocialPeoplePage: Codable, Sendable {
    var people: [SocialPerson]
    var nextCursor: String?
    var isOwn: Bool? = nil
}
