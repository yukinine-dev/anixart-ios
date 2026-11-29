import SwiftUI
import UIKit
import AnixartKit

@main
@MainActor
struct AnixartApp: App {
    // Only there to answer the orientation question: the player pins landscape,
    // and the padlock pins whichever way the phone is being held.
    @UIApplicationDelegateAdaptor(OrientationGate.self) private var orientationGate

    @State private var environment = AppEnvironment()

    init() {
        AppearanceMigration.run()
        AppFont.applyToUIKitBars()
    }

    var body: some Scene {
        // The background closure outlives this property, so it takes the object itself.
        let shared = environment
        return WindowGroup {
            AppLaunchView()
                .environment(environment)
                .anixartTypography()
        }
        .backgroundTask(.appRefresh(BackgroundNotifications.taskIdentifier)) {
            await BackgroundNotifications.runInBackground(shared)
        }
    }
}
