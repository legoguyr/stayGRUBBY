import Foundation
import Testing
import UIKit
@testable import StayGrubby

/// Speed pass (December 16, 2026): optimistic Hands, reused photo permissions, disk-cached shared photos,
/// patched The Pass rows, bounded comment pages and the local photo memory cache.
@Suite(.serialized) @MainActor struct SpeedPassTests {
    init() { ImageAccessCheck.unavailableThisSession = false }
    private func jpeg() throws -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16), format: format).image { context in
            UIColor.orange.setFill(); context.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        return try #require(image.jpegData(compressionQuality: 0.8))
    }
    private func post(liked: Bool? = nil, likes: Int? = nil, comments: Int? = nil) -> SocialPost {
        var post = SocialPost(id: UUID(), author: .init(id: UUID(), displayName: "Cook", username: "cook", relationship: .none), title: "Shakshuka",
                              versionTitle: nil, scoreText: nil, achievement: nil, createdAt: 1, photoPath: nil, published: true, isAuthor: false, moderationState: "active")
        post.liked = liked; post.likeCount = likes; post.commentCount = comments
        return post
    }
    private func scratch() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("speed-\(UUID().uuidString)", isDirectory: true) }

    @Test func handsToggleOptimisticallyAndNeverGoNegative() {
        let given = SocialEngagementOptimism.toggledHands(post(liked: false, likes: 2))
        #expect(given.liked == true && given.likeCount == 3)
        let removed = SocialEngagementOptimism.toggledHands(given)
        #expect(removed.liked == false && removed.likeCount == 2)
        let unknown = SocialEngagementOptimism.toggledHands(post(liked: true, likes: nil))
        #expect(unknown.liked == false && unknown.likeCount == 0)
    }

    @Test func aConfirmedPhotoPermissionIsReusedUntilContentChanges() async throws {
        let cache = AccountContentCache(mediaDirectory: nil), bytes = try jpeg()
        var checks = 0, downloads = 0
        let media: SocialMediaRequest = { action in
            if case .authorize = action { checks += 1; return Data() }
            downloads += 1; return bytes
        }
        let action = SocialMediaAction.download(path: "fixture")
        _ = try await AuthorizedRemoteImage.load(key: "post-image/fixture", action: action, cache: cache, media: media)
        #expect(downloads == 1 && checks == 0, "A cold photo is authorized by the Storage download itself")
        #expect(AuthorizedRemoteImage.cachedImage(key: "post-image/fixture", action: action, cache: cache) != nil)
        _ = try await AuthorizedRemoteImage.load(key: "post-image/fixture", action: action, cache: cache, media: media)
        #expect(downloads == 1 && checks == 0, "A recent grant needs no second permission read")
        NotificationCenter.default.post(name: .socialContentChanged, object: nil)
        #expect(AuthorizedRemoteImage.cachedImage(key: "post-image/fixture", action: action, cache: cache) == nil, "A content change hides it until re-checked")
        _ = try await AuthorizedRemoteImage.load(key: "post-image/fixture", action: action, cache: cache, media: media)
        #expect(downloads == 1 && checks == 1, "After a change the server is asked again")
    }

    @Test func leavingTheAppDropsPhotoGrants() {
        let cache = AccountContentCache(mediaDirectory: nil)
        cache.recordImageGrant("social-photos/a")
        #expect(cache.hasImageGrant("social-photos/a"))
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        #expect(!cache.hasImageGrant("social-photos/a"))
        let now = Date()
        cache.recordImageGrant("social-photos/b", now: now)
        #expect(!cache.hasImageGrant("social-photos/b", now: now.addingTimeInterval(AccountContentCache.imageGrantAge + 1)), "Grants expire")
    }

    @Test func aDeniedRecheckStillFailsClosedAfterTheGrantExpires() async throws {
        let cache = AccountContentCache(mediaDirectory: nil), bytes = try jpeg()
        cache.media.storeImage(try #require(UIImage(data: bytes)), key: "post-image/x")
        cache.recordImageGrant("social-photos/x", now: Date().addingTimeInterval(-AccountContentCache.imageGrantAge - 1))
        let media: SocialMediaRequest = { action in
            if case .authorize = action { throw URLError(.userAuthenticationRequired) }
            return bytes
        }
        await #expect(throws: (any Error).self) {
            _ = try await AuthorizedRemoteImage.load(key: "post-image/x", action: .download(path: "x"), cache: cache, media: media)
        }
        #expect(cache.media.image("post-image/x") == nil)
    }

    @Test func sharedPhotosAndAvatarsAreKeptOnDiskWithinTheCap() async throws {
        let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
        let cache = AccountContentCache(mediaDirectory: root), bytes = try jpeg()
        let media: SocialMediaRequest = { _ in bytes }
        _ = try await AuthorizedRemoteImage.load(key: "post-image/p", action: .download(path: "p"), cache: cache, media: media)
        _ = try await AuthorizedRemoteImage.load(key: "avatar-image/a", action: .avatarDownload(path: "a"), cache: cache, media: media)
        #expect(cache.media.data("social-photos/p") == bytes && cache.media.data("profile-photos/a") == bytes)
        #expect(cache.media.diskUsage <= cache.media.diskBudget && cache.media.diskBudget <= RemoteMediaCache.diskLimit)
    }

    @Test func anEngagementNoticeWithItsPostPatchesThePassWithoutWithdrawingFreshness() {
        let cache = AccountContentCache(mediaDirectory: nil)
        let original = post(liked: false, likes: 0)
        cache.pass.store(PassSnapshot(posts: [original], cursor: nil, hasMore: false,
                                      identity: SocialIdentity(displayName: "Me", username: "me", discoverable: true), friendCount: 1))
        let updated = SocialEngagementOptimism.toggledHands(original)
        NotificationCenter.default.post(name: .socialEngagementChanged, object: updated)
        #expect(cache.pass.isFresh() && cache.pass.value?.posts.first?.likeCount == 1)
        NotificationCenter.default.post(name: .socialEngagementChanged, object: nil)
        #expect(!cache.pass.isFresh(), "A notice without a post still withdraws freshness")
    }

    @Test func commentPagesAreBoundedAndWithdrawnOnContentChanges() {
        let cache = AccountContentCache(mediaDirectory: nil)
        let start = Date(), first = UUID()
        cache.storeComments(CommentsSnapshot(post: post(), comments: [], hasMore: false), for: first, now: start)
        #expect(cache.comments(first)?.isFresh(now: start) == true)
        NotificationCenter.default.post(name: .socialContentChanged, object: nil)
        #expect(cache.comments(first)?.isFresh() == false && cache.comments(first)?.hasValue == true)
        for index in 1...AccountContentCache.commentPagesLimit {
            cache.storeComments(CommentsSnapshot(post: post(), comments: [], hasMore: false), for: UUID(), now: start.addingTimeInterval(Double(index)))
        }
        #expect(cache.comments(first) == nil, "Oldest page evicted at the bound")
    }

    @Test func localPhotosDecodeOnceAndStayWithinTheMemoryCap() async throws {
        let bytes = try jpeg()
        let cache = LocalPhotoCache(memoryLimit: 16 * 16 * 4 * 2)
        let counter = Counter()
        let first = await cache.load("a") { counter.bump(); return bytes }
        #expect(first != nil && counter.value == 1)
        #expect(cache.image("a") != nil)
        _ = await cache.load("a") { counter.bump(); return bytes }
        #expect(counter.value == 1, "A cached photo isn't read again")
        _ = await cache.load("b") { bytes }
        _ = await cache.load("c") { bytes }
        #expect(cache.memoryUsage <= 16 * 16 * 4 * 2 && cache.image("a") == nil, "Least recently used photo leaves at the cap")
        #expect(await cache.load("broken") { Data("not a photo".utf8) } == nil && cache.image("broken") == nil)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func bump() { lock.withLock { count += 1 } }
}
