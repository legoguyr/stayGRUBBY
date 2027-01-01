import Foundation

/// Saved copies of screens (speed round 2, January 1, 2027), so a screen opens with what it showed last
/// time, even after the app was closed, while a fresh read runs behind it.
///
/// - Lives in the account's own remote-media folder (`Library/Caches/StayGrubbyRemoteMedia/<account>/screens/`),
///   so it shares that folder's lifecycle: excluded from backup, reclaimable by iOS, removed on sign-out,
///   account switch and account deletion, and by Settings › Clear Saved Data.
/// - Never canonical. A saved screen is only shown while the real read refreshes it; a snapshot older
///   than `maximumAge` is never shown. Photos inside it still need a fresh server permission
///   (`AuthorizedRemoteImage`), so a photo from someone who blocked you or a deleted post never renders.
/// - Hard limits: one snapshot at most `snapshotLimit` bytes, the folder at most `totalLimit` (oldest
///   removed first).
/// - Shared piece: any screen (The Pass today; Discover, Recipe lists next) stores its first page with
///   `write(_:name:)` and seeds itself with `read(_:as:)`. Names are short lowercase keys.
@MainActor final class ScreenSnapshotStore {
    nonisolated static let folder = "screens"
    nonisolated static let snapshotLimit = 1_024 * 1_024
    nonisolated static let totalLimit = 6 * 1_024 * 1_024
    nonisolated static let maximumAge: TimeInterval = 48 * 3_600
    let directory: URL?

    init(mediaDirectory: URL?) {
        directory = mediaDirectory?.appendingPathComponent(Self.folder, isDirectory: true)
        if let directory { try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
    }

    nonisolated static func validName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 64 && name.allSatisfy { ($0.isLetter && $0.isLowercase && $0.isASCII) || $0.isNumber || $0 == "-" }
    }
    private func file(_ name: String) -> URL? {
        guard let directory, Self.validName(name) else { return nil }
        return directory.appendingPathComponent("\(name).json", isDirectory: false)
    }

    /// The saved value and when it was saved, if it exists, decodes and is younger than `maximumAge`.
    func read<Value: Decodable>(_ name: String, as type: Value.Type, now: Date = .now) -> (value: Value, savedAt: Date)? {
        guard let url = file(name),
              let saved = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return nil }
        let age = now.timeIntervalSince(saved)
        guard age >= 0, age < Self.maximumAge,
              let data = try? Data(contentsOf: url), data.count <= Self.snapshotLimit,
              let value = try? JSONDecoder().decode(Value.self, from: data) else {
            if let url = file(name) { try? FileManager.default.removeItem(at: url) }
            return nil
        }
        return (value, saved)
    }

    /// Saves `value` off the main thread. Too-large values are not saved (and any older copy is removed).
    /// `waits`: tests write synchronously.
    func write<Value: Encodable>(_ value: Value, name: String, waits: Bool = false) {
        guard let url = file(name), let directory else { return }
        guard let data = try? JSONEncoder().encode(value), data.count <= Self.snapshotLimit else {
            try? FileManager.default.removeItem(at: url); return
        }
        let limit = Self.totalLimit
        let save: @Sendable () -> Void = {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            Self.trim(directory: directory, limit: limit)
        }
        if waits { save() } else { Task.detached(priority: .utility) { save() } }
    }

    func remove(_ name: String) { if let url = file(name) { try? FileManager.default.removeItem(at: url) } }
    func removeAll() {
        guard let directory else { return }
        for url in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: url)
        }
    }
    var diskUsage: Int { Self.files(in: directory).reduce(0) { $0 + $1.size } }

    nonisolated private static func files(in directory: URL?) -> [(url: URL, size: Int, date: Date)] {
        guard let directory, let urls = try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else { return [] }
        return urls.map { url in
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return (url, values?.fileSize ?? 0, values?.contentModificationDate ?? .distantPast)
        }
    }
    /// Oldest snapshots leave first until the folder fits `limit`.
    nonisolated static func trim(directory: URL, limit: Int) {
        var entries = files(in: directory).sorted { $0.date < $1.date }
        var total = entries.reduce(0) { $0 + $1.size }
        while total > limit, !entries.isEmpty {
            let oldest = entries.removeFirst()
            try? FileManager.default.removeItem(at: oldest.url); total -= oldest.size
        }
    }
}
