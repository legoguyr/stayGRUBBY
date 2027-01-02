import Foundation

nonisolated struct SharedCookingMetadata: Codable, Sendable {
    var title: String?
    var course: String?
    var cuisine: Cuisine?
    var source: Attribution?
    struct Attribution: Codable, Sendable { var type: String; var name: String?; var author: String?; var recipe: String?; var page: String? }
    @MainActor func draft() -> CookingDraft {
        var value = CookingDraft()
        value.dishName = title ?? ""; value.category = course.flatMap(DishCategory.init(rawValue:)) ?? .main; value.cuisine = cuisine
        if let source {
            var s = DishSourceDraft()
            switch source.type {
            case "cookbook": s.type = .cookbook; s.cookbookTitle = source.name ?? ""; s.cookbookAuthors = source.author ?? ""; s.cookbookRecipeName = source.recipe ?? ""; s.cookbookPage = source.page ?? ""
            case "restaurant": s.type = .restaurant; s.restaurantName = source.name ?? ""; s.restaurantDishName = source.recipe ?? ""
            case "onlineRecipe": s.type = .onlineRecipe; s.onlineWebsite = source.name ?? ""; s.onlineRecipeName = source.recipe ?? ""
            case "socialMedia": s.type = .socialMedia; s.socialCreator = source.name ?? ""; s.socialDishName = source.recipe ?? ""
            default: return value
            }
            value.source = s
        }
        return value
    }
}
/// Everything about a tagged cook that its owner agreed to share when tagging (tag Tickets, December 23, 2026):
/// the Ticket's Rank It form opens with it filled in. Private Notes and the Dish note are never sent, and a
/// tag made before that promise carries no details at all (`nil`).
nonisolated struct SharedCookingDetails: Codable, Sendable {
    var title: String? = nil
    var course: String? = nil
    var cuisine: Cuisine? = nil
    var cookName: String? = nil
    var description: String? = nil
    /// Seconds since the reference date, the same clock as the cooking library.
    var cookedAt: Double? = nil
    var dietary: [String]? = nil
    var contains: [String]? = nil
    var tags: [String]? = nil
    var source: Source? = nil
    struct Source: Codable, Sendable {
        var type: String
        var cookbookTitle: String? = nil, cookbookAuthors: String? = nil, cookbookRecipeName: String? = nil, cookbookPage: String? = nil
        var restaurantName: String? = nil, restaurantDishName: String? = nil, restaurantLocation: String? = nil
        var onlineRecipeName: String? = nil, onlineWebsite: String? = nil, onlineURL: String? = nil
        var socialCreator: String? = nil, socialPlatform: String? = nil, socialURL: String? = nil, socialDishName: String? = nil
        var friendName: String? = nil
        var otherName: String? = nil, otherDetails: String? = nil
        @MainActor func draft() -> DishSourceDraft? {
            guard let kind = DishSourceType(rawValue: type) else { return nil }
            var value = DishSourceDraft(type: kind)
            value.cookbookTitle = cookbookTitle ?? ""; value.cookbookAuthors = cookbookAuthors ?? ""
            value.cookbookRecipeName = cookbookRecipeName ?? ""; value.cookbookPage = cookbookPage ?? ""
            value.restaurantName = restaurantName ?? ""; value.restaurantDishName = restaurantDishName ?? ""; value.restaurantLocation = restaurantLocation ?? ""
            value.onlineRecipeName = onlineRecipeName ?? ""; value.onlineWebsite = onlineWebsite ?? ""; value.onlineURL = onlineURL ?? ""
            value.socialCreator = socialCreator ?? ""; value.socialPlatform = socialPlatform ?? ""
            value.socialURL = socialURL ?? ""; value.socialDishName = socialDishName ?? ""
            value.friendName = friendName ?? ""
            value.otherName = otherName ?? ""; value.otherDetails = otherDetails ?? ""
            return value
        }
    }
    /// Applied last: how the cook was actually made wins over the Recipe as written.
    @MainActor func apply(to draft: inout CookingDraft) {
        if let title, !title.isEmpty { draft.dishName = title }
        if let course = course.flatMap(DishCategory.init(rawValue:)) { draft.category = course }
        if let cuisine { draft.cuisine = cuisine }
        draft.versionTitle = cookName ?? draft.versionTitle
        draft.publicDescription = description ?? draft.publicDescription
        if let cookedAt { draft.cookedAt = Date(timeIntervalSinceReferenceDate: cookedAt) }
        if let dietary { draft.dietary = Set(dietary.compactMap(DietaryTag.init(rawValue:))) }
        if let contains { draft.contains = Set(contains.compactMap(Allergen.init(rawValue:))) }
        if dietary != nil || contains != nil { draft.prefilledFromRecipe = false }
        draft.customTags = tags ?? draft.customTags
        if let source = source?.draft() { draft.source = source }
        draft.privateNotes = ""
    }
}
nonisolated struct SocialCookingClaim: Codable, Identifiable, Sendable {
    let id: UUID
    let itemID: UUID
    let kind: String
    let completed: Bool
    let metadata: SharedCookingMetadata
    @MainActor func draft() -> CookingDraft {
        var value = metadata.draft()
        if let recipeSnapshot {
            value.cuisine = recipeSnapshot.cuisine.flatMap { CuisineCatalog.resolve($0) } ?? value.cuisine
            // The Recipe's Source carries over with its choice. Someone's "My Own" is theirs, not the cook's.
            if var source = RecipeSource.draft(recipeSnapshot), source.type != .original, !source.isSousChef {
                if source.type == .onlineRecipe {
                    if source.onlineWebsite.isEmpty { source.onlineWebsite = URL(string: source.onlineURL)?.host ?? "" }
                    if source.onlineRecipeName.isEmpty { source.onlineRecipeName = recipeSnapshot.title }
                }
                value.source = source
            }
            // As written → as made (FOOD_ARCHITECTURE §5): preselect Diet and reviewed Contains for the
            // user to confirm. Possible and Certification are never prefilled.
            let contains = Set((recipeSnapshot.allergens?.contains ?? []).compactMap(Allergen.init(rawValue:)))
            if !recipeSnapshot.dietTags.isEmpty || !contains.isEmpty {
                value.dietary.formUnion(recipeSnapshot.dietTags); value.contains.formUnion(contains)
                value.prefilledFromRecipe = true
            }
        }
        details?.apply(to: &value)
        return value
    }
    var recipeOriginID: UUID? = nil
    var recipeSnapshot: RecipeContent? = nil
    /// The Recipe behind `recipeSnapshot`, when the viewer can open it.
    var recipeID: UUID? = nil
    /// The tagger's post of this cook, when the viewer can see it (its photo fills in the form).
    var postID: UUID? = nil
    var details: SharedCookingDetails? = nil
}
nonisolated struct SharedCookingEvent: Codable, Identifiable, Sendable {
    let id: UUID
    let owner: SocialPerson
    let metadata: SharedCookingMetadata
    let isOwner: Bool
    let participants: [Participant]
    /// The owner's post of this cook, when the viewer can see it: a tag opens the post itself.
    var postID: UUID? = nil
    /// For the person tagged: they haven't ranked this cook yet. Nil for the owner and from an older server.
    var canRank: Bool? = nil
    struct Participant: Codable, Identifiable, Sendable {
        let person: SocialPerson
        let state: String
        var id: UUID { person.id }
        var stateLabel: String {
            switch state { case "pending": "Invited"; case "joining": "Reviewing"; case "joined": "Joined"; case "declined": "Declined"; default: "Removed" }
        }
        /// An invitation can be taken back until the person has joined.
        var canRemove: Bool { ["pending", "joining"].contains(state) }
    }
}
extension SharedCookingEvent {
    /// Declined and removed people are not shown; pending invitations are, to the tagger.
    var active: [Participant] { participants.filter { !["declined", "removed"].contains($0.state) } }
    /// D2: tagged Sous Chefs stay visible on Dish Detail ("Cooked with Alex and Sam").
    static func collaboratorLine(_ event: SharedCookingEvent) -> String {
        let names = event.active.map(\.person.displayName)
        guard !names.isEmpty else { return "Cooked Together · participants" }
        return "Cooked with " + ListFormatter.localizedString(byJoining: names)
    }
}
nonisolated struct CookParticipantSelection: Codable, Sendable {
    let selectionToken: String
    let selectedIDs: Set<UUID>
    let event: SharedCookingEvent?
}
nonisolated struct CookingProvenance: Codable, Identifiable, Sendable {
    let id: UUID
    let kind: String
    let itemID: UUID
    let completed: Bool
    let creator: SocialPerson?
    let eventID: UUID?
    /// The first creator of a remake chain, when it isn't `creator` or you.
    var original: SocialPerson? = nil
}
nonisolated struct CookingProvenancePage: Codable, Sendable { let origins: [CookingProvenance]; let events: [SharedCookingEvent] }
/// `creator` is the person a remake was made from; `original` is the first creator of the chain, sent only
/// when it is someone else (owner decision, December 23, 2026: the last person and the creator).
nonisolated struct SocialProvenance: Codable, Sendable { let kind: String; var creator: SocialPerson?; var people: [SocialPerson]?; var original: SocialPerson? = nil }

nonisolated struct CookingSocialIntent: Codable, Equatable, Identifiable, Sendable {
    let id: UUID // Actual independently ranked item, never a foreign private attempt.
    var eventID: UUID
    let participants: [UUID]
    let originID: UUID?
    var cancelRequested: Bool? = nil
    var recipeOriginID: UUID? = nil
    /// The tag was made under the current promise (everything but Private Notes fills in for the people
    /// tagged). Nil on an intent recorded by an older build, which promised less.
    var sharesDetails: Bool? = nil
}
nonisolated struct CookingSocialJournal: Codable, Sendable {
    let version: Int
    let accountID: UUID
    var intents: [CookingSocialIntent]
    static func url(_ root: URL) -> URL { root.appendingPathComponent("SharedCookingOutbox.json") }
    static func load(root: URL, accountID: UUID) throws -> Self {
        let url = url(root)
        guard (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else { throw SyncFoundationError.wrongAccount }
        guard FileManager.default.fileExists(atPath: url.path) else { return .init(version: 1, accountID: accountID, intents: []) }
        let bytes = try Data(contentsOf: url)
        guard bytes.count <= 2_097_152 else { throw SyncFoundationError.wrongAccount }
        let saved = try JSONDecoder().decode(Self.self, from: bytes)
        guard saved.version == 1, saved.accountID == accountID, Set(saved.intents.map(\.id)).count == saved.intents.count,
              saved.intents.allSatisfy({ $0.participants.count <= 8 && Set($0.participants).count == $0.participants.count }) else { throw SyncFoundationError.wrongAccount }
        return saved
    }
    func save(root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var url = Self.url(root)
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues(); values.isExcludedFromBackup = true; try url.setResourceValues(values)
    }
}
