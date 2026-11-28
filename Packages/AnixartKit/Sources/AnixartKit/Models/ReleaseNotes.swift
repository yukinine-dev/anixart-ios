import Foundation

/// The list of changes of a build, as `.github/whats-new.md` writes it and the release
/// notes carry it: a «### heading» for each thing that changed, «- » points under it,
/// and the fixes under «### Исправления».
public enum ReleaseNotes {
    public struct Section: Equatable, Sendable, Identifiable {
        /// Empty for points written above the first heading.
        public var title: String
        public var items: [String]
        public var id: String { title }

        public init(title: String, items: [String]) {
            self.title = title
            self.items = items
        }

        public var isFixes: Bool { title.lowercased().hasPrefix("исправ") }
    }

    /// What follows «## Что нового», split into sections with the fixes last.
    /// Empty when the notes carry no such list.
    public static func sections(of notes: String) -> [Section] {
        guard let heading = notes.range(of: "## Что нового") else { return [] }
        var sections: [Section] = []
        var current = Section(title: "", items: [])
        func close() {
            if !current.items.isEmpty { sections.append(current) }
        }
        for raw in notes[heading.upperBound...].replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("### ") {
                close()
                current = Section(title: String(line.dropFirst(4)).trimmingCharacters(in: .whitespaces), items: [])
            } else if line.hasPrefix("## ") {
                break
            } else if line.hasPrefix("- ") {
                current.items.append(String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces))
            } else if !line.isEmpty {
                current.items.append(line)
            }
        }
        close()
        return sections.filter { !$0.isFixes } + sections.filter(\.isFixes)
    }
}
