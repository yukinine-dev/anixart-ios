import SwiftUI
import UIKit

/// «Пожаловаться» in a menu. A destructive role colours the title only here, so the
/// icon is handed over already red; a template image would take the menu's own colour.
struct ReportMenuLabel: View {
    var body: some View {
        Label {
            Text("Пожаловаться")
        } icon: {
            if let icon = UIImage(systemName: "info.circle")?
                .withTintColor(.systemRed, renderingMode: .alwaysOriginal) {
                Image(uiImage: icon)
            }
        }
    }
}
