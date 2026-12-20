import SwiftUI
import UIKit
import WebKit
import AnixartKit

/// The Telegram authorization page. The person confirms there (or in their Telegram
/// app, which the page opens); the return address is caught before it loads.
@MainActor
struct TelegramLoginView: View {
    @Environment(\.dismiss) private var dismiss
    /// Receives the `id_token`.
    let onToken: (String) -> Void
    @State private var verifier = TelegramOAuth.makeVerifier()
    @State private var isExchanging = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if let failure {
                    StatusMessageView(title: "Не удалось войти через Telegram", message: failure)
                } else if isExchanging {
                    ProgressView("Завершаем вход…")
                } else {
                    TelegramWebView(url: TelegramOAuth.authorizationURL(verifier: verifier)) { result in
                        switch result {
                        case .code(let code): Task { await exchange(code) }
                        case .failure(let message): failure = message
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
            }
            .navigationTitle("Telegram")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
    }

    private func exchange(_ code: String) async {
        guard !isExchanging else { return }
        isExchanging = true
        do {
            let (data, response) = try await URLSession.shared.data(
                for: TelegramOAuth.tokenRequest(code: code, verifier: verifier))
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let token = TelegramOAuth.idToken(from: data) else {
                failure = "Telegram отклонил вход (код \((response as? HTTPURLResponse)?.statusCode ?? -1))."
                isExchanging = false
                return
            }
            onToken(token)
            dismiss()
        } catch {
            failure = error.localizedDescription
            isExchanging = false
        }
    }
}

private struct TelegramWebView: UIViewRepresentable {
    let url: URL
    let onReturn: (TelegramOAuth.Return) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onReturn: onReturn) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // Nothing of the Telegram session stays on the device after this window.
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onReturn: (TelegramOAuth.Return) -> Void
        private var isDone = false

        init(onReturn: @escaping (TelegramOAuth.Return) -> Void) { self.onReturn = onReturn }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            if url.scheme == "tg" {
                _ = await UIApplication.shared.open(url)
                return .cancel
            }
            if let result = TelegramOAuth.parseReturn(url) {
                if !isDone { isDone = true; onReturn(result) }
                return .cancel
            }
            return url.scheme == "https" || url.scheme == "about" ? .allow : .cancel
        }
    }
}
