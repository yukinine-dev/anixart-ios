import Foundation
import SwiftUI

/// Shared by the identity controls: only one reputation/contact presentation can
/// belong to this profile at a time. Its ID also scopes late dismissal callbacks.
struct ProfileInfoPresentation: Identifiable, Equatable {
    enum Source: Equatable, Sendable { case reputation, contacts }
    enum Kind: Equatable, Sendable { case popover, sheet }

    let id = UUID()
    let source: Source
    let kind: Kind
}

enum ProfileInfoPresentationPolicy {
    static func kind(horizontal: UserInterfaceSizeClass?, vertical: UserInterfaceSizeClass?,
                     dynamicType: DynamicTypeSize) -> ProfileInfoPresentation.Kind {
        guard horizontal == .regular, vertical == .regular, dynamicType < .xxLarge else { return .sheet }
        return .popover
    }

    static func sheetDetents(vertical: UserInterfaceSizeClass?, dynamicType: DynamicTypeSize) -> Set<PresentationDetent> {
        vertical == .compact || dynamicType >= .xxLarge ? [.large] : [.medium, .large]
    }
}

@MainActor
func profileInfoPresentationBinding(_ presentation: Binding<ProfileInfoPresentation?>,
                                    source: ProfileInfoPresentation.Source,
                                    kind: ProfileInfoPresentation.Kind) -> Binding<ProfileInfoPresentation?> {
    let expectedID = presentation.wrappedValue?.id
    return Binding(get: {
        guard let current = presentation.wrappedValue, current.id == expectedID,
              current.source == source, current.kind == kind else { return nil }
        return current
    }, set: { value in
        guard value == nil, let current = presentation.wrappedValue, current.id == expectedID,
              current.source == source, current.kind == kind else { return }
        presentation.wrappedValue = nil
    })
}

@MainActor
func dismissProfileInfoPresentation(_ presentation: Binding<ProfileInfoPresentation?>,
                                    ifCurrent expected: ProfileInfoPresentation) {
    guard presentation.wrappedValue?.id == expected.id else { return }
    presentation.wrappedValue = nil
}

@MainActor
private struct ProfileInfoPresentationModifier<Info: View>: ViewModifier {
    @Binding var presentation: ProfileInfoPresentation?
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let source: ProfileInfoPresentation.Source
    let title: String
    let width: CGFloat
    let info: () -> Info

    init(presentation: Binding<ProfileInfoPresentation?>, source: ProfileInfoPresentation.Source,
         title: String, width: CGFloat, info: @escaping () -> Info) {
        _presentation = presentation
        self.source = source
        self.title = title
        self.width = width
        self.info = info
    }

    func body(content: Content) -> some View {
        content
            .popover(item: profileInfoPresentationBinding($presentation, source: source, kind: .popover),
                     attachmentAnchor: .rect(.bounds), arrowEdge: .top) { item in
                // A resized regular window can become compact while this is open;
                // let SwiftUI adapt this same presentation rather than opening two.
                ViewThatFits(in: .vertical) {
                    popoverContent(item).fixedSize(horizontal: false, vertical: true)
                    ScrollView { popoverContent(item) }
                }
                .frame(width: width)
                .frame(maxHeight: 360)
                .presentationBackground(Theme.popupBackground)
                .presentationCompactAdaptation(.sheet)
                .presentationDetents(ProfileInfoPresentationPolicy.sheetDetents(
                    vertical: verticalSizeClass, dynamicType: dynamicTypeSize))
            }
            // Contacts sit on a panel attached to the bottom edge, as on Android; a system
            // sheet of custom height would float above it with the page showing underneath.
            .fullScreenCover(item: contactsPanelBinding) { item in
                ContactsPanel(close: { dismissProfileInfoPresentation($presentation, ifCurrent: item) }) { info() }
                    .presentationBackground(.clear)
            }
            .popupSheet(item: sheetBinding) { item in
                NavigationStack {
                    ScrollView {
                        info()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(20)
                            .frame(maxWidth: 600)
                            .frame(maxWidth: .infinity)
                    }
                    .background(Theme.popupBackground)
                    .toolbarBackground(Theme.popupBackground, for: .navigationBar)
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Закрыть") { dismissProfileInfoPresentation($presentation, ifCurrent: item) }
                        }
                    }
                }
                .presentationDetents(sheetDetents)
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.popupBackground)
            }
    }

    private var sheetDetents: Set<PresentationDetent> {
        ProfileInfoPresentationPolicy.sheetDetents(vertical: verticalSizeClass, dynamicType: dynamicTypeSize)
    }

    private var contactsPanelBinding: Binding<ProfileInfoPresentation?> {
        source == .contacts ? profileInfoPresentationBinding($presentation, source: source, kind: .sheet) : .constant(nil)
    }

    private var sheetBinding: Binding<ProfileInfoPresentation?> {
        source == .contacts ? .constant(nil) : profileInfoPresentationBinding($presentation, source: source, kind: .sheet)
    }

    private func popoverContent(_ item: ProfileInfoPresentation) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                Text(title).font(.ax(.headline)).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { dismissProfileInfoPresentation($presentation, ifCurrent: item) } label: {
                    Image(systemName: "xmark").font(.ax(.subheadline))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel("Закрыть")
            }
            info()
        }
        .padding(16)
    }
}

/// A bottom panel with a grab handle, the content and a wide «Закрыть» button; a drag
/// down or a tap on the dimmed page closes it.
private struct ContactsPanel<Content: View>: View {
    let close: () -> Void
    let content: Content
    @State private var drag: CGFloat = 0

    init(close: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.close = close
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 0) {
                Capsule().fill(Color.secondary.opacity(0.6)).frame(width: 36, height: 4).padding(.top, 12)
                content.padding(.horizontal, 24).padding(.top, 8)
                Button(action: close) {
                    Text("Закрыть").font(.ax(.body, .medium)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Color.primary.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 16)
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
            .background {
                UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground)).ignoresSafeArea(edges: .bottom)
            }
            .offset(y: max(0, drag))
            .gesture(DragGesture().onChanged { drag = $0.translation.height }
                .onEnded { value in
                    if value.translation.height > 100 { close() } else { withAnimation(.snappy) { drag = 0 } }
                })
        }
        .accessibilityAddTraits(.isModal)
    }
}

extension View {
    @MainActor
    func profileInfoPresentation<Info: View>(_ presentation: Binding<ProfileInfoPresentation?>,
                                           source: ProfileInfoPresentation.Source, title: String, width: CGFloat = 300,
                                           @ViewBuilder info: @escaping () -> Info) -> some View {
        modifier(ProfileInfoPresentationModifier(presentation: presentation, source: source,
                                                title: title, width: width, info: info))
    }
}
