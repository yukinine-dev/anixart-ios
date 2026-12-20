import SwiftUI
import AnixartKit

/// Links to a release, a profile or a record open their screen in the app; every other
/// link still goes to the browser. Goes on a page inside a navigation stack.
private struct AnixartLinkOpening: ViewModifier {
    @Environment(AppEnvironment.self) private var env
    let viewer: ProfileViewerKey?
    @State private var opened: AnixartWebLink?

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                guard let link = AnixartWebLink.parse(url) else { return .systemAction }
                opened = link
                return .handled
            })
            .navigationDestination(item: $opened) { link in
                switch link {
                case .release(let id): ReleaseDetailView(releaseID: id, viewer: viewer ?? env.session.viewerKey)
                case .profile(let id): ProfileView(profileID: id, viewer: viewer ?? env.session.viewerKey)
                case .article(let id): ProfileArticleView(articleID: id, viewer: viewer ?? env.session.viewerKey)
                }
            }
    }
}

extension View {
    func opensAnixartLinks(viewer: ProfileViewerKey?) -> some View { modifier(AnixartLinkOpening(viewer: viewer)) }
}
