import SwiftUI
import AnixartKit

/// «Вид отображения релизов»: rows or a grid of posters.
enum ReleaseDisplayStyle: String, CaseIterable, Identifiable {
    case list, cards
    static let storageKey = "appearance.releaseDisplay"
    /// The number of posters in a line was not measured on Android.
    static let columns = 3
    var id: String { rawValue }
    var title: String { self == .list ? "Списком" : "Карточками" }

    /// The items cut into lines of `columns`.
    static func lines<Item>(_ items: [Item]) -> [[Item]] {
        stride(from: 0, to: items.count, by: columns).map { Array(items[$0..<min($0 + columns, items.count)]) }
    }
}

private struct ReleaseCardLine: Identifiable {
    let releases: [Release]
    var id: Int { releases.first?.id ?? 0 }
}

/// A paginated release list inside a `List`, drawn the way the viewer chose. In the grid
/// each line of posters is one list row, so pages still load only when the end is near.
@MainActor
struct ReleasePaginatedContent<Row: View>: View {
    @AppStorage(ReleaseDisplayStyle.storageKey) private var style = ReleaseDisplayStyle.list.rawValue
    let paginator: Paginator<Release>
    var emptyTitle: String = "Пока ничего нет"
    var emptyMessage: String?
    let onOpen: (Release) -> Void
    var onActions: ((Release) -> Void)?
    /// False keeps rows whatever is chosen: history shows what was watched.
    var allowsCards = true
    @ViewBuilder var row: (Release) -> Row

    var body: some View {
        if !allowsCards || style != ReleaseDisplayStyle.cards.rawValue || paginator.items.isEmpty {
            PaginatedContent(paginator: paginator, emptyTitle: emptyTitle, emptyMessage: emptyMessage, row: row)
        } else {
            let lines = ReleaseDisplayStyle.lines(paginator.items).map(ReleaseCardLine.init)
            ForEach(lines) { line in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(line.releases) { release in card(release) }
                    // Keeps a short last line at the width of the others.
                    ForEach(0..<(ReleaseDisplayStyle.columns - line.releases.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                .onAppear {
                    if line.id == lines.last?.id { Task { await paginator.loadNextPage() } }
                }
            }
            if paginator.state == .loading {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 16).listRowSeparator(.hidden)
            } else if let error = paginator.errorMessage {
                StatusMessageView(title: "Не удалось загрузить следующую страницу", message: error,
                                  systemImage: "wifi.exclamationmark", retry: { await paginator.retry() })
            }
        }
    }

    private func card(_ release: Release) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .overlay {
                    CachedAsyncImage(url: release.posterURL, maxPixelSize: 360) { $0.resizable().scaledToFill() } placeholder: {
                        Rectangle().fill(.quaternary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(release.displayTitle).font(.ax(.footnote, .medium)).lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            Text([release.episodeProgressText, release.ratingText.map { "★ " + $0 }].compactMap { $0 }.joined(separator: " · "))
                .font(.ax(.caption2)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // Each poster has its own tap; a link would give the whole line one.
        .onTapGesture { onOpen(release) }
        .onLongPressGesture { onActions?(release) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
