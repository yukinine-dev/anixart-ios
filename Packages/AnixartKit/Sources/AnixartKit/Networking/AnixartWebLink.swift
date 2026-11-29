import Foundation

/// A link to a page of the site that the app has a screen for, as records write them:
/// `https://anixart-app.com/release/20817`.
public enum AnixartWebLink: Hashable, Sendable {
    case release(Int)
    case profile(Int)
    case article(Int)

    static let hosts: Set<String> = ["anixart-app.com", "anixart.tv"]

    public static func parse(_ url: URL) -> AnixartWebLink? {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""), var host = url.host?.lowercased() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let parts = url.path.split(separator: "/")
        guard hosts.contains(host), parts.count == 2, let id = Int(parts[1]), id > 0 else { return nil }
        switch parts[0] {
        case "release": return .release(id)
        case "profile": return .profile(id)
        case "article": return .article(id)
        default: return nil
        }
    }
}
