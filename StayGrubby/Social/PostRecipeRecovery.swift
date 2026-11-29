import Foundation
import SwiftData

/// Attaches a Cook's Recipe to the author's own existing posts (owner acceptance, November 29, 2026).
///
/// Many Recipes are written after the Cook was posted, so the attach step at publish time found nothing.
/// When the author's device sees one of their own active posts without a Recipe, it asks the server for
/// that post's Recipe option (`recipes share_options`) and attaches it through the same authorized call
/// as ⋯ › Recipe Sharing (`recipes share_post`), but only when that Recipe is already shared with Sous
/// Chefs (`RecipeAttachmentPolicy.selectedByDefault`). A private Recipe is never attached and no Recipe's
/// visibility changes. A post whose Recipe the author removed is never re-attached on this device.
///
/// Cost: at most `batchLimit` lookups per run; each post is checked again only after `recheckInterval`
/// or after a Recipe is saved on this device. No polling and no writes for posts that already match.
@MainActor enum PostRecipeRecovery {
    static let batchLimit = 5
    static let recheckInterval: TimeInterval = 6 * 60 * 60
    private static let checkedKey = "postRecipeRecovery.checked"
    private static let declinedKey = "postRecipeRecovery.declined"
    private static let recipeSavedKey = "postRecipeRecovery.recipeSavedAt"
    private static var running = false

    /// Where checked/declined posts are remembered. Isolated Debug review kitchens re-seed their posts on
    /// every launch, so they get their own record, cleared once per launch; real accounts use standard defaults.
    static let store: UserDefaults = {
        #if DEBUG
        if let id = DebugReviewConfiguration.current.storeID {
            let name = "postRecipeRecovery.review.\(id.uuidString)"
            UserDefaults.standard.removePersistentDomain(forName: name)
            return UserDefaults(suiteName: name) ?? .standard
        }
        #endif
        return .standard
    }()

    /// Posts this device may try to attach a Recipe to.
    static func candidates(_ posts: [SocialPost], defaults: UserDefaults = PostRecipeRecovery.store, now: Date = .now) -> [SocialPost] {
        let checked = defaults.dictionary(forKey: checkedKey) as? [String: Double] ?? [:]
        let declined = Set(defaults.stringArray(forKey: declinedKey) ?? [])
        let recipeSaved = defaults.double(forKey: recipeSavedKey)
        return posts.filter { post in
            guard post.isAuthor, post.published, post.moderationState == "active",
                  post.recipeAttachmentPresent != true, post.recipeID == nil,
                  !declined.contains(post.id.uuidString) else { return false }
            guard let last = checked[post.id.uuidString] else { return true }
            return last < recipeSaved || now.timeIntervalSince1970 - last >= recheckInterval
        }
    }

    /// Returns the Recipe attached to each post that gained one; the caller patches its list in place.
    @discardableResult
    /// `dish` finds the post's Cook's local Dish (author-only `sourceAttemptID`), so the Dish's own Recipe is
    /// considered; the server's option covers only the exact Recipe the Cook was made from.
    static func run(posts: [SocialPost], request: SocialRequest?, cache: AccountContentCache? = nil,
                    dish: (UUID) -> Dish? = { _ in nil }, defaults: UserDefaults = PostRecipeRecovery.store, now: Date = .now) async -> [UUID: Recipe] {
        guard let request, !running else { return [:] }
        let pending = Array(candidates(posts, defaults: defaults, now: now).prefix(batchLimit))
        guard !pending.isEmpty else { return [:] }
        running = true; defer { running = false }
        var checked = defaults.dictionary(forKey: checkedKey) as? [String: Double] ?? [:]
        var attached: [UUID: Recipe] = [:]
        for post in pending {
            if Task.isCancelled { break }
            let model = RecipeAttachmentModel()
            await model.resolve(attemptID: nil, postID: post.id, dish: post.sourceAttemptID.flatMap(dish), request: request, cache: cache)
            if model.failed { continue } // Offline or refused: try again on a later load.
            if let recipe = model.selection, RecipeAttachmentPolicy.selectedByDefault(recipe) {
                var payload = SocialPayload(); payload.postID = post.id; payload.confirmed = true
                payload.recipeID = recipe.id; payload.sourceRevision = recipe.revision
                do { _ = try await request("recipes", "share_post", payload); attached[post.id] = recipe } catch { continue }
            }
            checked[post.id.uuidString] = now.timeIntervalSince1970
        }
        defaults.set(checked, forKey: checkedKey)
        return attached
    }

    /// Shows an attached Recipe on an already-loaded post, without reloading the list.
    static func apply(_ attached: [UUID: Recipe], to posts: inout [SocialPost]) {
        for index in posts.indices {
            guard let recipe = attached[posts[index].id] else { continue }
            posts[index].recipeID = recipe.id; posts[index].recipeRevision = recipe.revision
            posts[index].recipeAttachmentPresent = true
        }
    }

    /// The local Dish of one of the author's own Cooks.
    static func localDish(_ attemptID: UUID, in context: ModelContext) -> Dish? {
        var descriptor = FetchDescriptor<CookingAttempt>(predicate: #Predicate { $0.id == attemptID }); descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first?.dish
    }

    /// The author removed this post's Recipe: never attach it again from this device.
    static func declined(_ postID: UUID, defaults: UserDefaults = PostRecipeRecovery.store) {
        var ids = Set(defaults.stringArray(forKey: declinedKey) ?? []); ids.insert(postID.uuidString)
        defaults.set(Array(ids), forKey: declinedKey)
    }

    /// A Recipe was saved: posts checked before now are checked again on the next load.
    static func recipeChanged(defaults: UserDefaults = PostRecipeRecovery.store, now: Date = .now) {
        defaults.set(now.timeIntervalSince1970, forKey: recipeSavedKey)
    }
}
