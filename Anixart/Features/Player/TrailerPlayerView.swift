import SwiftUI
import WebKit
import AnixartKit

/// The page a trailer or an article video is played on, built the way the Android
/// `EmbedActivity` builds it: a hosting's player is never opened as a bare page.
/// YouTube runs through its iframe API on a `https://youtube.com` base (the app's
/// `player_youtube.html`), everything else sits in a full-size iframe
/// (`player_default.html`).
enum TrailerPage {
    struct Page: Equatable {
        let html: String
        let baseURL: URL?
    }

    static func page(for url: URL) -> Page {
        if let id = youTubeID(url) {
            return Page(html: document(youTubeBody(id)), baseURL: URL(string: "https://youtube.com"))
        }
        // The API hands out `http://` player links; the frame is loaded over TLS.
        return Page(html: document("<iframe src=\"\(escaped(secure(url).absoluteString))\" allow=\"autoplay; fullscreen\" allowfullscreen></iframe>"),
                    baseURL: URL(string: "https://vk.com"))
    }

    /// The eleven-character video id of a `youtu.be`, `/embed/`, `/shorts/` or `watch?v=` link.
    static func youTubeID(_ url: URL) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }
        let candidate: String?
        if host == "youtu.be" {
            candidate = path.first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com")
                    || host == "youtube-nocookie.com" || host.hasSuffix(".youtube-nocookie.com") {
            if path.count >= 2, ["embed", "v", "shorts", "live"].contains(path[0]) { candidate = path[1] }
            else {
                candidate = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first { $0.name == "v" }?.value
            }
        } else {
            return nil
        }
        // The id goes into a script, so nothing but its own alphabet is let through.
        guard let id = candidate, id.count == 11,
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        return id
    }

    static func secure(_ url: URL) -> URL {
        guard url.scheme?.lowercased() == "http",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        components.scheme = "https"
        return components.url ?? url
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func youTubeBody(_ id: String) -> String {
        """
        <div id="player"></div>
        <script src="https://www.youtube.com/iframe_api"></script>
        <script>
          var player;
          function onYouTubeIframeAPIReady() {
            player = new YT.Player("player", {
              width: "100%", height: "100%", videoId: "\(id)",
              playerVars: { autoplay: 1, playsinline: 1, controls: 1, rel: 1, iv_load_policy: 3 },
              events: { onReady: function (event) { event.target.playVideo(); } }
            });
          }
        </script>
        """
    }

    private static func document(_ body: String) -> String {
        """
        <!DOCTYPE html>
        <html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
        <style>
          html, body { margin: 0; width: 100%; height: 100%; background: #000; }
          iframe { position: absolute; top: 0; left: 0; width: 100% !important; height: 100% !important; border: 0; }
        </style>
        </head><body>
        \(body)
        </body></html>
        """
    }
}

@MainActor
struct TrailerPlayerView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsPictureInPictureMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.scrollView.isScrollEnabled = false
        load(url, in: webView, context.coordinator)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.loaded != url { load(url, in: webView, context.coordinator) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        // Stops the sound once the sheet is gone.
        webView.loadHTMLString("", baseURL: nil)
    }

    private func load(_ url: URL, in webView: WKWebView, _ coordinator: Coordinator) {
        coordinator.loaded = url
        let page = TrailerPage.page(for: url)
        webView.loadHTMLString(page.html, baseURL: page.baseURL)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loaded: URL?

        /// A tap inside the player must not turn the sheet into a website.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let scheme = navigationAction.request.url?.scheme?.lowercased()
            let isWeb = scheme == nil || scheme == "http" || scheme == "https" || scheme == "about"
            decisionHandler(navigationAction.navigationType == .linkActivated || !isWeb ? .cancel : .allow)
        }
    }
}
