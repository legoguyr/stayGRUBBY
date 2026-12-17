import SwiftUI
import CryptoKit

/// Permission is refreshed before memory/disk reuse. Denied cached bytes never render.
///
/// Speed pass (December 16, 2026):
/// - A confirmed permission (the `api.image_access` read, or a Storage download, which Storage itself
///   authorizes) is reused for `AccountContentCache.imageGrantAge` (5 minutes). Any content or privacy
///   change in the app and every return to the foreground drop all grants, so the next reuse asks again.
/// - Verified bytes of every photo kind (post photos, avatars, Recipe photos) go to the bounded disk tier,
///   so a relaunch doesn't re-download them. Reuse still needs a fresh permission.
/// - Validation and decoding run off the main thread, so scrolling never waits on a JPEG decode.
@MainActor enum AuthorizedRemoteImage {
    /// A decoded image that may be shown right now without a request: in memory and recently authorized.
    /// Lets a view render it in its first frame instead of flashing a placeholder.
    static func cachedImage(key: String, action: SocialMediaAction, cache: AccountContentCache?) -> UIImage? {
        guard let cache, let path = action.paths.first, cache.hasImageGrant(grantKey(action.bucket, path)) else { return nil }
        return cache.media.image(key)
    }
    static func load(key: String, action: SocialMediaAction, expectedHash: String? = nil,
                     cache: AccountContentCache?, media: @escaping SocialMediaRequest) async throws -> UIImage {
        guard let path = action.paths.first else { throw AccountFoundationError.invalidResolution }
        do {
            let byteKey = "\(action.bucket)/\(path)"
            var cachedImage = cache?.media.image(key)
            var cachedBytes = cachedImage == nil ? cache?.media.data(byteKey) : nil
            if cachedImage != nil || cachedBytes != nil {
                if try await !requireAccess(action: action, cache: cache, media: media) {
                    // No server permission check: never trust the cache; a fresh Storage download decides.
                    cachedImage = nil; cachedBytes = nil
                }
                try Task.checkCancellation()
            }
            if let cachedImage { return cachedImage }
            let bytes: Data
            let downloaded: Bool
            if let cachedBytes { bytes = cachedBytes; downloaded = false }
            else { bytes = try await media(action); downloaded = true }
            guard expectedHash.map({ RecipePhotoService.digest(bytes) == $0 }) ?? true,
                  let image = await decodeOffMain(bytes, maximumPixels: action.bucket == "profile-photos" ? 360 : 2048)
            else { throw AccountFoundationError.invalidResolution }
            try Task.checkCancellation()
            if downloaded {
                cache?.media.store(bytes, key: byteKey)
                // Storage authorized this download for this viewer just now.
                cache?.recordImageGrant(grantKey(action.bucket, path))
            }
            cache?.media.storeImage(image, key: key)
            return image
        } catch {
            if !(error is CancellationError) {
                cache?.media.remove(key)
                cache?.media.remove("\(action.bucket)/\(path)")
                cache?.revokeImageGrant(grantKey(action.bucket, path))
            }
            throw error
        }
    }
    /// JPEG validation and a bounded decode on a background thread.
    nonisolated static func decodeOffMain(_ bytes: Data, maximumPixels: Int) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard SocialMediaRules.validJPEG(bytes) else { return nil }
            return RemoteMediaCache.decode(bytes, maximumPixels: maximumPixels)
        }.value
    }
    static func grantKey(_ bucket: String, _ path: String) -> String { "\(bucket)/\(path)" }
    /// Also gates non-view callers such as sharing/export before returning cached bytes.
    static func bytes(key: String, action: SocialMediaAction, cache: AccountContentCache,
                      media: @escaping SocialMediaRequest) async throws -> Data {
        do {
            // A download that isn't cached is authorized by Storage itself, so only a cache hit needs the
            // separate permission read (one round trip saved per cold photo, and no dependency on it).
            if cache.media.data(key) != nil {
                if try await !requireAccess(action: action, cache: cache, media: media) {
                    cache.media.remove(key)
                }
                try Task.checkCancellation()
            }
            return try await cache.media.load(key) { try await media(action) }
        } catch {
            cache.media.remove(key)
            throw error
        }
    }
    /// True when the server confirmed access; false when this server has no permission check
    /// (`api.image_access` not deployed), so the caller must re-download instead of reusing the cache.
    /// Throws when access is denied or the check fails.
    private static func requireAccess(action: SocialMediaAction, cache: AccountContentCache?,
                                      media: @escaping SocialMediaRequest) async throws -> Bool {
        guard let path = action.paths.first else { throw AccountFoundationError.invalidResolution }
        if ImageAccessCheck.unavailableThisSession { return false }
        let grant = grantKey(action.bucket, path)
        if cache?.hasImageGrant(grant) == true { return true }
        do {
            if let cache {
                _ = try await cache.coalesced("image-access/\(action.bucket)/\(path)") { try await media(.authorize(bucket: action.bucket, path: path)) }
                cache.recordImageGrant(grant)
            } else { _ = try await media(.authorize(bucket: action.bucket, path: path)) }
            return true
        } catch is ImageAccessCheck.Unavailable {
            ImageAccessCheck.unavailableThisSession = true
            return false
        }
    }
}

/// The server-side permission read that gates cache reuse (`api.image_access`).
@MainActor enum ImageAccessCheck {
    /// The hosted project doesn't have the function yet (pending migration).
    struct Unavailable: Error {}
    /// Remembered for the session so a missing function costs one failed request, not one per photo.
    static var unavailableThisSession = false
    /// PostgREST "function not in schema cache" or PostgreSQL undefined_function.
    nonisolated static func isMissingFunction(code: String?) -> Bool { code == "PGRST202" || code == "42883" }
}

/// Re-entering the app or receiving a privacy/content change requires fresh access.
/// `refresh(clearsShown)`: a content/privacy change hides what is shown until access is confirmed again;
/// a return to the app keeps the photo on screen while it is re-checked (no placeholder flash on every
/// return), and a failed check still clears it.
struct RemoteImageRefresh: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let refresh: (_ clearsShown: Bool) -> Void
    func body(content: Content) -> some View {
        content.onChange(of: phase) { _, next in if next == .active { refresh(false) } }
            .onReceive(NotificationCenter.default.publisher(for: .socialContentChanged)) { _ in refresh(true) }
    }
}
