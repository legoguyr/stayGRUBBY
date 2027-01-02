import SwiftUI
import WebKit

/// Plays one video in its service's own player. Nothing loads until this appears, which only happens after a
/// tap; nothing is kept afterwards (no cookies or website data), and the page can't go anywhere else.
struct RecipeVideoPlayer: View {
    let video: RecipeVideo
    @State private var state = Playback.loading
    @State private var attempt = 0
    /// The service's own error number, for support and tests.
    @State private var code = ""
    enum Playback: String { case loading, playing, ended, other, failed }
    var body: some View {
        ZStack {
            Color.black
            switch state {
            // When it ends, the service would fill the player with other videos. This replaces it instead.
            case .ended, .other:
                finished(state == .ended ? "That’s the whole video." : "Only this Recipe’s video plays here.", button: "Watch Again", symbol: "arrow.counterclockwise")
            case .failed:
                finished("\(video.known?.name ?? "The service") can’t play this video here\(code.isEmpty ? "" : " (\(code))").", button: "Try Again", symbol: "arrow.clockwise")
            case .loading, .playing:
                RecipeVideoWeb(video: video, state: $state, code: $code).id(attempt)
            }
        }
        .aspectRatio(ratio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: SGTheme.Radius.card, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recipe-video-player")
        .accessibilityValue(state == .failed ? "failed \(code)" : state.rawValue)
    }
    /// Instagram adds its own bars above and below the video.
    private var ratio: CGFloat { video.known == .instagram ? 9 / 19 : video.isTall ? 9 / 16 : 16 / 9 }
    private func finished(_ text: String, button: String, symbol: String) -> some View {
        VStack(spacing: SGTheme.Space.medium) {
            Text(text).font(SGTheme.TypeRole.body).foregroundStyle(.white).multilineTextAlignment(.center)
            Button { attempt += 1; state = .loading } label: { Label(button, systemImage: symbol) }
                .buttonStyle(SGButtonStyle(prominent: true)).accessibilityIdentifier("recipe-video-again")
        }.padding(SGTheme.Space.medium)
    }
}

private struct RecipeVideoWeb: UIViewRepresentable {
    let video: RecipeVideo
    @Binding var state: RecipeVideoPlayer.Playback
    @Binding var code: String
    @Environment(\.openURL) private var openURL

    func makeCoordinator() -> Coordinator { Coordinator(video: video) }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = [] // The tap that opened the player is the consent.
        configuration.userContentController.add(Relay(context.coordinator), name: "video")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator; view.uiDelegate = context.coordinator
        view.scrollView.isScrollEnabled = false; view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.allowsBackForwardNavigationGestures = false; view.allowsLinkPreview = false
        view.isOpaque = false; view.backgroundColor = .black
        if let page = RecipeVideoPolicy.page(video) { view.loadHTMLString(page, baseURL: URL(string: RecipeVideoPolicy.origin)) }
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.report = { code = $1; state = $0 }
        context.coordinator.open = { openURL($0) }
    }
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading(); view.configuration.userContentController.removeAllScriptMessageHandlers()
        view.loadHTMLString("", baseURL: nil) // Stops the sound at once.
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let video: RecipeVideo
        var report: (RecipeVideoPlayer.Playback, String) -> Void = { _, _ in }
        var open: (URL) -> Void = { _ in }
        init(video: RecipeVideo) { self.video = video }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url, let frame = action.targetFrame else { return .allow } // New windows are decided below.
            let tapped = action.navigationType == .linkActivated || action.navigationType == .formSubmitted
            return RecipeVideoPolicy.allows(url, mainFrame: frame.isMainFrame, tapped: tapped, video: video) ? .allow : .cancel
        }
        /// Nothing opens inside. YouTube requires its own links and ads to work, so those leave for its app or Safari.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if video.known == .youtube, let url = action.request.url, url.scheme == "https" { open(url) }
            return nil
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
            if (error as NSError).code != NSURLErrorCancelled { report(.failed, "") }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { report(.failed, "") }
        func received(_ message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let parts = (message.body as? String)?.split(separator: ":"), let first = parts.first,
                  let next = RecipeVideoPlayer.Playback(rawValue: String(first)) else { return }
            report(next, parts.count > 1 ? String(parts[1].prefix(8)) : "")
        }
    }
    /// The web view keeps its message handler, so it must not keep the coordinator.
    final class Relay: NSObject, WKScriptMessageHandler {
        weak var coordinator: Coordinator?
        init(_ coordinator: Coordinator) { self.coordinator = coordinator }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { coordinator?.received(message) }
    }
}

/// The full window for watching one video.
struct RecipeVideoWatchView: View {
    let video: RecipeVideo
    @State private var start = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    private var service: String { video.known?.name ?? "the service" }
    var body: some View {
        NavigationStack {
            VStack(spacing: SGTheme.Space.stack) {
                Spacer(minLength: 0)
                RecipeVideoPlayer(video: video).id(start).layoutPriority(1)
                Spacer(minLength: 0)
                // Instagram doesn't say when a Reel ends, and its own replay needs Instagram.
                if video.known == .instagram {
                    Button { start += 1 } label: { Label("Start Over", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                        .buttonStyle(SGButtonStyle()).accessibilityIdentifier("recipe-video-start-over")
                }
                if let link = video.link {
                    Button { openURL(link) } label: { Label("Open in \(service)", systemImage: "arrow.up.right.square").frame(maxWidth: .infinity) }
                        .buttonStyle(SGButtonStyle()).accessibilityIdentifier("recipe-video-open")
                }
                RecipeVideoTerms(video: video)
            }
            .padding(SGTheme.Space.medium).frame(maxWidth: .infinity, maxHeight: .infinity).background(SGTheme.ColorToken.background)
            .navigationTitle(video.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("recipe-video-done") } }
        }
    }
}
/// Each service requires its terms beside its player (YouTube also Google's privacy policy).
struct RecipeVideoTerms: View {
    let video: RecipeVideo
    var body: some View {
        if let text { Text(text).font(SGTheme.TypeRole.footnote).foregroundStyle(.secondary).tint(SGTheme.ColorToken.accent).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
    }
    private var text: AttributedString? {
        let links: (String, String)? = switch video.known {
        case .youtube: ("https://www.youtube.com/t/terms", "https://policies.google.com/privacy")
        case .tiktok: ("https://www.tiktok.com/legal/terms-of-service", "https://www.tiktok.com/legal/privacy-policy")
        case .instagram: ("https://help.instagram.com/581066165581870", "https://privacycenter.instagram.com/policy")
        case nil: nil
        }
        guard let links, let name = video.known?.name else { return nil }
        return try? AttributedString(markdown: "Plays from \(name). [Terms](\(links.0)) · [Privacy Policy](\(links.1))")
    }
}
