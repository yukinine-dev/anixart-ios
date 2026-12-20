import SwiftUI

private struct RootResetRevisionKey: EnvironmentKey { static let defaultValue = 0 }
private struct SectionTopFeedbackKey: EnvironmentKey { static let defaultValue: (Bool) -> Void = { _ in } }
private struct RootSearchRevisionKey: EnvironmentKey { static let defaultValue = 0 }
private struct SectionScrollRevisionKey: EnvironmentKey { static let defaultValue = 0 }

extension EnvironmentValues {
    var rootResetRevision: Int {
        get { self[RootResetRevisionKey.self] }
        set { self[RootResetRevisionKey.self] = newValue }
    }
    var sectionTopFeedback: (Bool) -> Void {
        get { self[SectionTopFeedbackKey.self] }
        set { self[SectionTopFeedbackKey.self] = newValue }
    }
    var rootSearchRevision: Int {
        get { self[RootSearchRevisionKey.self] }
        set { self[RootSearchRevisionKey.self] = newValue }
    }
    var sectionScrollRevision: Int {
        get { self[SectionScrollRevisionKey.self] }
        set { self[SectionScrollRevisionKey.self] = newValue }
    }
}

@MainActor
struct FloatingNavigationBar: View {
    let selection: MainNavigationTab
    let onSelect: (MainNavigationTab) -> Void
    let onSearch: () -> Void
    @State private var lastDraggedTab: MainNavigationTab?

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { geometry in
                HStack(spacing: 0) {
                    ForEach(MainNavigationTab.allCases, id: \.self) { tab in
                        Button { onSelect(tab) } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.systemImage).font(.system(size: 20))
                                Text(tab.title).font(.ax(.caption2)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .foregroundStyle(selection == tab ? Theme.accent : Color.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
                        .accessibilityIdentifier("navigation.\(tab.rawValue)")
                    }
                }
                .simultaneousGesture(DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        guard abs(value.translation.width) > abs(value.translation.height), geometry.size.width > 0 else { return }
                        let tab = MainNavigationTab.at(horizontalFraction: Double(value.location.x / geometry.size.width))
                        guard tab != lastDraggedTab else { return }
                        lastDraggedTab = tab
                        if tab != selection { onSelect(tab) }
                    }
                    .onEnded { _ in lastDraggedTab = nil })
            }
            .frame(height: 60)
            .glassPill()

            Button(action: onSearch) {
                Image(systemName: "magnifyingglass").font(.ax(.title3))
                    .frame(width: 52, height: 52).glassPill()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(selection == .feed ? "Поиск записей и блогов" : selection == .bookmarks ? "Поиск в закладках" : "Поиск аниме")
            .accessibilityIdentifier("navigation.search")
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}

/// Scrolls an existing list without recreating its paginator or losing selection.
struct SectionScrollContainer<Content: View>: View {
    @Environment(\.sectionTopFeedback) private var topFeedback
    @Environment(\.sectionScrollRevision) private var revision
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder var content: Content
    static var startID: String { "section.start" }

    var body: some View {
        ScrollViewReader { proxy in
            content
                .coordinateSpace(name: "section.scroll")
                .onPreferenceChange(SectionStartPositionKey.self) { y in
                    if let y { topFeedback(y >= -8) }
                }
                .onChange(of: revision) { old, new in
                    guard new > old else { return }
                    if reduceMotion { proxy.scrollTo(Self.startID, anchor: .top) }
                    else { withAnimation { proxy.scrollTo(Self.startID, anchor: .top) } }
                }
        }
    }
}

private struct SectionStartPositionKey: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

struct SectionStartAnchor: View {
    var body: some View {
        Color.clear.frame(height: 1)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(key: SectionStartPositionKey.self,
                                           value: geometry.frame(in: .named("section.scroll")).minY)
                }
            }
            .id("section.start")
            .accessibilityHidden(true)
    }
}
