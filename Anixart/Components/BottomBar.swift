import SwiftUI
import UIKit

/// The Android bottom bar: a narrow pill that hugs its four icons, only the open
/// section spelled out, and a separate round search button on Главная. The system tab
/// bar cannot be made narrower, so this one is drawn here.
@MainActor
struct BottomBar: View {
    @Binding var selection: RootView.Tab
    let hidesLabels: Bool
    let onReselect: () -> Void
    let onSearch: () -> Void
    @Environment(\.appThemePalette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(RootView.Tab.allCases, id: \.self) { tab in
                    button(tab)
                }
            }
            .padding(6)
            .background(Theme.barSurface, in: Capsule())

            if selection == .home {
                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 58, height: 58)
                        .background(Theme.barSurface, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Поиск")
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity)
        .background(palette.background.color)
    }

    private func button(_ tab: RootView.Tab) -> some View {
        let isSelected = selection == tab
        return Button {
            if isSelected { onReselect() }
            else { withAnimation(.snappy(duration: 0.25)) { selection = tab } }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: tab.systemImage)
                    .symbolVariant(isSelected ? .fill : .none)
                    .font(.system(size: 20, weight: .medium))
                if isSelected, !hidesLabels {
                    Text(tab.title).font(.ax(.subheadline, .semibold)).lineLimit(1).fixedSize()
                }
            }
            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            .padding(.horizontal, 15)
            .frame(height: 46)
            .background(isSelected ? Theme.accent.opacity(0.28) : Color.clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// A second tap on the open section: first the page goes back to its top, and a tap on a
/// page that is already there returns to the root of the section.
@MainActor
enum TabReselect {
    static func perform() {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow) else { return }
        if let page = frontmostPage(in: window, window: window) {
            let top = -page.adjustedContentInset.top
            if page.contentOffset.y > top + 4 {
                page.setContentOffset(CGPoint(x: page.contentOffset.x, y: top), animated: true)
                return
            }
        }
        if let root = window.rootViewController { popVisibleStack(in: root) }
    }

    /// The last visible full-width vertical scroll view, which is the one on top.
    private static func frontmostPage(in view: UIView, window: UIWindow) -> UIScrollView? {
        guard !view.isHidden, view.alpha > 0.01 else { return nil }
        for child in view.subviews.reversed() {
            if let found = frontmostPage(in: child, window: window) { return found }
        }
        guard let scroll = view as? UIScrollView,
              scroll.bounds.width > window.bounds.width * 0.8,
              scroll.bounds.height > window.bounds.height * 0.4,
              scroll.contentSize.height > scroll.bounds.height + 1 else { return nil }
        return scroll
    }

    @discardableResult
    private static func popVisibleStack(in controller: UIViewController) -> Bool {
        if controller.isViewLoaded, !isShown(controller.view) { return false }
        for child in controller.children.reversed() where popVisibleStack(in: child) { return true }
        if let navigation = controller as? UINavigationController, navigation.viewControllers.count > 1 {
            navigation.popToRootViewController(animated: true)
            return true
        }
        return false
    }

    private static func isShown(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let item = current {
            if item.isHidden || item.alpha <= 0.01 { return false }
            current = item.superview
        }
        return true
    }
}
