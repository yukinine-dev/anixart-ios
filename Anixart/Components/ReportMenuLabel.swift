import SwiftUI
import UIKit

/// A red menu entry. A destructive role colours the title only here, so the
/// icon is handed over already red; a template image would take the menu's own colour.
struct DestructiveMenuLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label {
            Text(title)
        } icon: {
            if let icon = UIImage(systemName: systemImage)?
                .withTintColor(.systemRed, renderingMode: .alwaysOriginal) {
                Image(uiImage: icon)
            }
        }
    }
}

/// «Пожаловаться» in a menu.
struct ReportMenuLabel: View {
    var body: some View {
        DestructiveMenuLabel(title: "Пожаловаться", systemImage: "info.circle")
    }
}
