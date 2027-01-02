import SwiftData
import SwiftUI

/// What goes when the owner deletes one of their posts on The Pass.
nonisolated enum PostDeletionScope: Equatable, Sendable { case post, cook, dish }

/// Connected deletes (owner decision, Guy, January 2, 2027): a Dish, its cooks, its posts on The Pass and its
/// Recipe go together, from either end, and every confirmation says so. One implementation for the Dish page,
/// The Pass and a post's page:
/// - **Dish**: every cook (with its ranking evidence, in one synced edit) and the owner's Recipes on that Dish,
///   which move to Recently Deleted. Recipes go first because they need the server: when that fails nothing else
///   is deleted. Components and other people's own copies are separate Recipes and are never touched.
/// - **Cook**: one cook of several; the Dish and its Recipe stay.
/// The server retires a deleted cook's post when the edit syncs; posts already on screen are removed right away.
@MainActor enum DishDeletion {
    /// Returns the deleted cooks' IDs. A Dish already gone (deleted on another iPhone) counts as deleted.
    static func deleteDish(_ id: UUID, context: ModelContext, mediaRoot: URL?, request: SocialRequest?, intake: RecipeIntakeCoordinator?) async throws -> [UUID] {
        if let request {
            for recipe in try await recipes(of: id, request: request) {
                var payload = SocialPayload(); payload.recipeID = recipe.id
                _ = try await request("recipes", "delete", payload)
            }
        }
        // Read again after the requests: a sync may have changed this Dish meanwhile.
        guard let dish = try context.fetch(FetchDescriptor<Dish>(predicate: #Predicate { $0.id == id })).first else { return [] }
        let cooks = dish.attempts.map(\.id)
        try CookingStore.deleteDish(dish, context: context, mediaDirectory: mediaRoot)
        intake?.dishDeleted(id)
        return cooks
    }
    /// The owner's Recipes that belong to this Dish, and only those.
    static func recipes(of dish: UUID, request: SocialRequest) async throws -> [Recipe] {
        var payload = SocialPayload(); payload.dishID = dish
        let response = try JSONDecoder().decode(DishRecipeResponse.self, from: await request("recipes", "dish", payload))
        return (response.recipes ?? response.recipe.map { [$0] } ?? []).filter { $0.isOwner && $0.dishID == dish }
    }
    /// The cook behind one of the owner's posts, when it is on this iPhone.
    static func cook(of post: SocialPost, in context: ModelContext) -> CookingAttempt? {
        guard post.isAuthor, let id = post.sourceAttemptID else { return nil }
        return (try? context.fetch(FetchDescriptor<CookingAttempt>(predicate: #Predicate { $0.id == id })))?.first
    }
    /// After a post was deleted: the rest of what the owner chose. Returns the deleted cooks' IDs.
    static func finish(_ scope: PostDeletionScope, post: SocialPost, context: ModelContext, mediaRoot: URL?, request: SocialRequest?, intake: RecipeIntakeCoordinator?) async throws -> [UUID] {
        guard scope != .post, let cook = cook(of: post, in: context) else { return [] }
        if scope == .dish, let dish = cook.dish {
            return try await deleteDish(dish.id, context: context, mediaRoot: mediaRoot, request: request, intake: intake)
        }
        let id = cook.id
        try CookingStore.delete(cook, context: context, mediaDirectory: mediaRoot)
        return [id]
    }
    /// Removes the deleted cooks' posts that The Pass already shows, without waiting for sync, then refreshes every
    /// open list. Best effort: the server retires the same posts when the deletion syncs.
    static func retirePosts(of cooks: [UUID], cache: AccountContentCache?, request: SocialRequest?, media: SocialMediaRequest?) async {
        let gone = Set(cooks)
        if let request, !gone.isEmpty {
            let shown = cache?.pass.value?.posts.filter { $0.isAuthor && $0.sourceAttemptID.map(gone.contains) == true } ?? []
            for post in shown {
                guard (try? await request("social_content", "delete", .init(postID: post.id))) != nil else { continue }
                cache?.pass.value?.posts.removeAll { $0.id == post.id }
            }
            if !shown.isEmpty { await SocialPhotoCleanup.run(request: request, media: media, afterRetirement: true) }
        }
        NotificationCenter.default.post(name: .socialContentChanged, object: nil)
    }
}

/// The words of every connected delete. Pure, so they are unit-tested.
nonisolated enum DeletionCopy {
    static let recipeFailure = "Nothing was deleted. Check your connection and try again."
    static let afterPostFailure = "The post was deleted, but the rest wasn’t. Open the Dish in Grub Rank and choose Delete Dish to try again."

    private static func cooks(_ count: Int) -> String { count == 1 ? "its cook" : "all \(count) of its cooks" }
    private static func recipe(recoverable: Bool) -> String {
        recoverable ? "Its Recipe goes too, and stays in Recently Deleted for 30 days." : "Its Recipe is deleted permanently too."
    }
    /// `hasRecipe` nil: not known yet. `signedIn` false: no posts or Recipes to mention.
    static func dish(cooks count: Int, hasRecipe: Bool?, recoverable: Bool, signedIn: Bool) -> String {
        var parts = ["This removes the Dish and \(cooks(count)) from Grub Rank\(signedIn ? ", and any posts of it from The Pass" : "")."]
        if signedIn, hasRecipe != false { parts.append(hasRecipe == nil ? "If it has a Recipe, that goes too." : recipe(recoverable: recoverable)) }
        parts.append("Deleted cooks can’t be recovered.")
        return parts.joined(separator: " ")
    }
    static func cook(signedIn: Bool) -> String {
        "This removes this cook from Grub Rank and can’t be undone.\(signedIn ? " If you posted it, its post on The Pass goes too, with its comments and Hands." : "") The Dish, its other cooks and its Recipe stay."
    }
    /// `cooks` nil: the cook isn't on this iPhone, so only the post can be deleted here.
    static func post(dish: String?, cooks count: Int?, recoverable: Bool) -> String {
        guard let dish, let count else { return "This removes the shared post and can’t be undone. Your private cook, photo and ranking stay intact." }
        return "Do you also want to delete “\(dish)” from your Grub Rank? Deleting the Dish removes \(cooks(count)). If it has a Recipe, that \(recoverable ? "goes to Recently Deleted for 30 days" : "is deleted permanently"). Deleted posts and cooks can’t be recovered."
    }
}

/// Delete Post: the post only, or the post with its cook or whole Dish.
private struct DeletePostConfirmation: ViewModifier {
    @Binding var isPresented: Bool
    let post: SocialPost?
    let delete: (PostDeletionScope) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.featureFlags) private var flags
    private var dish: Dish? { post.flatMap { DishDeletion.cook(of: $0, in: context) }?.dish }
    func body(content: Content) -> some View {
        let dish = dish, cooks = dish?.attempts.count
        content.confirmationDialog("Delete this Post?", isPresented: $isPresented, titleVisibility: .visible) {
            if let cooks {
                Button("Delete Post Only", role: .destructive) { delete(.post) }
                if cooks > 1 {
                    Button("Delete Post and This Cook", role: .destructive) { delete(.cook) }
                    Button("Delete Post and Dish (\(cooks) Cooks)", role: .destructive) { delete(.dish) }
                } else {
                    Button("Delete Post and Dish", role: .destructive) { delete(.dish) }
                }
            } else {
                Button("Delete Post", role: .destructive) { delete(.post) }
            }
        } message: { Text(DeletionCopy.post(dish: dish?.name, cooks: cooks, recoverable: flags.isOn(.recipeRecovery))) }
    }
}
extension View {
    func deletePostConfirmation(isPresented: Binding<Bool>, post: SocialPost?, delete: @escaping (PostDeletionScope) -> Void) -> some View {
        modifier(DeletePostConfirmation(isPresented: isPresented, post: post, delete: delete))
    }
    /// The post went but its Dish or cook didn't.
    func incompleteDeletionAlert(isPresented: Binding<Bool>, closed: @escaping () -> Void = {}) -> some View {
        alert("Couldn’t delete everything", isPresented: isPresented) { Button("OK", action: closed) } message: { Text(DeletionCopy.afterPostFailure) }
    }
}
