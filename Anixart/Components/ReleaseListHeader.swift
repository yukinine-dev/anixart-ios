import SwiftUI
import AnixartKit

/// «N всего», the sort pill and the shuffle button, as the Android lists open.
@MainActor
struct ReleaseListHeader: View {
    let totalCount: Int?
    /// Nil on a list that has one fixed order.
    var sort: Binding<BookmarkSort>?
    let canShuffle: Bool
    let onShuffle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(totalCount.map { "\(Format.count($0)) всего" } ?? " ")
                .font(.ax(.subheadline))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer(minLength: 0)
            if let sort {
                Menu {
                    ForEach(BookmarkSortField.allCases) { field in
                        Menu(field.title) {
                            Picker(field.title, selection: sort) {
                                ForEach(field.options) { option in Text(option.directionTitle).tag(option) }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "line.3.horizontal.decrease")
                        Text(BookmarkSortField(sort.wrappedValue).title).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                    }
                    .font(.ax(.subheadline, .medium))
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Color.primary.opacity(0.09), in: Capsule())
                }
                .accessibilityLabel("Сортировка")
            }
            Button(action: onShuffle) {
                Image(systemName: "shuffle")
                    .font(.system(size: 17))
                    .foregroundStyle(Color.primary)
                    .frame(width: 56, height: 44)
                    .background(Color.primary.opacity(0.09), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!canShuffle)
            .accessibilityLabel("Случайный релиз из списка")
        }
    }
}
