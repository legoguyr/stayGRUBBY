import Foundation
import Testing
import UIKit
@testable import StayGrubby

/// Speed round 2 (January 1, 2027): screens saved on the phone, a larger bounded photo cache and
/// Settings › Clear Saved Data that never touches the cooking library or the owner's own photos.
@Suite(.serialized) @MainActor struct SpeedRoundTwoTests {
    private func scratch() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("speed2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func post(_ title: String = "Shakshuka") -> SocialPost {
        SocialPost(id: UUID(), author: .init(id: UUID(), displayName: "Cook", username: "cook", relationship: .friends), title: title,
                   versionTitle: nil, scoreText: nil, achievement: nil, createdAt: 1, photoPath: nil, published: true, isAuthor: false, moderationState: "active")
    }
    private var me: SocialIdentity { SocialIdentity(displayName: "Me", username: "me", discoverable: true) }

    @Test func snapshotsRoundTripExpireAndRejectBadNames() throws {
        let root = try scratch(); defer { try? FileManager.default.removeItem(at: root) }
        let store = ScreenSnapshotStore(mediaDirectory: root)
        store.write(["a", "b"], name: "discover-first-page", waits: true)
        #expect(store.read("discover-first-page", as: [String].self)?.value == ["a", "b"])
        #expect(store.read("discover-first-page", as: [String].self, now: .now.addingTimeInterval(ScreenSnapshotStore.maximumAge + 60)) == nil,
                "An old snapshot is never shown")
        #expect(!ScreenSnapshotStore.validName("../escape") && !ScreenSnapshotStore.validName("Upper") && ScreenSnapshotStore.validName("the-pass"))
        store.write(["x"], name: "../escape", waits: true)
        #expect(store.diskUsage <= ScreenSnapshotStore.totalLimit)
    }

    @Test func snapshotFolderStaysWithinItsTotalLimit() throws {
        let root = try scratch(); defer { try? FileManager.default.removeItem(at: root) }
        let big = String(repeating: "x", count: 900_000)
        for index in 0..<10 { ScreenSnapshotStore(mediaDirectory: root).write(big, name: "screen-\(index)", waits: true) }
        #expect(ScreenSnapshotStore(mediaDirectory: root).diskUsage <= ScreenSnapshotStore.totalLimit)
    }

    @Test func thePassIsSavedAndOpensStaleOnTheNextLaunch() throws {
        let root = try scratch(); defer { try? FileManager.default.removeItem(at: root) }
        let first = AccountContentCache(mediaDirectory: root)
        first.pass.store(PassSnapshot(posts: [post()], cursor: nil, hasMore: false, identity: me, friendCount: 2))
        // The real save is off the main thread; write the same value synchronously for the test.
        first.screens.write(try #require(first.pass.value), name: AccountContentCache.passSnapshotName, waits: true)
        let relaunched = AccountContentCache(mediaDirectory: root)
        #expect(relaunched.pass.value?.posts.first?.title == "Shakshuka")
        #expect(!relaunched.pass.isFresh() && relaunched.passRestoredFromDisk, "A saved page is shown but always refreshed")
        // A remote-media cache opened over the same folder keeps the saved screens.
        _ = RemoteMediaCache(directory: root)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent(ScreenSnapshotStore.folder).path))
    }

    @Test func clearingSavedDataLeavesTheCookingLibraryAndOwnPhotosAlone() throws {
        let base = try scratch(); defer { try? FileManager.default.removeItem(at: base) }
        let own = base.appendingPathComponent("StayGrubbyMedia", isDirectory: true)
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        let ownPhoto = own.appendingPathComponent("mine-display.jpg")
        try Data("own photo".utf8).write(to: ownPhoto)
        let mediaRoot = base.appendingPathComponent("RemoteMedia", isDirectory: true)
        let cache = AccountContentCache(mediaDirectory: mediaRoot)
        cache.media.store(Data(repeating: 1, count: 2_000), key: "social-photos/a/b.jpg")
        cache.screens.write(["saved"], name: "the-pass", waits: true)
        cache.recordImageGrant("social-photos/a/b.jpg")
        #expect(cache.savedDataBytes > 0)
        cache.clearSavedData()
        #expect(cache.savedDataBytes == 0 && cache.media.data("social-photos/a/b.jpg") == nil && !cache.hasImageGrant("social-photos/a/b.jpg"))
        #expect(!cache.pass.hasValue && cache.screens.read("the-pass", as: [String].self) == nil)
        #expect(FileManager.default.fileExists(atPath: ownPhoto.path), "Your own photos are never cleared")
    }

    @Test func photoCacheLimitsAreLargerButStillHard() {
        #expect(RemoteMediaCache.diskLimit == 300 * 1_024 * 1_024 && RemoteMediaCache.lowStorageDiskLimit < RemoteMediaCache.diskLimit)
        #expect(RemoteMediaCache.adaptiveDiskLimit(for: nil) == RemoteMediaCache.diskLimit)
    }
}
