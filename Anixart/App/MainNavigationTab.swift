import Foundation

/// The four main sections in Anixart 11. Profiles open from the header.
enum MainNavigationTab: String, CaseIterable, Hashable {
    case home, discover, bookmarks, feed

    var title: String {
        switch self {
        case .home: return "Главная"
        case .discover: return "Обзор"
        case .bookmarks: return "Закладки"
        case .feed: return "Лента"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house"
        case .discover: return "safari"
        case .bookmarks: return "bookmark"
        case .feed: return "rectangle.topthird.inset.filled"
        }
    }

    static func at(horizontalFraction fraction: Double) -> Self {
        guard fraction.isFinite else { return .home }
        let clampedFraction = min(1, max(0, fraction))
        let index = min(allCases.count - 1, Int(clampedFraction * Double(allCases.count)))
        return allCases[index]
    }
}
