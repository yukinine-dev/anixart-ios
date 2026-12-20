import Foundation

/// Wire keys and action numbers from the supplied Android 11.1 APK.
public struct HomeBulletin: Decodable, Identifiable, Sendable {
    public let id: Int
    public let icon: Icon?
    public let title: String?
    public let text: String?
    public let action: Action?
    public let buttons: [Button]?
    public let dismissible: Bool?
    public let endsAt: Int?

    public struct Icon: Decodable, Sendable {
        public let url: String?
    }
    public struct Action: Decodable, Sendable {
        public let type: Int
        public let value: String?
    }
    public struct Button: Decodable, Sendable {
        public let text: String
        public let style: String?
        public let action: Action
    }
    enum CodingKeys: String, CodingKey {
        case id, icon, title, text, action, buttons, dismissible
        case endsAt = "ends_at"
    }
}

public struct HomeBulletinsResponse: Decodable, Sendable {
    public let code: Int?
    public let bulletins: [HomeBulletin]?
    public let refreshSeconds: Int?
    enum CodingKeys: String, CodingKey {
        case code, bulletins
        case refreshSeconds = "refresh_seconds"
    }
}

extension ConfigEndpoints {
    public static func bulletins() -> Endpoint<HomeBulletinsResponse> {
        Endpoint(path: "config/bulletins", query: ["version_code": "26122006", "is_beta": "false"], auth: .optional)
    }
}
