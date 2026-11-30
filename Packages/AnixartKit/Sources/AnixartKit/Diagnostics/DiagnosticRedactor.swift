import Foundation

/// Cuts what must not leave the device out of a log line: session tokens, passwords
/// and addresses. Class names and view geometry stay as they are.
public enum DiagnosticRedactor {
    /// Names whose value is secret wherever they appear as `name=value` or `"name": value`.
    private static let secretNames = [
        "token", "id_token", "access_token", "refresh_token", "password", "passwd", "hash",
        "code_verifier", "secret", "sign", "signature", "authorization", "cookie",
        "login", "email", "d_sign", "pd_sign", "ref_sign"
    ].joined(separator: "|")

    private static let rules: [(NSRegularExpression, String)] = [
        // name=value in a query or a form body.
        rule("(?i)\\b(\(secretNames))=[^&\\s\"',;)]+", "$1=<hidden>"),
        // "name": "value" in JSON or a printed dictionary.
        rule("(?i)\"(\(secretNames))\"\\s*[:=]\\s*(\"[^\"]*\"|[^,}\\s]+)", "\"$1\": \"<hidden>\""),
        // Authorization headers.
        rule("(?i)\\b(bearer)\\s+[A-Za-z0-9._~+/=-]+", "$1 <hidden>"),
        // JSON Web Tokens.
        rule("eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+", "<jwt>"),
        rule("[A-Za-z0-9._%+-]+(@|%40)[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "<email>"),
        // Long hexadecimal strings: session tokens and signed links.
        rule("(?<![A-Za-z0-9])(?=[A-Fa-f]*[0-9])[0-9A-Fa-f]{24,}(?![A-Za-z0-9])", "<hex>")
    ]

    private static func rule(_ pattern: String, _ replacement: String) -> (NSRegularExpression, String) {
        // The patterns are constants; a broken one must fail in tests, not be skipped.
        (try! NSRegularExpression(pattern: pattern), replacement)
    }

    public static func clean(_ text: String) -> String {
        rules.reduce(text) { current, rule in
            rule.0.stringByReplacingMatches(in: current, range: NSRange(current.startIndex..., in: current),
                                            withTemplate: rule.1)
        }
    }

    /// What can be said about a typed login or address without repeating it: enough to
    /// see why a sign-in was refused.
    public static func describeIdentifier(_ value: String) -> String {
        let invisible = value.unicodeScalars.contains {
            $0.properties.generalCategory == .format || $0.properties.generalCategory == .control
        }
        let edgeSpaces = value != value.trimmingCharacters(in: .whitespacesAndNewlines)
        let letters = value.unicodeScalars.filter { $0.properties.isAlphabetic }
        let hasLatin = letters.contains { $0.isASCII }
        let hasOther = letters.contains { !$0.isASCII }
        return [
            value.contains("@") ? "looks like email" : "looks like nickname",
            "edge spaces: \(edgeSpaces ? "yes" : "no")",
            "invisible characters: \(invisible ? "yes" : "no")",
            "non-latin letters: \(hasOther ? (hasLatin ? "mixed with latin" : "yes") : "no")"
        ].joined(separator: ", ")
    }
}
