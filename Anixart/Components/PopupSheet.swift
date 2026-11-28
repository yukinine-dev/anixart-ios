import SwiftUI
import UIKit

private struct PopupSurfaceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside a popup, where the theme paints pure black instead of its page grey.
    var isPopupSurface: Bool {
        get { self[PopupSurfaceKey.self] }
        set { self[PopupSurfaceKey.self] = newValue }
    }
}

/// Every popup of the app goes through these instead of `sheet`, so all of them share
/// the black surface. Cards and list rows keep their own fill and stand apart on it.
/// Menus and confirmation dialogs are drawn by the system and keep its look.
extension View {
    func popupSheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                   @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { content().popupSurface() }
    }

    func popupSheet<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                       @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, onDismiss: onDismiss) { value in content(value).popupSurface() }
    }

    private func popupSurface() -> some View {
        environment(\.isPopupSurface, true)
            .background(PopupChrome().frame(width: 0, height: 0))
            .background(Theme.popupBackground.ignoresSafeArea())
            .presentationBackground(Theme.popupBackground)
    }
}

/// The parts of a popup SwiftUI does not reach: grouped list backgrounds follow the
/// interface level (the raised level of a sheet is grey), and the navigation bar takes
/// the theme's own UIKit appearance.
private struct PopupChrome: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.apply() }

    final class Controller: UIViewController {
        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            apply()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }

        func apply() {
            var top: UIViewController = self
            while let parent = top.parent { top = parent }
            // Not yet inside a presentation: the page underneath must stay untouched.
            guard top !== self, top.presentingViewController != nil else { return }
            top.traitOverrides.userInterfaceLevel = .base
            paint(top)
        }

        private func paint(_ controller: UIViewController) {
            if let navigation = controller as? UINavigationController {
                let bar = navigation.navigationBar
                let appearance = bar.standardAppearance.copy() as? UINavigationBarAppearance ?? UINavigationBarAppearance()
                appearance.backgroundEffect = nil
                appearance.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? .black : .white }
                bar.standardAppearance = appearance
                bar.scrollEdgeAppearance = appearance
                bar.compactAppearance = appearance
            }
            for child in controller.children { paint(child) }
        }
    }
}
