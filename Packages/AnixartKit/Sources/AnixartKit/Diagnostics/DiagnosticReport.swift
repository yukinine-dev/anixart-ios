import Foundation

/// The text file a viewer shares after a bug.
public enum DiagnosticReport {
    public struct Section: Sendable {
        public let title: String
        public let lines: [String]

        public init(_ title: String, _ lines: [String]) {
            self.title = title
            self.lines = lines
        }
    }

    /// Every line goes through the redactor again: sections such as the system log did
    /// not come through `DiagnosticLog`.
    public static func compose(header: [(String, String)], sections: [Section]) -> String {
        var text = ["Anixart diagnostic report"]
        text += header.map { "\($0.0): \($0.1)" }
        for section in sections {
            text.append("")
            text.append("=== \(section.title) (\(section.lines.count)) ===")
            text += section.lines.isEmpty ? ["(empty)"] : section.lines
        }
        return DiagnosticRedactor.clean(text.joined(separator: "\n")) + "\n"
    }
}
