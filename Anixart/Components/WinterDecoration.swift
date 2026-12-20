import SwiftUI

/// Seasonal decoration stays separate from controls and never receives touches.
@MainActor
struct WinterDecoration: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("appearance.winterDecoration") private var enabled = true
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    var settled = false

    private var isSeasonal: Bool {
        if let snowfall = env.session.toggles?.snowfall { return snowfall }
        return [12, 1, 2].contains(Calendar.current.component(.month, from: .now))
    }

    var body: some View {
        Group {
            if enabled && isSeasonal && !resourceSaving {
                TimelineView(.animation(minimumInterval: 1.0 / 24,
                                        paused: settled || reduceMotion || scenePhase != .active)) { timeline in
                    Canvas { context, size in
                        let time = settled || reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                        for index in 0..<14 {
                            let seed = Double(index)
                            let cycle = (time * (0.045 + seed * 0.002) + seed * 0.137).truncatingRemainder(dividingBy: 1)
                            let x = size.width * CGFloat((seed * 0.618).truncatingRemainder(dividingBy: 1))
                                + CGFloat(sin(time * 0.5 + seed) * 7)
                            let y = settled ? CGFloat(2 + index % 3) : CGFloat(cycle) * size.height
                            let flake = Text("❄︎").font(.system(size: settled ? 10 : 8 + Double(index % 4)))
                                .foregroundStyle(Color.primary.opacity(settled ? 0.25 : 0.32))
                            context.draw(context.resolve(flake), at: CGPoint(x: x, y: y))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .clipped()
    }
}
