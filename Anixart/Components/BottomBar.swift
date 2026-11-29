import SwiftUI
import UIKit

/// The Android bottom bar in Liquid Glass: a narrow pill that hugs its four icons, only
/// the open section spelled out, and a separate round search button on the first page of
/// every section. The system tab bar cannot be made narrower, so this one is drawn here.
/// Before iOS 26 the glass is a blurred material.
@MainActor
struct BottomBar: View {
    /// What the bar covers above the home indicator: the 58 pt search circle and its margins.
    static let height: CGFloat = 66
    @Binding var selection: RootView.Tab
    let hidesLabels: Bool
    /// False on pushed pages, where Android takes the search button away.
    let showsSearch: Bool
    let onReselect: () -> Void
    let onSearch: () -> Void

    var body: some View {
        glassGroup {
          HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(RootView.Tab.allCases, id: \.self) { tab in
                    button(tab)
                }
            }
            .padding(6)
            .barGlass(in: Capsule())

            if showsSearch {
                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 58, height: 58)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .barGlass(in: Circle())
                .accessibilityLabel("Поиск")
                .transition(.scale.combined(with: .opacity))
            }
          }
        }
        .animation(.snappy(duration: 0.25), value: showsSearch)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity)
    }

    /// Neighbouring pieces of glass are drawn together, so they bend into each other.
    @ViewBuilder
    private func glassGroup<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 8) { content() }
        } else {
            content()
        }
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

private extension View {
    @ViewBuilder
    func barGlass<S: Shape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
        }
    }
}

/// How the first page of a section tells the bar that it is the one on screen.
struct TabRootReport {
    let set: @MainActor (Bool) -> Void
}

private struct TabRootReportKey: EnvironmentKey {
    static let defaultValue: TabRootReport? = nil
}

extension EnvironmentValues {
    var tabRootReport: TabRootReport? {
        get { self[TabRootReportKey.self] }
        set { self[TabRootReportKey.self] = newValue }
    }
}

private struct TabRootMarker: ViewModifier {
    @Environment(\.tabRootReport) private var report

    func body(content: Content) -> some View {
        content
            .background { TabRootProbe(report: report).frame(width: 0, height: 0) }
    }
}

/// Sits on the first page of a section. It gives the whole stack the room the bar covers,
/// and reports when that page starts to leave or come back: UIKit says so as the
/// transition begins, where `onDisappear` speaks only after it.
private struct TabRootProbe: UIViewControllerRepresentable {
    let report: TabRootReport?

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.report = report
        controller.makeRoom()
    }

    final class Controller: UIViewController {
        var report: TabRootReport?

        func makeRoom() {
            guard let navigation = navigationController,
                  navigation.additionalSafeAreaInsets.bottom != BottomBar.height else { return }
            navigation.additionalSafeAreaInsets.bottom = BottomBar.height
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            makeRoom()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            makeRoom()
            report?.set(true)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            report?.set(false)
        }
    }
}

extension View {
    /// Goes on the first page inside a section's navigation stack.
    func marksTabRoot() -> some View { modifier(TabRootMarker()) }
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
