import Foundation
import Testing
@testable import StayGrubby

@MainActor struct RecipeVideoTests {
    private let yt = RecipeVideo(.youtube, "M7lc1UVf-VE"), tt = RecipeVideo(.tiktok, "6718335390845095173", tall: true), ig = RecipeVideo(.instagram, "DhqgQC-OoLS", tall: true)

    @Test(arguments: [
        ("https://www.youtube.com/watch?v=M7lc1UVf-VE&list=PL123&t=10s", "youtube", "M7lc1UVf-VE"), ("youtu.be/M7lc1UVf-VE?si=abc", "youtube", "M7lc1UVf-VE"),
        ("https://m.youtube.com/shorts/M7lc1UVf-VE", "youtube", "M7lc1UVf-VE"), ("Check this out https://www.tiktok.com/@samplecook/video/6718335390845095173?is_from_webapp=1", "tiktok", "6718335390845095173"),
        ("https://www.instagram.com/reel/DhqgQC-OoLS/?igsh=abc", "instagram", "DhqgQC-OoLS"), ("https://www.instagram.com/staygrubby/reel/DhqgQC-OoLS/", "instagram", "DhqgQC-OoLS"), ("http://instagram.com/p/DhqgQC-OoLS", "instagram", "DhqgQC-OoLS"),
    ]) func readsLinks(text: String, service: String, id: String) {
        guard case .video(let video) = RecipeVideoLink.read(text) else { Issue.record("Not read: \(text)"); return }
        #expect(video.service == service && video.id == id)
    }
    @Test func refusesEverythingThatIsNotOneVideo() {
        for text in ["", "pasta", "https://www.youtube.com/@channel", "https://www.youtube.com/playlist?list=PL1", "https://www.tiktok.com/@samplecook", "https://www.tiktok.com/foryou", "https://www.tiktok.com/@a/photo/6718335390845095173",
                     "https://www.instagram.com/staygrubby/", "https://www.instagram.com/reels/", "https://youtube.com.evil.example/watch?v=M7lc1UVf-VE", "https://youtube.com@evil.example/watch?v=M7lc1UVf-VE", "https://evil.example/reel/DhqgQC-OoLS", "javascript:alert(1)"] {
            #expect(RecipeVideoLink.read(text) == .unsupported, "\(text)")
        }
        for text in ["https://vm.tiktok.com/ZMabc/", "https://www.tiktok.com/t/ZTabc/", "https://www.instagram.com/share/reel/BAabc"] {
            if case .short = RecipeVideoLink.read(text) {} else { Issue.record("Not followed: \(text)") }
        }
    }
    @Test func thePlayerCannotLeaveItsVideo() throws {
        func allows(_ url: String, main: Bool = false, tapped: Bool = false, _ video: RecipeVideo) -> Bool { RecipeVideoPolicy.allows(URL(string: url)!, mainFrame: main, tapped: tapped, video: video) }
        #expect(allows("https://www.youtube-nocookie.com/embed/M7lc1UVf-VE?rel=0", yt)); #expect(allows("https://www.tiktok.com/player/v1/6718335390845095173?rel=0", tt)); #expect(allows("https://www.instagram.com/reel/DhqgQC-OoLS/embed/", ig))
        #expect(allows(RecipeVideoPolicy.origin + "/", main: true, yt))
        for (url, video) in [("https://www.youtube.com/", yt), ("https://www.youtube.com/watch?v=M7lc1UVf-VE", yt), ("https://www.youtube-nocookie.com/embed/aaaaaaaaaaa", yt), ("https://www.youtube.com/shorts/M7lc1UVf-VE", yt),
                             ("https://www.tiktok.com/foryou", tt), ("https://www.tiktok.com/@samplecook", tt), ("https://www.tiktok.com/player/v1/1111111111", tt),
                             ("https://www.instagram.com/reels/", ig), ("https://www.instagram.com/staygrubby/", ig), ("https://www.instagram.com/reel/other12345/embed/", ig), ("http://www.instagram.com/reel/DhqgQC-OoLS/embed/", ig)] {
            #expect(!allows(url, video), "\(url)"); #expect(!allows(url, main: true, video), "\(url)")
        }
        // Even the video's own address is refused when it comes from a tapped link, and nothing replaces the page.
        #expect(!allows("https://www.tiktok.com/player/v1/6718335390845095173", tapped: true, tt)); #expect(!allows("https://www.instagram.com/reel/DhqgQC-OoLS/embed/", main: true, ig))
        #expect(RecipeVideoPolicy.page(RecipeVideo(service: "youtube", id: "\"><script>x")) == nil); #expect(RecipeVideoPolicy.page(RecipeVideo(service: "other", id: "abcdef")) == nil)
        #expect(try #require(RecipeVideoPolicy.page(yt)).contains("youtube-nocookie.com"))
    }
    @Test func onlyLinksAreKeptAndOtherServicesSurvive() throws {
        var content = RecipeContent(title: "Norma"); content.videos = [yt, tt]
        let data = try JSONEncoder().encode(content)
        #expect(try JSONDecoder().decode(RecipeContent.self, from: data) == content); #expect(data.count < 500)
        #expect(!(try #require(String(data: JSONEncoder().encode(RecipeContent(title: "Norma")), encoding: .utf8))).contains("videos"))  // Absent, so the server keeps what it has.
        let later = try JSONDecoder().decode(RecipeVideo.self, from: Data(#"{"service":"newone","id":"abcdef"}"#.utf8))
        content.videos = [later, yt]; #expect(content.playableVideos == [yt]); #expect(later.link == nil)
    }
    @Test func namesComeFromTheService() {
        let instagram = RecipeVideoDetails.named(ig, .init(html: "<a>A post shared by StayGrubby (@staygrubby)</a>"))
        #expect(instagram.creator == "@staygrubby"); #expect(instagram.name == "Video by @staygrubby")
        #expect(RecipeVideoDetails.named(tt, .init(author_name: "Sample", author_unique_id: "samplecook")).creator == "@samplecook")
        #expect(RecipeVideo(.tiktok, "12345", creator: "@a/../x").link?.absoluteString == "https://www.tiktok.com/@tiktok/video/12345")
    }
    @Test func youTubeIsCheckedBeforeItIsAdded() async throws {
        func finder(_ found: [YouTubeVideo]) -> RecipeVideoFinder { RecipeVideoFinder(youTube: { _ in found }, details: { _ in Issue.record("YouTube uses its own check"); throw RecipeVideoError.connection }) }
        let ok = YouTubeVideo(id: yt.id, title: "Norma", creator: "Sample", seconds: 3723, playable: true)
        #expect(ok.length == "1:02:03"); #expect(YouTubeVideo(id: "", title: "", creator: "", seconds: 275, playable: true).length == "4:35")
        #expect(try await finder([ok]).video(from: "https://youtu.be/\(yt.id)").title == "Norma")
        var kids = ok; kids.playable = false
        await #expect(throws: RecipeVideoError.blocked) { try await finder([kids]).video(from: "https://youtu.be/\(yt.id)") }
        await #expect(throws: RecipeVideoError.unavailable) { try await finder([]).video(from: "https://youtu.be/\(yt.id)") }
        #expect(SupabaseAccountBackend.failure(429, Data(#"{"error":"youtube_resting"}"#.utf8)) == .youTubeResting); #expect(SupabaseAccountBackend.failure(404, Data()) == .youTubeOff)
    }
}
