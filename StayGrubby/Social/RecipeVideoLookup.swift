import Foundation
import Supabase
import SwiftUI

/// A video YouTube found. `playable` is false when its owner blocks other apps or it is made for kids.
nonisolated struct YouTubeVideo: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var creator: String
    var seconds: Int?
    var playable: Bool
    var video: RecipeVideo { RecipeVideo(.youtube, id, title: title.isEmpty ? nil : title, creator: creator.isEmpty ? nil : creator) }
    var picture: URL? { URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") }
    var length: String? {
        guard let seconds else { return nil }
        let value = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)
        return seconds >= 3600 ? "\(seconds / 3600):\(value)" : value.hasPrefix("0") ? String(value.dropFirst()) : value
    }
}
nonisolated enum YouTubeRequest: Sendable { case search(String), check(String) }

nonisolated enum RecipeVideoError: Error, Equatable {
    case unsupported, unavailable, blocked, searchLimit, youTubeResting, youTubeOff, connection
    var message: String {
        switch self {
        case .unsupported: "That isn’t a link to one YouTube, TikTok or Instagram video. Open the video, tap Share, then Copy Link."
        case .unavailable: "That video is private or was removed, so it can’t play here."
        case .blocked: "YouTube doesn’t allow that video to play in other apps, or it’s made for kids. Try a different one."
        case .searchLimit: "You’ve reached today’s YouTube searches. You can still paste a link."
        case .youTubeResting: "YouTube is resting until tomorrow. TikTok and Instagram links still work."
        case .youTubeOff: "YouTube isn’t available right now. TikTok and Instagram links still work."
        case .connection: "Couldn’t reach the video. Check your connection and try again."
        }
    }
}

/// Finds and checks videos for the Add a Video window. YouTube goes through the `recipe-videos` Edge Function
/// (its free key stays on the server); link details come straight from the service, with no account and no cookies.
struct RecipeVideoFinder {
    var youTube: @MainActor @Sendable (YouTubeRequest) async throws -> [YouTubeVideo]
    var details: @MainActor @Sendable (RecipeVideo) async throws -> RecipeVideo = { try await RecipeVideoDetails.load($0) }
    var follow: @MainActor @Sendable (URL) async throws -> RecipeVideo = { try await RecipeVideoDetails.follow($0) }

    /// A pasted link → one video that can play here, with its name and creator when the service gives them.
    @MainActor func video(from text: String) async throws -> RecipeVideo {
        var video: RecipeVideo
        switch RecipeVideoLink.read(text) {
        case .video(let found): video = found
        case .short(let link): video = try await follow(link)
        case .unsupported: throw RecipeVideoError.unsupported
        }
        if video.known == .youtube {
            guard let found = try await youTube(.check(video.id)).first else { throw RecipeVideoError.unavailable }
            guard found.playable else { throw RecipeVideoError.blocked }
            video.title = found.video.title; video.creator = found.video.creator
            return video
        }
        return try await details(video)
    }
}
private struct RecipeVideoFinderKey: EnvironmentKey { static let defaultValue: RecipeVideoFinder? = nil }
extension EnvironmentValues {
    var recipeVideoFinder: RecipeVideoFinder? { get { self[RecipeVideoFinderKey.self] } set { self[RecipeVideoFinderKey.self] = newValue } }
}

@MainActor enum RecipeVideoDetails {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12; configuration.httpShouldSetCookies = false; configuration.httpCookieAcceptPolicy = .never
        return URLSession(configuration: configuration)
    }()
    nonisolated struct Answer: Decodable { var title: String?; var author_name: String?; var author_unique_id: String?; var html: String? }

    static func load(_ video: RecipeVideo) async throws -> RecipeVideo {
        guard let link = video.link, let service = video.known else { throw RecipeVideoError.unsupported }
        let endpoint = switch service {
        case .youtube: "https://www.youtube.com/oembed"
        case .tiktok: "https://www.tiktok.com/oembed"
        case .instagram: "https://graph.facebook.com/v25.0/instagram_oembed"
        }
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(from: URL(string: endpoint)!.appending(queryItems: [.init(name: "url", value: link.absoluteString)])) }
        catch is CancellationError { throw CancellationError() } catch { try Task.checkCancellation(); throw RecipeVideoError.connection }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, data.count < 200_000, let answer = try? JSONDecoder().decode(Answer.self, from: data) else {
            throw status == 429 || status >= 500 ? RecipeVideoError.connection : .unavailable
        }
        return named(video, answer)
    }
    nonisolated static func named(_ video: RecipeVideo, _ answer: Answer) -> RecipeVideo {
        var value = video
        value.title = clean(answer.title) ?? video.title
        let handle = clean(answer.author_unique_id).map { $0.hasPrefix("@") ? $0 : "@" + $0 }
        // Instagram's answer only names the account inside its embed text.
        let inText = video.known == .instagram ? answer.html?.firstMatch(of: /\(@([A-Za-z0-9._]{1,40})\)/).map { "@" + $0.output.1 } : nil
        value.creator = handle ?? video.creator ?? inText ?? clean(answer.author_name)
        return value
    }
    nonisolated private static func clean(_ text: String?) -> String? {
        guard let text = text?.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return String(text.prefix(120))
    }

    /// Follows a short link only as far as the address of the video; the video's page itself is never loaded.
    static func follow(_ link: URL) async throws -> RecipeVideo {
        let redirects = Redirects()
        do { _ = try await session.data(from: link, delegate: redirects) }
        catch is CancellationError { throw CancellationError() } catch { if redirects.found == nil { try Task.checkCancellation(); throw RecipeVideoError.connection } }
        guard let found = redirects.found else { throw RecipeVideoError.unsupported }
        return found
    }
    nonisolated private final class Redirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let lock = NSLock(); private var video: RecipeVideo?; private var hops = 0
        var found: RecipeVideo? { lock.withLock { video } }
        // The async form of this method crashes the Swift 6.4 compiler.
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(next(request))
        }
        private func next(_ request: URLRequest) -> URLRequest? {
            guard let url = request.url, url.scheme == "https" else { return nil }
            return lock.withLock {
                hops += 1
                switch RecipeVideoLink.read(url.absoluteString) {
                case .video(let found): video = found; return nil
                case .short: return hops < 6 ? request : nil
                case .unsupported: return nil
                }
            }
        }
    }
}

@MainActor protocol RecipeVideoBackend: AccountBackend { func youTube(_ request: YouTubeRequest) async throws -> [YouTubeVideo] }
extension SupabaseAccountBackend: RecipeVideoBackend {
    func youTube(_ request: YouTubeRequest) async throws -> [YouTubeVideo] {
        guard let user = client.auth.currentSession?.user.id else { throw RecipeVideoError.connection }
        struct Input: Encodable { var action: String; var query: String?; var id: String? }
        struct Output: Decodable { let videos: [YouTubeVideo] }
        let input = switch request {
        case .search(let query): Input(action: "search", query: String(query.prefix(100)))
        case .check(let id): Input(action: "check", id: id)
        }
        let output: Output
        do { output = try await client.functions.invoke("recipe-videos", options: FunctionInvokeOptions(body: input)) }
        catch FunctionsError.httpError(let code, let data) { throw Self.failure(code, data) }
        catch is CancellationError { throw CancellationError() }
        catch { try Task.checkCancellation(); throw RecipeVideoError.connection }
        try Task.checkCancellation()
        guard client.auth.currentSession?.user.id == user else { throw AccountFoundationError.identityChanged }
        return output.videos
    }
    nonisolated static func failure(_ status: Int, _ data: Data) -> RecipeVideoError {
        struct Body: Decodable { let error: String }
        return switch (try? JSONDecoder().decode(Body.self, from: data))?.error {
        case "search_limit": .searchLimit
        case "youtube_resting": .youTubeResting
        case "not_found": .unavailable
        default: .youTubeOff
        }
    }
}
