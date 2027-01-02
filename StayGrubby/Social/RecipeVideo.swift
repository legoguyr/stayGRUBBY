import Foundation

/// A cooking video on a Recipe (owner decision, January 1, 2027): YouTube, TikTok or Instagram, up to three.
/// Only the service and its video ID are kept, never the video, a picture or a link, so a saved value can only
/// ever mean one video on one of these services. The server checks the same shape (`staygrubby.recipe_content`).
nonisolated struct RecipeVideo: Codable, Hashable, Identifiable, Sendable {
    /// Text, not an enum: a service added later must not make the whole Recipe unreadable on this version.
    var service: String
    var id: String
    var title: String? = nil
    var creator: String? = nil
    /// Upright video (TikTok, Reels, Shorts).
    var tall: Bool? = nil
    static let limit = 3
}
nonisolated enum RecipeVideoService: String, CaseIterable, Sendable {
    case youtube, tiktok, instagram
    var name: String { switch self { case .youtube: "YouTube"; case .tiktok: "TikTok"; case .instagram: "Instagram" } }
}
extension RecipeVideo {
    init(_ service: RecipeVideoService, _ id: String, title: String? = nil, creator: String? = nil, tall: Bool = false) {
        self.init(service: service.rawValue, id: id, title: title, creator: creator, tall: tall ? true : nil)
    }
    nonisolated var known: RecipeVideoService? { RecipeVideoService(rawValue: service) }
    nonisolated var isTall: Bool { tall == true || known == .tiktok || known == .instagram }
    nonisolated var name: String { title ?? creator.map { "Video by \($0)" } ?? "\(known?.name ?? "Cooking") video" }
    nonisolated var detail: String { [known?.name, title == nil ? nil : creator].compactMap { $0 }.joined(separator: " · ") }
    /// Opens in the service's own app or website.
    nonisolated var link: URL? {
        switch known {
        case .youtube: URL(string: "https://www.youtube.com/watch?v=\(id)")
        // TikTok finds the video by its number; the name before it only has to be present.
        case .tiktok: URL(string: "https://www.tiktok.com/@\(creator.flatMap { $0.hasPrefix("@") ? String($0.dropFirst()) : nil }.flatMap { $0.wholeMatch(of: /[A-Za-z0-9._]+/) != nil ? $0 : nil } ?? "tiktok")/video/\(id)")
        case .instagram: URL(string: "https://www.instagram.com/reel/\(id)/")
        case nil: nil
        }
    }
    nonisolated func isSame(_ other: RecipeVideo) -> Bool { service == other.service && id == other.id }
}
extension RecipeContent {
    /// Videos this version can play.
    var playableVideos: [RecipeVideo] { (videos ?? []).filter { $0.known != nil } }
}

/// Reads a pasted or shared link. Everything except the video itself (playlists, tracking) is dropped.
nonisolated enum RecipeVideoLink: Equatable, Sendable {
    case video(RecipeVideo)
    /// A "Copy Link" short link that has to be followed once to learn its video.
    case short(URL)
    case unsupported

    static func read(_ text: String) -> RecipeVideoLink {
        // Share sheets sometimes copy a sentence around the link.
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        for word in words.prefix(60) {
            if case let found = read(word: word), found != .unsupported { return found }
        }
        return .unsupported
    }
    private static func read(word: String) -> RecipeVideoLink {
        let lower = word.lowercased()
        let text = lower.hasPrefix("https://") || lower.hasPrefix("http://") ? word : "https://" + word
        guard let parts = URLComponents(string: text), parts.user == nil, parts.port == nil, var host = parts.host?.lowercased() else { return .unsupported }
        for prefix in ["www.", "m."] where host.hasPrefix(prefix) { host = String(host.dropFirst(prefix.count)) }
        let path = parts.path.split(separator: "/").map(String.init)
        func short() -> RecipeVideoLink {
            var secure = parts; secure.scheme = "https"; secure.fragment = nil
            return secure.url.map(RecipeVideoLink.short) ?? .unsupported
        }
        switch host {
        case "youtu.be": return youtube(path.first)
        case "youtube.com", "music.youtube.com", "youtube-nocookie.com":
            if path.first == "watch" { return youtube(parts.queryItems?.first { $0.name == "v" }?.value) }
            if let kind = path.first, ["shorts", "embed", "live", "v"].contains(kind), path.count > 1 { return youtube(path[1], tall: kind == "shorts") }
        case "tiktok.com":
            if let at = path.firstIndex(of: "video"), path.indices.contains(at + 1), path[at + 1].wholeMatch(of: /[0-9]{5,25}/) != nil {
                let creator = path[0].wholeMatch(of: /@[A-Za-z0-9._]{1,40}/) != nil ? path[0] : nil
                return .video(RecipeVideo(.tiktok, path[at + 1], creator: creator, tall: true))
            }
            if path.count == 2, path[0] == "t" { return short() }
        case "vm.tiktok.com", "vt.tiktok.com": if path.count == 1 { return short() }
        case "instagram.com":
            // First: "/share/reel/…" carries a share code, not the video's own ID.
            if path.first == "share", path.count > 1 { return short() }
            if let at = path.firstIndex(where: { ["reel", "reels", "p", "tv"].contains($0) }), at <= 1, path.indices.contains(at + 1),
               path[at + 1].wholeMatch(of: /[A-Za-z0-9_-]{5,40}/) != nil { return .video(RecipeVideo(.instagram, path[at + 1], tall: true)) }
        default: break
        }
        return .unsupported
    }
    private static func youtube(_ id: String?, tall: Bool = false) -> RecipeVideoLink {
        guard let id, id.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil else { return .unsupported }
        return .video(RecipeVideo(.youtube, id, tall: tall))
    }
}

/// What keeps the player on one video. The page is ours and holds one service player; nothing else may open in it.
nonisolated enum RecipeVideoPolicy {
    /// YouTube asks apps to say who they are with the app's own identifier.
    static let origin = "https://com.guyrettig.staygrubby"

    static func allows(_ url: URL, mainFrame: Bool, tapped: Bool, video: RecipeVideo) -> Bool {
        if mainFrame { return !tapped && (url.absoluteString == "about:blank" || url.absoluteString == origin || url.absoluteString == origin + "/") }
        // A tapped link never replaces the video: profiles, hashtags, sounds and "more" pages stay shut.
        guard !tapped else { return false }
        guard let scheme = url.scheme?.lowercased() else { return false }
        if ["about", "blob", "data"].contains(scheme) { return true }
        guard scheme == "https", let host = url.host()?.lowercased() else { return false }
        func on(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }
        let path = url.path()
        switch video.known {
        case .youtube:
            if on("youtube.com") || on("youtube-nocookie.com") { return path == "/embed/\(video.id)" || path.hasPrefix("/embed/\(video.id)/") }
            // YouTube doesn't allow an app to block the frames its ads use.
            return on("google.com") || on("doubleclick.net") || on("googlesyndication.com")
        case .tiktok: return on("tiktok.com") && path.hasPrefix("/player/v1/\(video.id)")
        case .instagram: return on("instagram.com") && ["/reel/\(video.id)/embed", "/p/\(video.id)/embed"].contains { path.hasPrefix($0) }
        case nil: return false
        }
    }

    /// The page around the one player. IDs are checked again here because they become part of the page.
    static func page(_ video: RecipeVideo) -> String? {
        guard let service = video.known, video.id.wholeMatch(of: /[A-Za-z0-9_-]{5,40}/) != nil else { return nil }
        let player: String
        switch service {
        case .youtube:
            // YouTube's documented player. Any video other than this one (its "More videos" row) is turned back.
            player = """
            <div id="player"></div><script>
            const id="\(video.id)";let player;
            function onYouTubeIframeAPIReady(){player=new YT.Player("player",{host:"https://www.youtube-nocookie.com",videoId:id,width:"100%",height:"100%",
             playerVars:{autoplay:1,playsinline:1,rel:0,origin:"\(origin)"},
             events:{onStateChange:e=>{const now=player.getVideoData&&player.getVideoData().video_id;
              if(now&&now!==id){player.stopVideo();tell("other");}else if(e.data===0)tell("ended");else if(e.data===1)tell("playing");},onError:e=>tell("failed:"+e.data)}});}
            </script><script src="https://www.youtube.com/iframe_api" onerror="tell('failed')"></script>
            """
        case .tiktok:
            player = """
            <iframe allow="autoplay; encrypted-media; fullscreen" allowfullscreen scrolling="no" src="https://www.tiktok.com/player/v1/\(video.id)?autoplay=1&rel=0&description=0&music_info=0&loop=0"></iframe><button id="paused" hidden>Keep Watching</button><script>
            // On pause TikTok fills its player with the creator's other videos. This shows a plain pause screen instead.
            const frame=document.querySelector("iframe"),paused=document.getElementById("paused");let wait;
            function pause(on){clearTimeout(wait);if(!on){paused.hidden=true;frame.style.visibility="visible";return;}
             wait=setTimeout(()=>{paused.hidden=false;frame.style.visibility="hidden";},150);}
            paused.onclick=()=>{pause(false);frame.contentWindow.postMessage({type:"play","x-tiktok-player":true},"https://www.tiktok.com");};
            addEventListener("message",e=>{if(e.origin!=="https://www.tiktok.com"||!e.data||!e.data["x-tiktok-player"])return;
             if(e.data.type==="onStateChange"){pause(e.data.value===2);if(e.data.value===0)tell("ended");if(e.data.value===1)tell("playing");}
             // 3002 only means it waits for a tap on its own play button. `onError` is retired.
             const code=(e.data.value||{}).errorCode;if(e.data.type==="onPlayerError"&&code!==3002)tell("failed:"+code);});
            </script>
            """
        case .instagram:
            player = """
            <iframe allow="autoplay; encrypted-media; fullscreen" allowfullscreen scrolling="no" src="https://www.instagram.com/reel/\(video.id)/embed/"></iframe>
            """
        }
        return """
        <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;overflow:hidden;background:\(service == .instagram ? "#fff" : "#000")}iframe,#player{display:block;width:100%;height:100%;border:0}#paused{position:fixed;inset:0;width:100%;border:0;background:#000;color:#fff;font:600 17px -apple-system}#paused[hidden]{display:none}</style>
        <script>function tell(x){webkit.messageHandlers.video.postMessage(x)}</script></head><body>\(player)</body></html>
        """
    }
}
