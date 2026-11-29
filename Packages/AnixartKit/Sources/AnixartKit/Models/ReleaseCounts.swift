import Foundation

/// The wording of the release page that follows Android exactly.
public enum ReleaseWording {
    /// The counts of «В списках у людей»: exact below a thousand, then thousands cut (not
    /// rounded) to one decimal, and whole thousands from ten thousand: 7597 -> «7,5 тыс.».
    public static func listCount(_ value: Int) -> String {
        guard value >= 1_000 else { return "\(max(0, value))" }
        if value >= 1_000_000 { return tenths(value / 100_000) + " млн" }
        if value >= 10_000 { return "\(value / 1_000) тыс." }
        return tenths(value / 100) + " тыс."
    }

    private static func tenths(_ value: Int) -> String {
        value % 10 == 0 ? "\(value / 10)" : "\(value / 10),\(value % 10)"
    }

    /// «9 янв. 2027 г.», as the server's air date reads in Moscow.
    public static func airDate(_ timestamp: Int?) -> String? {
        guard let timestamp, timestamp > 0 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.timeZone = TimeZone(identifier: "Europe/Moscow")
        formatter.dateFormat = "d MMM yyyy 'г.'"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }
}
