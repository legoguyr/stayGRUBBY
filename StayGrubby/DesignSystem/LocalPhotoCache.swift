import UIKit
import ImageIO

/// Decoded local cook photos, held in memory so lists, Grub Rank and ranking cards show a photo in their
/// first frame instead of a placeholder that fades in (speed pass, December 16, 2026).
///
/// - Memory only. The photo files in `StayGrubbyMedia` stay the only stored copy, so this adds no disk use.
/// - A strict least-recently-used store with a hard 40 MB cap (`MemoryLRU`); a memory warning empties it.
/// - Files are read and decoded off the main thread, already decoded for display (no first-draw hitch).
/// - Keys are the media root plus the photo's file name. Local photo file names carry a unique photo ID and
///   are never reused (`LocalPhotoStore.write` refuses an existing name), so an entry can't go stale.
@MainActor final class LocalPhotoCache {
    static let shared = LocalPhotoCache()
    nonisolated static let memoryLimit = 40 * 1_024 * 1_024
    private let images: MemoryLRU<UIImage>
    private var inFlight: [String: Task<UIImage?, Never>] = [:]
    private var memoryObserver: NSObjectProtocol?
    var memoryUsage: Int { images.totalCost }

    init(memoryLimit: Int = LocalPhotoCache.memoryLimit) {
        images = MemoryLRU(limit: memoryLimit)
        memoryObserver = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.images.removeAll() }
        }
    }
    deinit { if let memoryObserver { NotificationCenter.default.removeObserver(memoryObserver) } }

    nonisolated static func key(root: URL?, filename: String) -> String { "\(root?.path ?? "default")|\(filename)" }
    nonisolated static func key(prepared: PreparedCookingPhoto, thumbnail: Bool) -> String {
        "prepared|\(prepared.id.uuidString)|\(thumbnail ? "thumbnail" : "display")"
    }

    /// Synchronous: lets a view render a cached photo without a placeholder frame.
    func image(_ key: String) -> UIImage? { images.value(key) }

    /// The decoded photo for `key`, loading `data` off the main thread once; concurrent loads share one decode.
    func load(_ key: String, data: @escaping @Sendable () -> Data?) async -> UIImage? {
        if let hit = images.value(key) { return hit }
        if let running = inFlight[key] { return await running.value }
        let task = Task<UIImage?, Never> {
            await Task.detached(priority: .userInitiated) { data().flatMap(Self.decode) }.value
        }
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil
        if let image { store(image, key: key) }
        return image
    }

    func removeAll() { images.removeAll() }

    func store(_ image: UIImage, key: String) {
        images.insert(image, key: key, cost: Int(image.size.width * image.scale * image.size.height * image.scale * 4))
    }

    /// A fully decoded bitmap (no lazy decode on first draw). Local files are already display-sized.
    nonisolated static func decode(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: LocalPhotoStore.displayMaximumPixels * 2,
              ] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }
}
