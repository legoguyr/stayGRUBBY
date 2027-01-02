#if DEBUG
import SwiftUI
import SwiftData
import Supabase

/// Explicit isolated UI review only. No Auth, Supabase client or normal-store writes.
@MainActor @Observable final class SocialReview {
    var identity = SocialIdentity(displayName: "", username: nil, discoverable: false)
    static var avatarFixture: Data {
        UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { c in UIColor.systemOrange.setFill(); c.fill(CGRect(x: 0, y: 0, width: 24, height: 24)) }.jpegData(compressionQuality: 0.8)!
    }
    var avatars: [String: Data] = [:]
    private var avatarDraft: String?
    var posts: [SocialPost] = []
    var postCookIDs: [UUID: UUID] = [:]
    var participantSelections: [UUID: CookParticipantSelection] = [:]
    var comments: [UUID: [SocialComment]] = [:]
    var recipes: [UUID: Recipe] = [:]
    var recipeActivityTimes: [UUID: (id: UUID, date: Double)] = [:]
    var recipeVersions: [UUID: [Recipe]] = [:]
    var recipePhotos: [UUID: RecipePhotoDescriptor] = [:]
    var reviewContext: ModelContext?
    var dishRecipes: [UUID: UUID] = [:]
    var cookRecipeLinks: [UUID: UUID] = [:]
    /// Fixture mirror of `recipes.dish_id`: Recipe → its Dish identity (Dish and Recipe are one Dish).
    var recipeDishes: [UUID: UUID] = [:]
    var ticketDates: [UUID: Double] = [:]
    var recipeClaims: [UUID: SocialCookingClaim] = [:]
    var recipeClaimSnapshots: [UUID: RecipeCookSnapshot] = [:]
    /// Fixture mirror of `recipe_trash` (Recently Deleted): the Recipe, its former Dish and when it was deleted.
    var deletedRecipes: [UUID: (recipe: Recipe, dish: UUID?, deletedAt: Double)] = [:]
    private var personaLoaded = false
    private var simulatedReportConflict = false

    func loadPersona(context: ModelContext) throws {
        reviewContext = context
        guard !personaLoaded else { return }
        try DevelopmentPersona.populate(self, context: context)
        personaLoaded = true
    }
    var sharedRecipeSnapshots: [UUID: SharedRecipe] = [:]
    private var recipeFeedSeeded = false
    var sharedEvents: [UUID: SharedCookingEvent] = [:]
    var cookingClaims: [String: SocialCookingClaim] = [:]
    var notices: [SocialNotification] = []
    var recipeTags: [UUID: [UUID]] = [:]
    static let taggedPostID = UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
    static let taggedPhotoPath = "10000000-0000-0000-0000-000000000001/20000000-0000-0000-0000-000000000001.jpg"
    var people: [SocialPerson] = [
        SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!, displayName: "Friendly Cook", username: "friend_cook", relationship: .friends),
        SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000002")!, displayName: "Incoming Cook", username: "incoming_cook", relationship: .incoming),
        SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000003")!, displayName: "Outgoing Cook", username: "outgoing_cook", relationship: .outgoing),
        SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000004")!, displayName: "Blocked Cook", username: "blocked_cook", relationship: .blocked),
        SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000005")!, displayName: "A cook with a long friendly display name", username: "new_cook", relationship: .none)
    ]
    init() {
        if DebugReviewConfiguration.current.storeID != nil, ProcessInfo.processInfo.arguments.contains("--v1-multi-send-review") { people[1].relationship = .friends }
        if ProcessInfo.processInfo.arguments.contains("--social-review-no-friends") { people = [] }
        if ProcessInfo.processInfo.arguments.contains("--social-review-ready") { identity = .init(displayName: "Review Cook", username: "review_cook", discoverable: false, automaticallyShareNewDishes: ProcessInfo.processInfo.arguments.contains("--social-review-share-default")) }
        if ProcessInfo.processInfo.arguments.contains("--recipes-review") {
            identity.discoverable = true
            let id = UUID(uuidString: "60000000-0000-0000-0000-000000000001")!
            recipes[id] = Recipe(id: id, isOwner: true, content: RecipeContent(title: "Lemon Soup Recipe", description: "A bright soup for a simple supper.", ingredients: ["1 lemon", "2 cups stock"], steps: ["Simmer gently"], course: "soup", cuisine: "Italian", source: "A recipe author"), visibility: ProcessInfo.processInfo.arguments.contains("--stage3-review-sharing") ? "friends" : "private", revision: 1, createdAt: 100, updatedAt: 100, saved: false)
        }
        if ProcessInfo.processInfo.arguments.contains("--stage5-review"), let peer = people.first {
            let shared = UUID(uuidString:"60000000-0000-0000-0000-000000000051")!, hidden = UUID(uuidString:"60000000-0000-0000-0000-000000000052")!
            recipes[shared] = Recipe(id:shared,isOwner:false,creator:peer,content:.init(title:"Sous Chef Lemon Cake",ingredients:["lemon"],steps:["Bake"]),visibility:"friends",revision:1,createdAt:1,updatedAt:1,saved:false)
            recipes[hidden] = Recipe(id:hidden,isOwner:false,creator:peer,content:.init(title:"PRIVATE RECIPE MUST STAY HIDDEN",ingredients:["stock"],steps:["Simmer"]),visibility:"private",revision:1,createdAt:1,updatedAt:1,saved:false)
            for (suffix,title) in [("53","Roasted Tomato Tart"),("54","Cinnamon Loaf")] {
                let id=UUID(uuidString:"60000000-0000-0000-0000-0000000000"+suffix)!
                recipes[id] = Recipe(id:id,isOwner:true,content:.init(title:title,ingredients:["flour"],steps:["Bake"]),visibility:"private",revision:1,createdAt:2,updatedAt:2,saved:false)
            }

        }
        if ProcessInfo.processInfo.arguments.contains("--bible-v2-empty") || ProcessInfo.processInfo.arguments.contains("--bible-review") { recipes = [:] }
        if let url = recipeReviewURL, let data = try? Data(contentsOf: url) {
            let archive = try? JSONDecoder().decode(RecipeReviewArchive.self, from: data)
            let saved = archive?.versions ?? (try? JSONDecoder().decode([Recipe].self, from: data)) ?? []
            if let archive { recipePhotos = archive.photos; avatars = archive.bytes; cookRecipeLinks = archive.cookLinks ?? [:]; dishRecipes = archive.dishLinks ?? [:] }
            for r in saved { recipeVersions[r.id, default: []].append(r); if (recipes[r.id]?.revision ?? 0) <= r.revision { recipes[r.id] = r; if let dish = r.linkedDishID { dishRecipes[dish] = r.id } } }
        }
        if ProcessInfo.processInfo.arguments.contains("--product-review-grid") {
            let own = SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000099")!, displayName: identity.displayName, username: identity.username ?? "review_cook", relationship: .none)
            for (n, title) in ["Lemon Soup", "Slow-roasted Cauliflower with Tahini", "Chocolate Tart"].enumerated() {
                let id = UUID(uuidString: "70000000-0000-0000-0000-00000000000\(n + 1)")!
                let path = n == 1 ? nil : own.id.uuidString.lowercased() + "/" + id.uuidString.lowercased() + ".jpg"
                if let path { avatars[path] = Self.avatarFixture }
                posts.append(SocialPost(id: id, author: own, title: title, versionTitle: "Sunday version", scoreText: n == 0 ? "8.4" : nil, achievement: nil, createdAt: Date().timeIntervalSince1970 - 3600 * Double(n + 1), photoPath: path, published: true, isAuthor: true, moderationState: "active", postDescription: n == 0 ? "Made this slowly on Sunday. Worth the wait!" : nil, metadata: .init(course: "soup")))
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--shared-review"), !people.isEmpty {
            let eventID = UUID(uuidString: "40000000-0000-0000-0000-000000000001")!
            let own = SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000099")!, displayName: "Review Cook", username: "review_cook", relationship: .none)
            sharedEvents[eventID] = .init(id: eventID, owner: people[0], metadata: .init(title: "Lemon Chicken Together", course: "main"), isOwner: false, participants: [.init(person: own, state: "pending")])
            for (index, kind) in ["invited", "request", "accepted", "like", "comment", "recreated"].enumerated() {
                let actor = kind == "request" ? people[1] : people[0]
                let target = kind == "invited" ? eventID : kind == "request" || kind == "accepted" ? actor.id : UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
                notices.append(.init(id: UUID(uuidString: "50000000-0000-0000-0000-00000000000\(index + 1)")!, kind: kind, actor: actor, targetID: target, postID: ["like", "comment", "recreated"].contains(kind) ? target : nil, createdAt: Date().timeIntervalSince1970 - Double(index), read: false))
            }
            // A tag Ticket: the posted cook, everything it shares, and its Recipe (December 23, 2026).
            if ProcessInfo.processInfo.arguments.contains("--tag-ticket-review"), let index = notices.firstIndex(where: { $0.kind == "invited" }) {
                notices[index] = .init(id: notices[index].id, kind: "invited", actor: people[0], targetID: eventID, postID: Self.taggedPostID,
                                       createdAt: notices[index].createdAt, read: false, title: "Harissa Chicken with Roasted Peppers", canRank: true)
                sharedEvents[eventID]?.postID = Self.taggedPostID; sharedEvents[eventID]?.canRank = true
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--stage3-review-sharing"), let friend = people.first {
            for (index, kind) in ["recipe_shared", "post_shared"].enumerated() {
                notices.append(.init(id: UUID(uuidString: "50000000-0000-0000-0000-00000000000\(index + 7)")!, kind: kind, actor: friend,
                    targetID: UUID(uuidString: index == 0 ? "60000000-0000-0000-0000-000000000001" : "20000000-0000-0000-0000-000000000001")!, postID: nil, createdAt: 100 + Double(index), read: false))
            }
        }
    }
    private struct RecipeReviewArchive: Codable { var versions: [Recipe]; var photos: [UUID: RecipePhotoDescriptor]; var bytes: [String: Data]; var cookLinks: [UUID:UUID]? = nil; var dishLinks: [UUID:UUID]? = nil }
    private func projectCookCaptions() {
        let cooks = (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>())) ?? []
        for index in posts.indices where posts[index].isAuthor {
            guard let id = postCookIDs[posts[index].id] ?? nil, let cook = cooks.first(where: { $0.id == id }) else { continue }
            posts[index].sourceAttemptID = id
            if let text = cook.publicDescription { posts[index].postDescription = text.isEmpty ? nil : text }
        }
    }
    private func persistRecipes() throws {
        if let url = recipeReviewURL { try JSONEncoder().encode(RecipeReviewArchive(versions: recipeVersions.values.flatMap { $0 } + recipes.values.filter { recipeVersions[$0.id] == nil }, photos: recipePhotos, bytes: avatars, cookLinks: cookRecipeLinks, dishLinks: dishRecipes)).write(to: url, options: .atomic) }
    }
    /// `share_post_recipe`: attaching a private Recipe shares it with current Sous Chefs (new revision).
    private func shareRecipeWithFriends(_ id: UUID) {
        guard var recipe = recipes[id], recipe.visibility != "friends" else { return }
        recipe.visibility = "friends"; recipe.revision += 1; recipes[id] = recipe
    }
    private func linkedRecipe(_ id: UUID) -> Recipe? {
        guard var value = recipes[id] else { return nil }
        value.linkedAttemptID = cookRecipeLinks[id]
        if let chosen = cookRecipeLinks[id] {
            value.linkedDishID = (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>()))?.first { $0.id == chosen }?.dish?.id
        } else { value.linkedDishID = dishRecipes.first { $0.value == id }?.key }
        if value.isOwner {
            // Backfill rule: an existing Dish association is the Recipe's Dish identity.
            let claimed = Set(recipeDishes.filter { $0.key != id }.values)
            value.dishID = recipeDishes[id] ?? value.linkedDishID.flatMap { claimed.contains($0) ? nil : $0 }
        }
        return value
    }
    private var recipeReviewURL: URL? {
        guard ProcessInfo.processInfo.arguments.contains("--recipe-persistence-review"), let store = DebugReviewConfiguration.current.storeURL(in: FileManager.default.temporaryDirectory) else { return nil }
        return store.appendingPathExtension("recipes.json")
    }
    func seedCookbook(context: ModelContext) throws {
        guard DebugReviewConfiguration.current.storeID != nil, ProcessInfo.processInfo.arguments.contains("--bible-review"), dishRecipes.isEmpty else { return }
        let dishes = try context.fetch(FetchDescriptor<Dish>()).sorted { $0.createdAt < $1.createdAt }
        guard dishes.count >= 2 else { return }
        let photoDish = dishes.first { $0.attempts.contains { $0.primaryImage != nil } } ?? dishes[0]
        let plainDish = dishes.first { $0.id != photoDish.id }!
        for (index, dish) in [photoDish, plainDish].enumerated() {
            let id = UUID(); var content = RecipeContent(title: index == 0 ? "Braised Short Ribs with Polenta" : "Lemon Soup", course: index == 0 ? "main" : "soup", cuisine: "Italian")
            if index == 0 {
                content.components = [.init(title: "Short rib", ingredients: [.init(quantity: "1 1/2", unit: "lb", name: "short ribs", preparation: "trimmed")], steps: [.init(instruction: "Braise at 300°F until tender.")]), .init(title: "Polenta", order: 1, ingredients: [.init(quantity: "1", unit: "cup", name: "cornmeal")], steps: [.init(instruction: "Whisk into simmering water.")])]
                content.yield = "4 servings"; content.prepMinutes = 20; content.cookMinutes = 180
            } else { content.ingredients = ["1 lemon", "2 cups stock"]; content.steps = ["Simmer gently"] }
            content.source = "The Home Cookbook"
            if ProcessInfo.processInfo.arguments.contains("--bible-long-review"), index == 0 {
                content.components?[0].steps += (2...25).map { RecipeStep(instruction: "Step \($0): simmer gently, checking the texture and adding a little stock when needed. Keep the sauce moving and taste before serving.") }
            }
            if ProcessInfo.processInfo.arguments.contains("--stage4-review") {
                content.originalCreator = "Fixture Author"
                content.allergens = index == 0 ? .init(contains: ["milk"], possible: ["wheat"]) : .init()
                if index == 0 {
                    let asset = UUID(), path = "10000000-0000-0000-0000-000000000099/\(asset.uuidString.lowercased()).jpg"
                    let bytes = Self.avatarFixture; avatars[path] = bytes
                    recipePhotos[asset] = .init(id: asset, path: path, sha256: RecipePhotoService.digest(bytes), ready: true); content.photoID = asset
                }
            }
            content = content.preparedForSave()
            dish.name = content.title; dishRecipes[dish.id] = id
            recipes[id] = Recipe(id: id, isOwner: true, content: content, visibility: "private", revision: 1, createdAt: 100 + Double(index), updatedAt: 100 + Double(index), saved: false, linkedDishID: dish.id)
        }
        try context.save()
    }
    private var commentSendFailures = ProcessInfo.processInfo.arguments.contains("--stage3-comment-failure") ? 1 : 0
    private var directedSendFailures = ProcessInfo.processInfo.arguments.contains("--stage3-send-failure") ? 1 : 0
    private var feedFailures = ProcessInfo.processInfo.arguments.contains("--social-review-feed-error") ? 1 : 0
    private var feedSeeded = false
    private var passRedesignSeeded = false
    private var recipeSaveFailures = ProcessInfo.processInfo.arguments.contains("--recipe-save-failure") ? 1 : 0
    private var recipeReads = 0
    /// Synthetic staff moderation (`--moderation-review`): 27 pending reports so the queue pages (25 + 2).
    /// `--moderation-review-conflict` makes the first decision lose to "another moderator" (PT409).
    @ObservationIgnored private var moderationReports = SocialReview.syntheticModerationReports()
    private static func syntheticModerationReports() -> [(report: ModerationReport, context: String?, subject: [String: Any]?)] {
        guard ProcessInfo.processInfo.arguments.contains("--moderation-review") else { return [] }
        let kinds = ["comment", "post", "profile", "recipe"]
        let reasons = ["spam", "harassment", "inappropriate", "other"]
        return (0..<27).map { index in
            let id = UUID(uuidString: String(format: "30000000-0000-0000-0000-%012d", index + 1))!
            let kind = index == 4 ? "post" : kinds[index % 4]
            let created = String(format: "2026-11-%02dT12:00:00.000000+00:00", 1 + index % 20) // cursor text only
            let subject: [String: Any]? = switch (index, kind) {
            case (4, _): nil // the reported content was deleted
            case (_, "comment"): ["body": "Synthetic reported comment \(index + 1)", "state": "active"]
            case (_, "post"): ["title": "Synthetic Cook \(index + 1)", "description": "A synthetic post for review.", "state": "active"]
            case (_, "profile"): ["displayName": "Synthetic Cook", "username": "synthetic_\(index + 1)", "state": "active"]
            default: ["content": ["title": "Synthetic Recipe \(index + 1)", "ingredients": ["1 cup stock"], "steps": ["Simmer gently"]], "revision": 1, "state": "active"]
            }
            return (ModerationReport(id: id, kind: kind, reason: reasons[index % 4], createdAt: created, status: "pending"),
                    index == 0 ? "Posted the same link many times." : nil, subject)
        }
    }
    private var moderationConflict = ProcessInfo.processInfo.arguments.contains("--moderation-review-conflict")
    /// Read-caching evidence (`--request-log`): how many times each endpoint/action ran.
    var requestCounts: [String: Int] = [:]
    func request(_ endpoint: String, _ action: String, _ payload: SocialPayload) async throws -> Data {
        requestCounts["\(endpoint).\(action)", default: 0] += 1
        // Opt-in diagnostics for isolated fixtures only; never log payloads/identities.
        if ProcessInfo.processInfo.arguments.contains("--social-review-trace") { NSLog("SOCIAL_REVIEW %@ %@", endpoint, action) }
        if endpoint == "profile_link" {
            guard !ProcessInfo.processInfo.arguments.contains("--profile-link-private") else { throw URLError(.resourceUnavailable) }
            if payload.username == identity.username, identity.discoverable {
                let own = SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000099")!, displayName: identity.displayName, username: identity.username!, relationship: .none)
                return try JSONEncoder().encode(SocialPeoplePage(people: [own], isOwn: true))
            }
            guard let person = people.first(where: { $0.username == payload.username && $0.relationship != .blocked }) else { throw URLError(.resourceUnavailable) }
            return try JSONEncoder().encode(SocialPeoplePage(people: [person]))
        }
        // Mirrors canonical Cook descriptions (November 21, 2026): an author's post carries its exact cook
        // (`sourceAttemptID`, author only) and reads its caption from that cook when the cook has its own text.
        if ["social_feed", "social_content"].contains(endpoint) { projectCookCaptions() }
        if endpoint == "cook_description", let id = payload.attemptID {
            let cook = (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>()))?.first { $0.id == id }
            let caption = posts.first { postCookIDs[$0.id] == id && $0.isAuthor }?.postDescription
            let body: [String: Any?] = ["attemptID": id.uuidString, "publicDescription": cook?.publicDescription,
                "effectiveDescription": cook?.publicDescription ?? caption ?? cook?.dish?.publicDescription,
                "legacyDishDescription": cook?.dish?.publicDescription, "legacyPosts": [Any](), "hasMoreLegacyPosts": false, "needsReview": false]
            return try JSONSerialization.data(withJSONObject: body.mapValues { $0 ?? NSNull() })
        }
        if endpoint == "recipe_library" {
            // Mirrors `api.recipe_library`: Unlink keeps the Recipe; Restore reclaims only a free Dish.
            if action == "deleted" {
                let dishes = (try? reviewContext?.fetch(FetchDescriptor<Dish>())) ?? []
                let rows = deletedRecipes.values.sorted { $0.deletedAt > $1.deletedAt }.map { item in
                    RecipeLibraryService.DeletedRecipe(id: item.recipe.id, title: item.recipe.content.title, photoID: item.recipe.content.photoID?.uuidString,
                        deletedAt: item.deletedAt, expiresAt: item.deletedAt + 30 * 86_400, dishID: item.dish,
                        dishName: item.dish.flatMap { id in dishes.first { $0.id == id }?.name })
                }
                struct Page: Encodable { var recipes: [RecipeLibraryService.DeletedRecipe] }
                return try JSONEncoder().encode(Page(recipes: rows))
            }
            guard let rid = payload.recipeID else { throw URLError(.badURL) }
            if action == "unlink_dish" {
                guard recipes[rid]?.isOwner == true else { throw URLError(.userAuthenticationRequired) }
                recipeDishes[rid] = nil; dishRecipes = dishRecipes.filter { $0.value != rid }; recipes[rid]?.linkedDishID = nil
                try persistRecipes(); return try JSONEncoder().encode(DishRecipeResponse(recipe: linkedRecipe(rid)))
            }
            guard let item = deletedRecipes[rid] else { throw URLError(.userAuthenticationRequired) }
            deletedRecipes[rid] = nil
            if action == "purge" { return Data("{}".utf8) }
            recipes[rid] = item.recipe
            let reattached = item.dish.map { dish in !recipeDishes.values.contains(dish) } ?? false
            if reattached, let dish = item.dish { recipeDishes[rid] = dish }
            try persistRecipes()
            return try JSONEncoder().encode(RecipeLibraryService.Restored(recipe: linkedRecipe(rid), dishReattached: reattached))
        }
        if endpoint == "recipes" {
            if DebugReviewConfiguration.current.developmentPersona, let reviewContext {
                let active = Set(try reviewContext.fetch(FetchDescriptor<CookingAttempt>()).map(\.id))
                cookRecipeLinks = cookRecipeLinks.filter { active.contains($0.value) }
            }
            if action == "cook", let chosen = payload.attemptID,
               let cook = (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>()))?.first(where: { $0.id == chosen }) {
                let exact = cookRecipeLinks.first { $0.value == chosen }?.key
                let claim = recipeClaims.values.first { $0.itemID == cook.rankedItemID && $0.completed }
                let used = claim.flatMap { recipeClaimSnapshots[$0.id] }
                let rid = exact ?? used?.recipeID ?? cook.dish.flatMap { dishRecipes[$0.id] }
                struct Response: Encodable { var recipe: Recipe?; var legacyFamilyLink: Bool; var linkedRecipeID: UUID?; var exactCookLink: Bool; var usedRecipe: RecipeCookSnapshot? }
                return try JSONEncoder().encode(Response(recipe: rid.flatMap(linkedRecipe), legacyFamilyLink: exact == nil && used == nil && rid != nil, linkedRecipeID: rid, exactCookLink: exact != nil, usedRecipe: used))
            }
            if ["link_cook", "unlink_cook"].contains(action), let rid = payload.recipeID {
                guard cookRecipeLinks[rid] == payload.previousAttemptID else { throw URLError(.cannotParseResponse) }
                if action == "unlink_cook" { cookRecipeLinks[rid] = nil }
                else {
                    guard let chosen = payload.attemptID, recipes[rid] != nil,
                          (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>()))?.contains(where: { $0.id == chosen }) == true,
                          !cookRecipeLinks.contains(where: { $0.key != rid && $0.value == chosen }) else { throw URLError(.resourceUnavailable) }
                    cookRecipeLinks[rid] = chosen
                }
                try persistRecipes(); return try JSONEncoder().encode(payload.recipeID.flatMap(linkedRecipe))
            }

            if action == "set_dish", let rid = payload.recipeID, let claim = payload.recipeDishID, recipes[rid]?.isOwner == true {
                // Since Recipes per cook (December 10, 2026) a Dish may hold several of its owner's Recipes.
                recipeDishes[rid] = claim; try persistRecipes(); return try JSONEncoder().encode(linkedRecipe(rid))
            }
            if action == "share_options" {
                // Mirrors the deployed server: the exact Recipe used or a cook link, never `recipes.dish_id`
                // (the app adds the Dish's own Recipe itself).
                let cook = payload.attemptID ?? payload.postID.flatMap { postCookIDs[$0] ?? nil }
                let exact = cook.flatMap { chosen in cookRecipeLinks.first { $0.value == chosen }?.key }
                let attempts = (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>())) ?? []
                let claimed = cook.flatMap { chosen in attempts.first { $0.id == chosen } }.flatMap { attempt in
                    recipeClaims.values.first { $0.itemID == attempt.rankedItemID && $0.completed } }.flatMap { recipeClaimSnapshots[$0.id]?.recipeID }
                let candidate = (exact ?? claimed).flatMap { recipes[$0] }.flatMap { $0.isOwner ? $0 : nil }
                return try JSONEncoder().encode(RecipeShareOption(recipe: candidate, fromCookSnapshot: claimed != nil && exact == nil))
            }
            if action == "shared_post", let id = payload.postID, let value = sharedRecipeSnapshots[id],
               posts.contains(where: { post in post.id == id && (post.isAuthor || people.contains(where: { $0.id == post.author.id && $0.relationship == .friends })) }) {
                return try JSONEncoder().encode(value)
            }
            if action == "shared_post" { throw URLError(.resourceUnavailable) }
            if action == "unshare_post", let id = payload.postID { sharedRecipeSnapshots[id] = nil; if let i = posts.firstIndex(where: { $0.id == id }) { posts[i].recipeID = nil; posts[i].recipeRevision = nil }; return Data("{}".utf8) }
            if action == "share_post", let id = payload.postID, let rid = payload.recipeID, let post = posts.first(where: { $0.id == id }) {
                shareRecipeWithFriends(rid); guard let r = recipes[rid] else { throw URLError(.resourceUnavailable) }
                let pinned = payload.sourceRevision ?? r.revision
                sharedRecipeSnapshots[id] = .init(postID: id, recipeID: rid, revision: pinned, content: r.content, creator: post.author, cook: post.author, isAuthor: post.isAuthor)
                if let i = posts.firstIndex(where: { $0.id == id }) { posts[i].recipeID = rid; posts[i].recipeRevision = pinned }
                return Data("{}".utf8)
            }
            if ["fork", "fork_post"].contains(action), let id = payload.targetID {
                let source = action == "fork_post" ? payload.postID.flatMap { sharedRecipeSnapshots[$0]?.content } : payload.recipeID.flatMap { recipes[$0]?.content }
                guard var content = source else { throw URLError(.resourceUnavailable) }; content.photoID = nil
                if recipes[id] == nil { recipes[id] = Recipe(id: id, isOwner: true, content: content, visibility: "private", revision: 1, createdAt: 100, updatedAt: 100, saved: false) }
                return try JSONEncoder().encode(recipes[id])
            }
            if action == "fork_provenance" { return Data(#"{"provenance":null}"#.utf8) }
            if action == "save", recipeSaveFailures > 0 { recipeSaveFailures -= 1; throw URLError(.notConnectedToInternet) }
            // Offline after the first Recipe read, whether it came from the reader (`get`) or the Dish page (`dish`).
            if ["get", "dish"].contains(action) { recipeReads += 1; if recipeReads > 1 && ProcessInfo.processInfo.arguments.contains("--recipe-offline-after-open") { throw URLError(.notConnectedToInternet) } }
            if ["prepare_photo", "complete_photo", "photo"].contains(action), let id = payload.assetID {
                if action == "prepare_photo", let hash = payload.photoHash { recipePhotos[id] = .init(id: id, path: "10000000-0000-0000-0000-000000000099/\(id.uuidString.lowercased()).jpg", sha256: hash, ready: false) }
                guard let previous = recipePhotos[id] else { throw URLError(.resourceUnavailable) }
                if action == "complete_photo" { recipePhotos[id] = .init(id: id, path: previous.path, sha256: previous.sha256, ready: true) }
                return try JSONEncoder().encode(recipePhotos[id])
            }
            if action == "profile_index" {
                if ProcessInfo.processInfo.arguments.contains("--stage5-recipes-offline") { throw URLError(.notConnectedToInternet) }
                let peer = payload.peerID
                let allowed = peer == nil || people.contains { $0.id == peer && $0.relationship == .friends }
                let values = recipes.values.filter { r in allowed && (peer == nil ? r.isOwner : (!r.isOwner && r.creator?.id == peer && r.visibility == "friends")) }
                let entries = values.map { r in CookbookEntry(dishID: peer == nil ? linkedRecipe(r.id)?.linkedDishID : nil, recipeID:r.id,dishTitle:r.content.title,recipeTitle:r.content.title,course:r.content.course,cuisine:r.content.cuisine,revision:r.revision,updatedAt:r.updatedAt,yield:r.content.yield,prepMinutes:r.content.prepMinutes,cookMinutes:r.content.cookMinutes,source:r.content.source,elapsedMinutes:r.content.elapsedMinutes,creatorMetadata:r.content.metadataOrigins != nil,photoID:r.content.photoID,linkedAttemptID:peer == nil ? linkedRecipe(r.id)?.linkedAttemptID : nil,createdAt:r.createdAt) }.sorted { $0.id.uuidString < $1.id.uuidString }.filter { payload.beforeID == nil || $0.id.uuidString > payload.beforeID!.uuidString }
                return try JSONEncoder().encode(CookbookPage(entries:Array(entries.prefix(25))))
            }
            if action == "library_index" {
                let entries = recipes.values.filter { r in r.isOwner || (r.visibility == "friends" && (dishRecipes.values.contains(r.id) || cookRecipeLinks[r.id] != nil) && people.contains { $0.id == r.creator?.id && $0.relationship == .friends }) }.compactMap { r in linkedRecipe(r.id) }.map { r in CookbookEntry(dishID: r.dishID ?? r.linkedDishID, recipeID: r.id, dishTitle: r.content.title, recipeTitle: r.content.title, course: r.content.course, cuisine: r.content.cuisine, revision: r.revision, searchText: ([r.content.title,r.content.description ?? "",r.content.source ?? ""] + r.content.ingredients).joined(separator: " "), updatedAt: r.updatedAt, yield: r.content.yield, prepMinutes: r.content.prepMinutes, cookMinutes: r.content.cookMinutes, source: r.content.source, elapsedMinutes: r.content.elapsedMinutes, creatorMetadata: r.content.metadataOrigins != nil, photoID: r.content.photoID, linkedAttemptID: r.linkedAttemptID, createdAt: r.createdAt, allergens: r.content.allergens) }.sorted { $0.id.uuidString < $1.id.uuidString }
                let withDiet = entries.map { entry -> CookbookEntry in var value = entry; let content = recipes[entry.recipeID]?.content; value.dietary = content?.dietary; value.kind = content?.kind; value.madeWith = content?.madeWith; if recipes[entry.recipeID]?.isOwner == true { value.sourceDetails = content?.sourceDetails }; return value }
                return try JSONEncoder().encode(CookbookPage(entries: withDiet))
            }
            // Components (January 1, 2027): yours and other cooks' public ones; `match` filters by title only here.
            if action == "components" {
                let words = (payload.query ?? "").lowercased().split(separator: " ")
                let entries = recipes.values.filter { r in r.content.isComponent && (r.isOwner || r.visibility == "friends") && (payload.match != true || words.allSatisfy { r.content.title.lowercased().contains($0) }) }
                    .sorted { $0.isOwner != $1.isOwner ? $0.isOwner : $0.content.title < $1.content.title }
                    .map { r in CookbookEntry(recipeID: r.id, dishTitle: r.content.title, recipeTitle: r.content.title, cuisine: r.content.cuisine, revision: r.revision, kind: r.content.kind, mine: r.isOwner, saved: r.saved,
                                              uses: recipes.values.filter { $0.content.madeWith?.contains { $0.recipeID == r.id } == true }.count, creator: r.isOwner ? nil : r.creator, keyIngredients: Array(r.content.ingredients.prefix(8))) }
                return try JSONEncoder().encode(CookbookPage(entries: entries))
            }
            if action == "component_version", let id = payload.recipeID, let r = (recipeVersions[id] ?? recipes[id].map { [$0] } ?? []).first(where: { $0.revision == payload.expectedRevision }) { return try JSONEncoder().encode(RecipeRevisionContent(content: r.content, revision: r.revision)) }
            if action == "history", let id = payload.recipeID, let current = recipes[id] {
                let values = recipeVersions[id] ?? [current]
                return try JSONEncoder().encode(RecipeHistoryPage(versions: values.sorted { $0.revision > $1.revision }.map { .init(revision: $0.revision, createdAt: $0.updatedAt, title: $0.content.title) }))
            }
            if action == "revision", let id = payload.recipeID, let r = (recipeVersions[id] ?? recipes[id].map { [$0] } ?? []).first(where: { $0.revision == payload.expectedRevision }) { return try JSONEncoder().encode(RecipeRevisionContent(content: r.content, revision: r.revision)) }
            if action == "restore", let id = payload.recipeID, let current = recipes[id], current.revision == payload.expectedRevision, let old = recipeVersions[id]?.first(where: { $0.revision == payload.sourceRevision }) {
                var next = current; next.content = old.content; next.revision += 1; recipes[id] = next; recipeVersions[id, default: []].append(next)
                return try JSONEncoder().encode(next)
            }
            if action == "cookbook" || action == "cookbook_index" {
                let entries = dishRecipes.compactMap { dish, recipeID -> CookbookEntry? in
                    guard let recipe = recipes[recipeID] else { return nil }
                    if let query = payload.query, !query.isEmpty, !recipe.content.title.localizedCaseInsensitiveContains(query) { return nil }
                    if let course = payload.course, !course.isEmpty, recipe.content.course != course { return nil }
                    if let cuisine = payload.cuisine, !cuisine.isEmpty, recipe.content.cuisine?.lowercased() != cuisine.lowercased() { return nil }
                    return .init(dishID: dish, recipeID: recipeID, dishTitle: recipe.content.title, recipeTitle: recipe.content.title, course: recipe.content.course, cuisine: recipe.content.cuisine, revision: recipe.revision, searchText: ([recipe.content.title, recipe.content.cuisine ?? "", recipe.content.source ?? ""] + recipe.content.ingredients).joined(separator: " "), updatedAt: recipe.updatedAt, yield: recipe.content.yield, prepMinutes: recipe.content.prepMinutes, cookMinutes: recipe.content.cookMinutes, source: recipe.content.source, elapsedMinutes: recipe.content.elapsedMinutes, creatorMetadata: recipe.content.metadataOrigins != nil)
                }.sorted { $0.id.uuidString < $1.id.uuidString }
                return try JSONEncoder().encode(CookbookPage(entries: entries))
            }
            if action == "dish", let dish = payload.dishID {
                let own = recipes.values.filter { linkedRecipe($0.id)?.dishID == dish }.sorted { $0.updatedAt > $1.updatedAt }.compactMap { linkedRecipe($0.id) }
                if let first = own.first { return try JSONEncoder().encode(DishRecipeResponse(recipe: first, recipes: own)) }
            }
            // Since the integrity migration (deployed November 20) a Dish shows only its own Recipe.
            if action == "dish", payload.dishID != nil { return try JSONEncoder().encode(DishRecipeResponse(recipe: nil)) }
            if action == "attach", let dish = payload.dishID, let id = payload.recipeID { dishRecipes[dish] = id; recipes[id]?.linkedDishID = dish; return try JSONEncoder().encode(recipes[id]) }
            if action == "detach", let dish = payload.dishID { dishRecipes[dish] = nil; return Data("{}".utf8) }
            if action == "list" { return try JSONEncoder().encode(RecipesPage(recipes: Array(recipes.values))) }
            if action == "tickets" { return try JSONEncoder().encode(TicketsPage(tickets: ticketDates.map { RecipeTicket(id: $0.key, createdAt: $0.value, recipe: recipes[$0.key]) })) }
            if action == "provenance" {
                let values = recipeClaims.values.filter { $0.itemID == payload.targetID && $0.completed }
                    .compactMap { recipeClaimSnapshots[$0.id] }
                return try JSONEncoder().encode(RecipeCooksPage(cooks: values))
            }
            if action == "complete", let id = payload.originID, let previous = recipeClaims[id] {
                guard !previous.completed else { return Data("{}".utf8) }
                recipeClaims[id] = .init(id: id, itemID: previous.itemID, kind: previous.kind, completed: true, metadata: previous.metadata, recipeOriginID: id, recipeSnapshot: previous.recipeSnapshot)
                if let attempts = try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>()),
                   let cook = attempts.first(where: { $0.rankedItemID == previous.itemID }), let dish = cook.dish,
                   let recipeID = recipeClaimSnapshots[id]?.recipeID, recipes[recipeID] != nil {
                    if !DebugReviewConfiguration.current.developmentPersona {
                        dishRecipes[dish.id] = dishRecipes[dish.id] ?? recipeID
                        recipes[recipeID]?.linkedDishID = dish.id
                    }
                    if cookRecipeLinks[recipeID] == nil && !cookRecipeLinks.values.contains(cook.id) { cookRecipeLinks[recipeID] = cook.id }
                    if recipes[recipeID]?.isOwner == true, linkedRecipe(recipeID)?.dishID == nil, !recipeDishes.values.contains(dish.id) { recipeDishes[recipeID] = dish.id }
                }
                return Data("{}".utf8)
            }
            guard let id = payload.recipeID else { throw URLError(.badURL) }
            if action == "save", var content = payload.recipe {
                if content.madeWith == nil { content.madeWith = recipes[id]?.content.madeWith } else if content.madeWith?.isEmpty == true { content.madeWith = nil }
                if let chosen = payload.attemptID, cookRecipeLinks.contains(where: { $0.key != id && $0.value == chosen }) { throw URLError(.cannotParseResponse) }
                let value = Recipe(id: id, isOwner: true, content: content, visibility: payload.visibility ?? recipes[id]?.visibility ?? "friends", revision: (recipes[id]?.revision ?? 0) + 1, createdAt: recipes[id]?.createdAt ?? 100, updatedAt: 200, saved: ticketDates[id] != nil)
                if value.visibility == "friends", recipes[id]?.visibility != "friends", recipeActivityTimes[id] == nil { recipeActivityTimes[id] = (UUID(),Date().timeIntervalSince1970) }
                if let prior = recipes[id], recipeVersions[id] == nil { recipeVersions[id] = [prior] }
                recipeVersions[id, default: []].append(value)
                recipes[id] = value
                if let dish = payload.dishID { dishRecipes[dish] = id; recipes[id]?.linkedDishID = dish }
                if let claim = payload.recipeDishID, linkedRecipe(id)?.dishID == nil {
                    guard !recipeDishes.contains(where: { $0.key != id && $0.value == claim }) else { throw URLError(.cannotParseResponse) }
                    recipeDishes[id] = claim
                }
                if let chosen = payload.attemptID { cookRecipeLinks[id] = chosen }
                try persistRecipes()
                return try JSONEncoder().encode(linkedRecipe(id))
            }
            if action == "delete" {
                if let gone = recipes[id], gone.isOwner { deletedRecipes[id] = (gone, linkedRecipe(id)?.dishID, Date().timeIntervalSince1970) }
                recipeDishes[id] = nil
                cookRecipeLinks[id] = nil; recipes[id] = nil; ticketDates[id] = nil
                dishRecipes = dishRecipes.filter { $0.value != id }
                for origin in recipeClaimSnapshots.keys where recipeClaimSnapshots[origin]?.recipeID == id {
                    recipeClaimSnapshots[origin]?.recipeID = nil
                }
                return Data("{}".utf8)
            }
            if action == "unticket" { ticketDates[id] = nil; recipes[id]?.saved = false; return Data("{}".utf8) }
            guard var recipe = linkedRecipe(id) else { throw URLError(.resourceUnavailable) }
            if action == "ticket" { ticketDates[id] = ticketDates[id] ?? 100; recipe.saved = true; recipes[id] = recipe }
            if action == "begin", let reservation = payload.originID {
                if recipeClaims[reservation] == nil {
                    recipeClaimSnapshots[reservation] = .init(id: reservation, recipeID: recipe.id,
                        creatorName: recipe.creator?.displayName, snapshot: recipe.content, revision: recipe.revision)
                    recipeClaims[reservation] = .init(id: reservation, itemID: UUID(), kind: "recipe", completed: false, metadata: .init(title: recipe.content.title, course: recipe.content.course), recipeOriginID: reservation, recipeSnapshot: recipe.content)
                }
                return try JSONEncoder().encode(recipeClaims[reservation])
            }
            return try JSONEncoder().encode(recipe)
        }
        if endpoint == "recipe_tags", let id = payload.recipeID {
            guard let recipe = recipes[id] else { throw URLError(.resourceUnavailable) }
            if action == "set" {
                guard recipe.isOwner, recipe.visibility == "friends" || (payload.participantIDs ?? []).isEmpty else { throw URLError(.noPermissionsToReadFile) }
                recipeTags[id] = payload.participantIDs ?? []
            }
            return try JSONEncoder().encode(RecipeTagsPage(people: people.filter { $0.relationship == .friends && recipeTags[id]?.contains($0.id) == true }))
        }
        if endpoint == "social_send" {
            guard (payload.targetType == "recipe" && payload.targetID.flatMap { recipes[$0] }?.visibility == "friends") || (payload.targetType == "post" && posts.contains { $0.id == payload.targetID }) else { throw URLError(.resourceUnavailable) }
            let eligible = people.filter { $0.relationship == .friends }
            if action == "recipients" {
                let query = payload.query ?? ""
                return try JSONEncoder().encode(SocialPeoplePage(people: eligible.filter { query.isEmpty || $0.displayName.localizedCaseInsensitiveContains(query) || $0.username.localizedCaseInsensitiveContains(query) }))
            }
            guard action == "send", eligible.contains(where: { $0.id == payload.peerID }), payload.originID != nil else { throw URLError(.noPermissionsToReadFile) }
            if directedSendFailures > 0 { directedSendFailures -= 1; throw URLError(.notConnectedToInternet) }
            return Data(#"{"sent":true}"#.utf8)
        }
        if endpoint == "social_notifications" {
            if action == "read" || action == "readAll" {
                notices = notices.map { var n = $0; n.read = n.read || action == "readAll" || n.id == payload.targetID; return n }
            }
            let visible = notices.filter { n in people.contains { $0.id == n.actor.id && $0.relationship != .blocked && $0.relationship != .none && (n.kind != "request" || $0.relationship == .incoming) } }
            // Like the server: a Ticket about a post names its Dish and photo.
            let page = visible.filter { n in payload.beforeTime == nil || n.createdAt < payload.beforeTime! }.prefix(25).map { notice in
                var n = notice
                if let post = posts.first(where: { $0.id == (n.postID ?? (n.kind == "post_shared" ? n.targetID : nil)) }) { n.title = n.title ?? post.title; n.photoPath = post.photoPath }
                return n
            }
            return try JSONEncoder().encode(SocialNotificationsPage(notifications: page, unread: visible.filter { !$0.read }.count))
        }
        if endpoint == "social_cooking" {
            if action == "eligible_selection" {
                return try JSONEncoder().encode(SocialPeoplePage(people: people.filter {
                    $0.relationship == .friends && ((payload.query ?? "").isEmpty ||
                        $0.displayName.localizedCaseInsensitiveContains(payload.query ?? "") ||
                        $0.username.localizedCaseInsensitiveContains(payload.query ?? ""))
                }))
            }
            if let id = payload.attemptID, action == "edit_selection" || action == "update_selection" {
                if action == "update_selection" {
                    participantSelections[id] = .init(selectionToken: UUID().uuidString,
                        selectedIDs: Set(payload.participantIDs ?? []), event: nil)
                }
                return try JSONEncoder().encode(participantSelections[id] ?? .init(selectionToken: "fixture", selectedIDs: [], event: nil))
            }
            if action == "own" {
                let origins = cookingClaims.values.filter { $0.itemID == payload.targetID }.map { c in CookingProvenance(id: c.id, kind: c.kind, itemID: c.itemID, completed: c.completed, creator: people[0].relationship == .friends ? people[0] : nil, eventID: nil) }
                return try JSONEncoder().encode(CookingProvenancePage(origins: origins, events: sharedEvents.values.filter { $0.isOwner && $0.id == payload.targetID }))
            }
            if action == "complete", let key = cookingClaims.first(where: { $0.value.id == payload.originID })?.key, let c = cookingClaims[key] {
                cookingClaims[key] = .init(id: c.id, itemID: c.itemID, kind: c.kind, completed: true, metadata: c.metadata)
                notices = notices.map { var n = $0; if n.targetID.uuidString == key, n.canRank != nil { n.canRank = false }; return n }
                if let eid = UUID(uuidString: key), let event = sharedEvents[eid] {
                    sharedEvents[eid] = .init(id: eid, owner: event.owner, metadata: event.metadata, isOwner: event.isOwner,
                        participants: event.participants.map { .init(person: $0.person, state: "joined") }, postID: event.postID, canRank: event.canRank == nil ? nil : false)
                }
                return try JSONEncoder().encode(cookingClaims[key])
            }
            if action == "create", let eid = payload.eventID {
                if sharedEvents[eid] == nil {
                    let owner = SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000099")!, displayName: identity.displayName, username: identity.username ?? "review_cook", relationship: .none)
                    sharedEvents[eid] = .init(id: eid, owner: owner, metadata: .init(title: "Your saved shared cook", course: "main"), isOwner: true, participants: people.filter { payload.participantIDs?.contains($0.id) == true }.map { .init(person: $0, state: "pending") })
                }
                return try JSONEncoder().encode(sharedEvents[eid])
            }
            if let eid = payload.eventID, let event = sharedEvents[eid] {
                guard event.isOwner || people[0].relationship == .friends else { throw URLError(.userAuthenticationRequired) }
                if action == "decline" { sharedEvents[eid] = nil; notices.removeAll { $0.targetID == eid }; return Data("{}".utf8) }
                if action == "event" { return try JSONEncoder().encode(event) }
                if action == "remove" {
                    sharedEvents[eid] = .init(id: eid, owner: event.owner, metadata: event.metadata, isOwner: event.isOwner, participants: event.participants.map { .init(person: $0.person, state: $0.id == payload.peerID ? "removed" : $0.state) })
                    return try JSONEncoder().encode(sharedEvents[eid])
                }
                if action == "claim" {
                    let key = eid.uuidString
                    if cookingClaims[key] == nil { cookingClaims[key] = .init(id: UUID(), itemID: UUID(), kind: "together", completed: false, metadata: event.metadata) }
                    if event.postID != nil, cookingClaims[key]?.completed == false {
                        cookingClaims[key]?.postID = event.postID
                        cookingClaims[key]?.recipeSnapshot = RecipeContent(title: "Harissa Chicken", ingredients: ["1 chicken", "2 tbsp harissa"], steps: ["Grill until charred"], cuisine: "Moroccan")
                        cookingClaims[key]?.details = SharedCookingDetails(title: "Harissa Chicken with Roasted Peppers", course: "main", cookName: "Grilled with lemon",
                            description: "Charred hard and finished with lemon", contains: ["milk"], source: .init(type: "cookbook", cookbookTitle: "Weeknight Fire"))
                    }
                    return try JSONEncoder().encode(cookingClaims[key])
                }
            }
            if action == "recreate", let post = posts.first(where: { $0.id == payload.postID }) {
                guard people.contains(where: { $0.id == post.author.id && $0.relationship == .friends }) else { throw URLError(.userAuthenticationRequired) }
                let key = post.id.uuidString
                if cookingClaims[key] == nil {
                    var claim = SocialCookingClaim(id: UUID(), itemID: UUID(), kind: "recreated", completed: false, metadata: .init(title: post.title, course: "main"))
                    if let snapshot = sharedRecipeSnapshots[post.id] {
                        claim.recipeOriginID = claim.id
                        claim.recipeSnapshot = snapshot.content
                        recipeClaims[claim.id] = claim
                        recipeClaimSnapshots[claim.id] = .init(id: claim.id, recipeID: snapshot.recipeID,
                            creatorName: snapshot.creator?.displayName, snapshot: snapshot.content, revision: snapshot.revision)
                    }
                    cookingClaims[key] = claim
                }
                return try JSONEncoder().encode(cookingClaims[key])
            }
            throw URLError(.resourceUnavailable)
        }
        if endpoint == "social_avatar" {
            if action == "prepare" { let path = "10000000-0000-0000-0000-000000000099/" + (payload.assetID ?? UUID()).uuidString.lowercased() + ".jpg"; avatarDraft = path; return try JSONEncoder().encode(["path": path]) }
            if action == "publish" { identity.avatarPath = payload.avatarPath }
            if action == "remove" { identity.avatarPath = nil }
            if action == "cleanup" { return Data(#"{"paths":[]}"#.utf8) }
            return try JSONEncoder().encode(identity)
        }
        if endpoint == "social_identity" {
            if action == "sharing" { identity.automaticallyShareNewDishes = payload.automaticallyShareNewDishes ?? false }
            if action == "save", payload.username == "taken_name" { throw SocialUsernameUnavailable() } // Uniqueness review.
            if action == "save" { identity = SocialIdentity(displayName: payload.displayName ?? "", username: payload.username, discoverable: payload.discoverable ?? false, avatarPath: identity.avatarPath, automaticallyShareNewDishes: payload.automaticallyShareNewDishes ?? identity.automaticallyShareNewDishes, shareAudience: identity.shareAudience) }
            if action == "audience" { identity.shareAudience = payload.shareAudience; if payload.shareAudience == "public" { identity.discoverable = true } }
            return try JSONEncoder().encode(identity)
        }
        if endpoint == "social_interactions", let pid = payload.postID, let index = posts.firstIndex(where: { $0.id == pid }) {
            if action == "comment", commentSendFailures > 0 { commentSendFailures -= 1; throw URLError(.notConnectedToInternet) }
            if action == "comments" { return try JSONEncoder().encode(SocialCommentsPage(comments: comments[pid] ?? [])) }
            if action == "like" { posts[index].liked = true; posts[index].likeCount = 1 }
            if action == "unlike" { posts[index].liked = false; posts[index].likeCount = 0 }
            if action == "comment", let cid = payload.commentID, !(comments[pid] ?? []).contains(where: { $0.id == cid }) {
                let author = SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000099")!, displayName: identity.displayName, username: identity.username ?? "review_cook", relationship: .none)
                comments[pid, default: []].insert(SocialComment(id: cid, author: author, body: payload.body ?? "", createdAt: Date().timeIntervalSince1970, canDelete: true, isAuthor: true), at: 0)
            }
            if action == "deleteComment" { comments[pid]?.removeAll { $0.id == payload.commentID } }
            posts[index].commentCount = comments[pid]?.count ?? 0
            return try JSONEncoder().encode(SocialPostsPage(posts: [posts[index]]))
        }
        if endpoint == "social_feed" {
            if (action == "page" || action == "activity_page") && feedFailures > 0 { feedFailures -= 1; throw URLError(.notConnectedToInternet) }
            if !feedSeeded && ProcessInfo.processInfo.arguments.contains("--social-review-feed") {
                feedSeeded = true
                let tagged = ProcessInfo.processInfo.arguments.contains("--tag-ticket-review")
                if tagged { avatars[Self.taggedPhotoPath] = Self.avatarFixture }
                posts.append(SocialPost(id: UUID(uuidString: "20000000-0000-0000-0000-000000000001")!, author: people[0], title: "Harissa Chicken with Roasted Peppers", versionTitle: "Grilled with lemon", scoreText: "8.6", achievement: nil, createdAt: Date().timeIntervalSince1970, photoPath: tagged ? Self.taggedPhotoPath : nil, published: true, isAuthor: false, moderationState: "active"))
                if ProcessInfo.processInfo.arguments.contains("--compact-layout-review") {
                    posts[posts.count - 1].metadata = .init(course: "main", cuisine: CuisineCatalog.resolve("Italian"))
                }
            }
            // The post layout review: a remake with two people tagged, or five people tagged (December 28, 2026).
            if let index = posts.firstIndex(where: { $0.id == UUID(uuidString: "20000000-0000-0000-0000-000000000001")! }), posts[index].provenance == nil, people.count > 4 {
                if ProcessInfo.processInfo.arguments.contains("--post-layout-review") {
                    posts[index].provenance = .init(kind: "recreated", creator: people[1], people: [people[2], people[3]], original: people[4])
                    // "Inspired by" opens this fixture post; "Original by" names none, as from an older server.
                    let shown = posts[index].id
                    posts[index].provenance?.creator?.postID = shown
                } else if ProcessInfo.processInfo.arguments.contains("--post-many-tags-review") {
                    posts[index].provenance = .init(kind: "together", people: people)
                }
            }
            // The Pass redesign review: a long caption, a source, and the creator's other shared cooks of the
            // same Dish (one with a locked score) plus an unrelated Dish that must not be grouped.
            if !passRedesignSeeded, ProcessInfo.processInfo.arguments.contains("--pass-redesign-review"), let index = posts.firstIndex(where: { $0.id == UUID(uuidString: "20000000-0000-0000-0000-000000000001")! }) {
                passRedesignSeeded = true
                let now = Date().timeIntervalSince1970
                posts[index].dishKey = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
                posts[index].postDescription = "Marinated overnight in harissa, garlic and lemon, then charred hard on a ripping-hot grill pan. The peppers roasted underneath in the chicken juices until they slumped. Next time: more lemon at the end and a handful of mint."
                posts[index].metadata = .init(course: "main", cuisine: CuisineCatalog.resolve("Moroccan"), source: .init(type: "cookbook", name: "Weeknight Fire", author: "A. Cook", recipe: "Harissa Chicken", page: "112"))
                for (suffix, version, score, age, title) in [("a1", "Charred and smoky", "9.1", 2.0, "Renamed Harissa Chicken"),
                                                            ("a2", "Weeknight version", nil, 1.0, "harissa chicken with roasted peppers"),
                                                            ("a3", "Lemon rice", "7.0", 0.5, "Harissa Chicken with Roasted Peppers")] as [(String, String, String?, Double, String)] {
                    posts.append(SocialPost(id: UUID(uuidString: "20000000-0000-0000-0000-0000000000" + suffix)!, author: people[0], title: title, versionTitle: version, scoreText: score, achievement: nil,
                                            createdAt: now - 86_400 * age, photoPath: nil, published: true, isAuthor: false, moderationState: "active"))
                }
            }
            if ProcessInfo.processInfo.arguments.contains("--social-review-comment"), let seed = posts.first, comments[seed.id] == nil {
                if let index = posts.firstIndex(where: { $0.id == seed.id }) { posts[index].commentCount = 1 }
                comments[seed.id] = [SocialComment(id: UUID(uuidString: "30000000-0000-0000-0000-000000000001")!, author: people[0], body: "A friendly cooking comment", createdAt: Date().timeIntervalSince1970, canDelete: false, isAuthor: false)]
            }
            if !recipeFeedSeeded, ProcessInfo.processInfo.arguments.contains("--recipes-review-feed"), let id = recipes.keys.first, let index = posts.firstIndex(where: { !$0.isAuthor }), let r = recipes[id] {
                recipeFeedSeeded = true; posts[index].recipeID = id; posts[index].recipeRevision = r.revision
                if sharedRecipeSnapshots[posts[index].id] == nil { sharedRecipeSnapshots[posts[index].id] = .init(postID: posts[index].id, recipeID: id, revision: r.revision, content: r.content, creator: posts[index].author, cook: posts[index].author, isAuthor: false) }
            }
            if ProcessInfo.processInfo.arguments.contains("--pass-redesign-review") {
                for index in posts.indices {
                    if ["a1", "a2"].contains(String(posts[index].id.uuidString.suffix(2)).lowercased()) {
                        posts[index].dishKey = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
                    } else if posts[index].id.uuidString.lowercased().hasSuffix("00a3") {
                        posts[index].dishKey = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
                    }
                }
            }
            let visible = posts.filter { post in post.isAuthor || people.contains(where: { $0.id == post.author.id && $0.relationship == .friends }) }.sorted { $0.createdAt == $1.createdAt ? $0.id.uuidString > $1.id.uuidString : $0.createdAt > $1.createdAt }
            if action == "profile" { return try JSONEncoder().encode(SocialPostsPage(posts: visible.filter { post in
                if let peer = payload.peerID { return post.author.id == peer }
                return post.isAuthor
            })) }
            if action == "post" { return try JSONEncoder().encode(SocialPostsPage(posts: visible.filter { $0.id == payload.postID })) }
            if action == "dish", let source = visible.first(where: { $0.id == payload.postID }) {
                let order = SharedCookOrder(rawValue: payload.order ?? "recent") ?? .recent
                var rows = SharedCookOrder.otherCooks(of: source, among: visible, order: order)
                if let time = payload.beforeTime, let id = payload.beforeID {
                    rows = rows.filter { row in
                        if order == .highestRated, let before = payload.beforeScore {
                            let score = SharedCookOrder.score(row) ?? -1
                            if score != before { return score < before }
                        }
                        return row.createdAt < time || (row.createdAt == time && row.id.uuidString < id.uuidString)
                    }
                }
                return try JSONEncoder().encode(SocialPostsPage(posts: Array(rows.prefix(SharedCookPage.size))))
            }
            if action == "activity_page" {
                if ProcessInfo.processInfo.arguments.contains("--v1-closeout-review"), let id = recipes.values.first(where: { !$0.isOwner && $0.visibility == "friends" })?.id, recipeActivityTimes[id] == nil { recipeActivityTimes[id] = (UUID(),Date().timeIntervalSince1970) }
                // Mirrors the deployed server: Cook posts interleaved with legacy `recipe_created` items,
                // which The Pass must never present (PassPage keeps them for the cursor only).
                var activities: [(createdAt: Double, id: UUID, item: Any)] = try visible.map { post in
                    (post.createdAt, post.id, ["kind": "cook", "post": try JSONSerialization.jsonObject(with: JSONEncoder().encode(post))] as [String: Any])
                }
                for (id,stamp) in recipeActivityTimes {
                    guard let r = recipes[id], r.visibility == "friends", r.isOwner || people.contains(where: { $0.id == r.creator?.id && $0.relationship == .friends }) else { continue }
                    activities.append((stamp.date, stamp.id, ["kind": "recipe_created", "recipe": ["id": stamp.id.uuidString, "createdAt": stamp.date,
                        "entry": ["recipeID": id.uuidString, "dishTitle": r.content.title, "recipeTitle": r.content.title, "revision": r.revision]]] as [String: Any]))
                }
                activities.sort { $0.createdAt == $1.createdAt ? $0.id.uuidString > $1.id.uuidString : $0.createdAt > $1.createdAt }
                if let date = payload.beforeTime, let id = payload.beforeID { activities = activities.filter { $0.createdAt < date || ($0.createdAt == date && $0.id.uuidString < id.uuidString) } }
                return try JSONSerialization.data(withJSONObject: ["activities": activities.prefix(PassPage.pageSize).map(\.item)])
            }
            return try JSONEncoder().encode(SocialPostsPage(posts: visible))
        }
        if endpoint == "social_content" {
            if action == "cleanup" { return Data(#"{"paths":[]}"#.utf8) }
            if action == "source", let cook = payload.attemptID {
                return try JSONEncoder().encode(SocialPostsPage(posts: posts.filter { postCookIDs[$0.id] == cook && $0.published }))
            }
            if action == "cancelDraft" {
                posts.removeAll { $0.id == payload.postID && !$0.published }
                return try JSONEncoder().encode(SocialPostsPage(posts: []))
            }
            if action == "prepare", let id = payload.postID {
                if let cook = payload.attemptID, let previous = posts.first(where: { postCookIDs[$0.id] == cook && $0.id != id }) {
                    return try JSONEncoder().encode(SocialPostsPage(posts: [previous]))
                }
                postCookIDs[id] = payload.attemptID
                if !posts.contains(where: { $0.id == id }) {
                    let author = SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000099")!, displayName: identity.displayName, username: identity.username ?? "review_cook", relationship: .none)
                    posts.append(SocialPost(id: id, author: author, title: "Review cooking post", versionTitle: nil, scoreText: nil, achievement: nil, createdAt: Date().timeIntervalSince1970, photoPath: payload.includePhoto == true ? author.id.uuidString.lowercased() + "/" + id.uuidString.lowercased() + ".jpg" : nil, published: payload.includePhoto != true, isAuthor: true, moderationState: "active", postDescription: payload.postDescription))
                }
                if payload.includeRecipe == true, let rid = payload.recipeID, recipes[rid] != nil, let post = posts.first(where: { $0.id == id }), sharedRecipeSnapshots[id] == nil {
                    shareRecipeWithFriends(rid); let r = recipes[rid]!
                    sharedRecipeSnapshots[id] = .init(postID: id, recipeID: rid, revision: payload.sourceRevision ?? r.revision, content: r.content, creator: post.author, cook: post.author, isAuthor: true)
                    if let i = posts.firstIndex(where: { $0.id == id }) { posts[i].recipeID = rid; posts[i].recipeRevision = payload.sourceRevision ?? r.revision }
                }
            } else if action == "editDescription", let index = posts.firstIndex(where: { $0.id == payload.postID && $0.isAuthor }) {
                posts[index].postDescription = payload.postDescription?.trimmingCharacters(in: .whitespacesAndNewlines)
                if let id = postCookIDs[posts[index].id] ?? nil, let cook = (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>()))?.first(where: { $0.id == id }) {
                    cook.publicDescription = posts[index].postDescription ?? ""; try? reviewContext?.save()
                }
            } else if action == "delete" { posts.removeAll { $0.id == payload.postID } }
            else if action == "publish", let index = posts.firstIndex(where: { $0.id == payload.postID }) {
                let p = posts[index]; posts[index] = SocialPost(id: p.id, author: p.author, title: p.title, versionTitle: p.versionTitle, scoreText: p.scoreText, achievement: p.achievement, createdAt: p.createdAt, photoPath: p.photoPath, published: true, isAuthor: p.isAuthor, moderationState: p.moderationState, recipeID: p.recipeID, recipeRevision: p.recipeRevision, postDescription: p.postDescription, metadata: p.metadata)
            }
            return try JSONEncoder().encode(SocialPostsPage(posts: payload.postID == nil ? posts.filter(\.isAuthor) : posts.filter { $0.id == payload.postID }))
        }
        if endpoint == "recipe_cooks" {
            // Fixture: your cook linked to the Recipe, made from revision 1 (isolated review stores only).
            let attempts = (try? reviewContext?.fetch(FetchDescriptor<CookingAttempt>())) ?? []
            let rid = payload.recipeID
            let dish = rid.flatMap { id in dishRecipes.first { $0.value == id }?.key }
            let linked = rid.flatMap { cookRecipeLinks[$0] }
                ?? attempts.filter { $0.dish?.id == dish }.min { $0.createdAt < $1.createdAt }?.id
            let cooks = attempts.filter { $0.id == linked }.map { RecipeCookLink(itemID: $0.rankedItemID, attemptID: $0.id, revision: 1) }
            return try JSONEncoder().encode(RecipeCookLinksPage(cooks: cooks))
        }
        if endpoint == "sous_remakes" {
            // Fixture counts for isolated review stores only.
            let remakes = action == "mine" ? 28 : action == "dish" ? 3 : 2
            return try JSONEncoder().encode(SousRemakeCount(remakes: remakes, cooks: max(1, remakes / 2)))
        }
        if endpoint == "staff_status" {
            return Data((ProcessInfo.processInfo.arguments.contains("--moderation-review") ? #"{"role":"admin"}"# : #"{"role":null}"#).utf8)
        }
        if endpoint == "moderation_review" {
            guard ProcessInfo.processInfo.arguments.contains("--moderation-review") else { throw PostgrestError(code: "42501", message: "Moderator access required") }
            switch action {
            case "queue":
                let pending = moderationReports.filter { $0.report.status == "pending" }.map(\.report)
                let start = payload.afterID.flatMap { id in pending.firstIndex { $0.id == id }.map { $0 + 1 } } ?? 0
                struct Page: Encodable { var reports: [Row] }
                struct Row: Encodable { var id: UUID; var kind, reason, createdAt, status: String }
                return try JSONEncoder().encode(Page(reports: pending.dropFirst(start).prefix(ModerationService.pageSize).map {
                    Row(id: $0.id, kind: $0.kind, reason: $0.reason, createdAt: $0.createdAt, status: $0.status) }))
            case "review":
                guard let entry = moderationReports.first(where: { $0.report.id == payload.reportID }) else { throw PostgrestError(code: "42501", message: "Report unavailable") }
                var body: [String: Any] = ["id": entry.report.id.uuidString, "kind": entry.report.kind, "reason": entry.report.reason,
                                           "createdAt": entry.report.createdAt, "status": entry.report.status]
                if let context = entry.context { body["context"] = context }
                if let subject = entry.subject { body["subject"] = subject }
                return try JSONSerialization.data(withJSONObject: body)
            case "resolve":
                guard let index = moderationReports.firstIndex(where: { $0.report.id == payload.reportID }), let decision = payload.decision else { throw URLError(.badServerResponse) }
                if moderationConflict { moderationConflict = false; throw PostgrestError(code: "PT409", message: "Report already resolved") }
                let r = moderationReports[index].report
                moderationReports[index].report = ModerationReport(id: r.id, kind: r.kind, reason: r.reason, createdAt: r.createdAt, status: decision == "hide" ? "reviewed" : "dismissed")
                if decision == "hide" { moderationReports[index].subject?["state"] = "hidden" }
                return Data(#"{"status":"done"}"#.utf8)
            default: throw URLError(.unsupportedURL)
            }
        }
        if endpoint == "social_report" {
            if payload.targetType == "recipe", let postID = payload.postID, var snapshot = sharedRecipeSnapshots[postID] {
                guard payload.targetID == snapshot.recipeID, payload.sourceRevision == snapshot.revision else {
                    throw URLError(.badServerResponse)
                }
                if ProcessInfo.processInfo.arguments.contains("--test-recipe-report-conflict"), !simulatedReportConflict {
                    simulatedReportConflict = true
                    snapshot.revision += 1
                    sharedRecipeSnapshots[postID] = snapshot
                    throw PostgrestError(code: "PT409", message: "Recipe revision changed")
                }
            }
            return Data(#"{"reported":true}"#.utf8)
        }
        // Mirrors `api.kitchen`: only posts the viewer can open. The fixture's people are Sous Chefs only, so a
        // non-Sous Chef is refused unless `--public-kitchens`.
        if endpoint == "kitchen", let peer = payload.peerID {
            guard let person = people.first(where: { $0.id == peer }), person.relationship != .blocked,
                  person.relationship == .friends || ProcessInfo.processInfo.arguments.contains("--public-kitchens") else { throw URLError(.userAuthenticationRequired) }
            let own = SocialPerson(id: UUID(uuidString: "10000000-0000-0000-0000-000000000099")!, displayName: identity.displayName, username: identity.username ?? "review_cook", relationship: .none)
            let chefs = ([own] + people.filter { $0.id != peer && $0.relationship != .blocked }).sorted { $0.username < $1.username }
            if action == "sous_chefs" { return try JSONEncoder().encode(SharedSousChefsPage(people: chefs, selfID: own.id)) }
            let shared = posts.filter { $0.author.id == peer && $0.published }.sorted { $0.createdAt > $1.createdAt }
            let best = Dictionary(grouping: shared.filter { $0.scoreText != nil }) { $0.dishKey ?? $0.id.uuidString }.values
                .compactMap { $0.max { (SharedCookOrder.score($0) ?? 0) < (SharedCookOrder.score($1) ?? 0) } }
                .sorted { (SharedCookOrder.score($0) ?? 0) > (SharedCookOrder.score($1) ?? 0) }
            return try JSONEncoder().encode(SharedKitchen(sousChefCount: chefs.count, dishCount: Set(shared.map { $0.dishKey ?? $0.id.uuidString }).count,
                cookCount: shared.count, signature: Array(best.prefix(3)), recent: Array(shared.prefix(3)), sousRemakeCount: 3))
        }
        guard endpoint == "social_people" else { throw URLError(.unsupportedURL) }
        if let id = payload.peerID, let index = people.firstIndex(where: { $0.id == id }) {
            switch action {
            case "request": people[index].relationship = people[index].relationship == .incoming ? .friends : .outgoing
            case "accept": people[index].relationship = .friends
            case "decline", "cancel", "remove", "unblock": people[index].relationship = .none
            case "block": people[index].relationship = .blocked
            default: break
            }
            return try JSONEncoder().encode(SocialPeoplePage(people: [people[index]]))
        }
        let matches = people.filter { person in
            switch action {
            case "friends": person.relationship == .friends
            case "incoming": person.relationship == .incoming
            case "outgoing": person.relationship == .outgoing
            case "blocked": person.relationship == .blocked
            case "search": (payload.query?.count ?? 0) >= 2 && person.relationship != .blocked && person.username.contains(payload.query?.lowercased() ?? "")
            default: false
            }
        }
        return try JSONEncoder().encode(SocialPeoplePage(people: matches))
    }
}
extension SocialReview {
    /// Sample videos with no network. `--recipe-videos-live` reads real links, for checking the players.
    static var videoFinder: RecipeVideoFinder {
        let samples = [YouTubeVideo(id: "M7lc1UVf-VE", title: "How to fry eggplant without the grease", creator: "Sample Kitchen", seconds: 275, playable: true),
                       YouTubeVideo(id: "aaaaaaaaaaa", title: "Made for kids", creator: "Sample Kitchen", seconds: 60, playable: false)]
        let live = ProcessInfo.processInfo.arguments.contains("--recipe-videos-live")
        var finder = RecipeVideoFinder { request in
            switch request {
            case .search(let query): if query == "limit" { throw RecipeVideoError.searchLimit }; return samples
            case .check(let id): return samples.filter { $0.id == id } + (live && !samples.contains { $0.id == id } ? [.init(id: id, title: "Live video", creator: "Live", playable: true)] : [])
            }
        }
        if !live {
            finder.details = { video in var value = video; value.creator = video.creator ?? "@samplecook"; return value }
            finder.follow = { _ in throw RecipeVideoError.connection }
        }
        return finder
    }
}

struct SocialReviewModifier: ViewModifier {
    @State private var review = SocialReview()
    @State private var cache = AccountContentCache(mediaDirectory: nil)
    @Environment(AppLinkRouter.self) private var links
    @Environment(\.modelContext) private var context
    func body(content: Content) -> some View {
        let configuration = DebugReviewConfiguration.current
        if configuration.socialReview {
            content.environment(\.accountContentCache, cache)
                .overlay(alignment: .topLeading) {
                    if ProcessInfo.processInfo.arguments.contains("--request-log") {
                        // Invisible, accessibility-only evidence for read-caching UI tests.
                        Text(review.requestCounts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
                            .font(.system(size: 1)).opacity(0.01).accessibilityIdentifier("review-request-log")
                    }
                }
                .environment(\.socialMedia, { action in
                if action.isDownload { if let data = review.avatars[action.paths[0]] { return data }; throw URLError(.fileDoesNotExist) }
                if case .avatarUpload(let path, let bytes) = action { review.avatars[path] = bytes }
                if case .recipeUpload(let path, let bytes) = action { review.avatars[path] = bytes }
                if case .avatarRemove(let paths) = action { for path in paths { review.avatars[path] = nil } }
                return Data()
            }).environment(\.scoreMilestoneScope, "development.\(DebugReviewConfiguration.current.storeID!.uuidString)").environment(\.recipeImportRequest, { raw in
                guard ProcessInfo.processInfo.arguments.contains("--recipe-import-review") else { throw RecipeImportFailure.unavailable }
                if ProcessInfo.processInfo.arguments.contains("--recipe-import-failure") { throw RecipeImportFailure.quota }
                try await Task.sleep(for: .milliseconds(200))
                try Task.checkCancellation()
                if let encoded = ProcessInfo.processInfo.environment["STAYGRUBBY_RECIPE_TEST_RESPONSE"] {
                    guard let data = Data(base64Encoded: encoded), data.count <= 96_000 else { throw RecipeImportFailure.invalid }
                    _ = try RecipeImportValidation.decode(data)
                    return data
                }
                return try JSONEncoder().encode(RecipeExtraction(title: "Soup", components: [.init(title: nil, ingredients: ["2 carrots", "stock"], steps: ["cook chicken until done"])]))
            }).environment(\.componentAIRequest, { ask in
                guard ProcessInfo.processInfo.arguments.contains("--recipe-import-review") else { throw RecipeImportFailure.unavailable }
                return try ComponentAIFixture.answer(ask)
            }).environment(\.recipeVideoFinder, SocialReview.videoFinder).environment(\.socialRequest, { endpoint, action, payload in
                if configuration.developmentPersona { try review.loadPersona(context: context) }
                return try await review.request(endpoint, action, payload)
            })
                .task {
                    review.reviewContext = context
                    try? review.seedCookbook(context: context)
                    let arguments = ProcessInfo.processInfo.arguments
                    if let index = arguments.firstIndex(of: "--review-profile-url"), arguments.indices.contains(index + 1), let url = URL(string: arguments[index + 1]) { links.receive(url) }
                }
        } else { content }
    }
}
/// Canned answers in the server's shapes, so Build a Dish can be checked without a live model.
@MainActor enum ComponentAIFixture {
    static func answer(_ ask: ComponentAsk) throws -> Data {
        switch ask {
        case .name(let name):
            return try JSONEncoder().encode(RecipeExtraction(title: name, components: [.init(title: nil, ingredients: ["2 tbsp olive oil", "1 tsp salt"], steps: ["Cook the \(name.lowercased()) until done."])]))
        case .combine(let prompt):
            // Every ingredient line under "Ingredients:", as one section.
            var lines: [String] = [], reading = false
            for line in prompt.components(separatedBy: "\n") {
                if line == "Ingredients:" { reading = true } else if line == "Steps:" || line.hasPrefix("===") { reading = false } else if reading, !line.isEmpty { lines.append(line) }
            }
            return try JSONEncoder().encode(RecipeExtraction(title: "Combined", components: [.init(title: nil, ingredients: lines, steps: ["Cook everything together and serve."])]))
        case .ideas(_, let candidates):
            let options: [[String: Any]] = (candidates.isEmpty ? [] : [["component": 0]]) + [["name": "Chimichurri"]]
            return try JSONSerialization.data(withJSONObject: ["directions": [["title": "Steakhouse Plate", "note": "Classic and simple.", "parts": [["label": "Sauce", "options": options]]]]])
        }
    }
}
#endif
