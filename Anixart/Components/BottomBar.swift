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
    /// The section under the finger while it is dragged along the pill.
    @State private var dragged: RootView.Tab?
    @State private var pillWidth: CGFloat = 0
    @Namespace private var lens

    private var highlighted: RootView.Tab { dragged ?? selection }

    var body: some View {
        glassGroup {
          HStack(spacing: 16) {
            HStack(spacing: 2) {
                ForEach(RootView.Tab.allCases, id: \.self) { tab in
                    button(tab)
                }
            }
            .padding(6)
            .background {
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { pillWidth = geometry.size.width }
                        .onChange(of: geometry.size.width) { _, width in pillWidth = width }
                }
            }
            .barGlass(in: Capsule())
            .highPriorityGesture(slide)
            .sensoryFeedback(.selection, trigger: dragged) { _, new in new != nil }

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
            // Closer than this the glass pieces would flow into each other.
            GlassEffectContainer(spacing: 2) { content() }
        } else {
            content()
        }
    }

    /// Sliding along the pill moves the highlight with the finger; the section opens
    /// when it is lifted. The pill is split into equal parts, so the target does not
    /// jump while the highlighted label widens.
    private var slide: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                let target = Self.tab(at: value.location.x, width: pillWidth)
                if target != dragged {
                    withAnimation(.snappy(duration: 0.3, extraBounce: 0.12)) { dragged = target }
                }
            }
            .onEnded { value in
                let target = Self.tab(at: value.location.x, width: pillWidth)
                withAnimation(.snappy(duration: 0.3, extraBounce: 0.12)) {
                    if let target { selection = target }
                    dragged = nil
                }
            }
    }

    static func tab(at x: CGFloat, width: CGFloat) -> RootView.Tab? {
        let tabs = RootView.Tab.allCases
        guard width > 0 else { return nil }
        let index = Int((x / width * CGFloat(tabs.count)).rounded(.down))
        return tabs[min(tabs.count - 1, max(0, index))]
    }

    private func button(_ tab: RootView.Tab) -> some View {
        let isSelected = highlighted == tab
        return Button {
            if selection == tab { onReselect() }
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
            // As in the system tab bar: the open section takes the accent, the highlight
            // under it stays colourless and the glass shows through.
            .foregroundStyle(isSelected ? Theme.accent : Color.primary)
            .padding(.horizontal, 15)
            .frame(height: 46)
            .background {
                // One highlight that travels between the icons instead of fading. It
                // swells under a finger dragging it, like the system's drop.
                if isSelected {
                    Capsule().fill(Color.primary.opacity(dragged == nil ? 0.12 : 0.18))
                        .scaleEffect(dragged == nil ? 1 : 1.12)
                        .matchedGeometryEffect(id: "lens", in: lens)
                }
            }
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
    /// A page deeper in the section that takes the bar away while it is on screen.
    let hidesBar: @MainActor (UUID, Bool) -> Void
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

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.report = report
        return controller
    }
    // No UIKit writes here: changing a safe area from an update can cause the next one.
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.report = report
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

private struct HiddenBarMarker: ViewModifier {
    @Environment(\.tabRootReport) private var report

    func body(content: Content) -> some View {
        content
            .background { HiddenBarProbe(report: report).frame(width: 0, height: 0) }
    }
}

/// Takes the bar and its room away for one page, and gives both back as the page leaves.
private struct HiddenBarProbe: UIViewControllerRepresentable {
    let report: TabRootReport?

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.report = report
        return controller
    }
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.report = report
    }

    final class Controller: UIViewController {
        var report: TabRootReport?
        private let id = UUID()
        /// The stack's room before this page took it; a sheet's stack had none.
        private var room: CGFloat?
        private weak var stack: UINavigationController?

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            report?.hidesBar(id, true)
            guard room == nil, let navigation = navigationController else { return }
            stack = navigation
            room = navigation.additionalSafeAreaInsets.bottom
            navigation.additionalSafeAreaInsets.bottom = 0
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            report?.hidesBar(id, false)
            if let room { stack?.additionalSafeAreaInsets.bottom = room }
            room = nil
        }
    }
}

extension View {
    /// For a page that has its own panel at the bottom, such as an opened record.
    func hidesBottomBar() -> some View { modifier(HiddenBarMarker()) }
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
