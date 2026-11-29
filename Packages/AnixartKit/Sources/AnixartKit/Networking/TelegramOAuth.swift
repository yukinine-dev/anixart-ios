import CryptoKit
import Foundation

/// Sign-in with Telegram as the Android app does it when no Telegram client takes the
/// link: OAuth with PKCE on `oauth.telegram.org`, in a web view that catches the return
/// address. The values are the ones the Android app (11 beta 3, `MainActivity`) sets.
/// The resulting `id_token` goes to Anixart's `auth/telegram`.
public enum TelegramOAuth {
    public static let clientID = "8789559054"
    public static let redirectURI = "https://app1593901251-login.tg.dev/tglogin"
    static let scope = "openid profile"
    public static let tokenURL = URL(string: "https://oauth.telegram.org/token")!

    /// 32 random bytes, base64url: the secret that ties the code to this attempt.
    public static func makeVerifier() -> String {
        var generator = SystemRandomNumberGenerator()
        return base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    public static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func authorizationURL(verifier: String) -> URL {
        var components = URLComponents(string: "https://oauth.telegram.org/auth")!
        components.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: scope),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "code_challenge", value: challenge(for: verifier)),
            .init(name: "code_challenge_method", value: "S256")
        ]
        return components.url!
    }

    public enum Return: Equatable, Sendable {
        case code(String)
        case failure(String)
    }

    /// Nil for every address but the return one.
    public static func parseReturn(_ url: URL) -> Return? {
        guard url.scheme?.lowercased() == "https", url.host == URL(string: redirectURI)?.host else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { return .failure(value("error_description") ?? error) }
        guard let code = value("code"), !code.isEmpty else { return .failure("Telegram не вернул код входа.") }
        return .code(code)
    }

    public static func tokenRequest(code: String, verifier: String) -> URLRequest {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let fields = [("grant_type", "authorization_code"), ("client_id", clientID), ("code", code),
                      ("redirect_uri", redirectURI), ("code_verifier", verifier)]
        let body = fields.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(body.utf8)
        return request
    }

    /// `id_token`, or `result` as the Android client also accepts.
    public static func idToken(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in ["id_token", "result"] {
            if let token = object[key] as? String, !token.isEmpty { return token }
        }
        return nil
    }
}
