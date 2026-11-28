import Foundation

/// A new record as the server expects it. The shape is the one published records are
/// returned in (`time`, `blocks`, `version`, `block_count`; a paragraph block with
/// `id`, `data.text`, `data.text_length`, `name`, `type`), and the request is the
/// Android `ArticleCreateEditRequest`: that object as raw JSON under `payload`, plus
/// `is_signed`.
public struct ArticleDraftPayload: Encodable, Equatable, Sendable {
    public struct Block: Encodable, Equatable, Sendable {
        public struct Content: Encodable, Equatable, Sendable {
            public var text: String
            public var textLength: Int
            enum CodingKeys: String, CodingKey {
                case text
                case textLength = "text_length"
            }
        }

        public var id: String
        public var data: Content
        public var name = "paragraph"
        public var type = "paragraph"
    }

    /// The editor version carried by records the server returns.
    public static let editorVersion = "2.26.5"

    public var time: Int
    public var blocks: [Block]
    public var version = ArticleDraftPayload.editorVersion
    public var blockCount: Int

    enum CodingKeys: String, CodingKey {
        case time, blocks, version
        case blockCount = "block_count"
    }

    /// Plain text to paragraph blocks: a blank line starts a new paragraph, a single
    /// line break stays inside one. Nil when there is nothing to publish.
    public static func make(text: String, time: Int, blockID: () -> String = { ArticleDraftPayload.randomID() }) -> ArticleDraftPayload? {
        let paragraphs = Self.paragraphs(text)
        guard !paragraphs.isEmpty else { return nil }
        let blocks = paragraphs.map { paragraph in
            Block(id: blockID(), data: .init(text: html(paragraph), textLength: paragraph.count))
        }
        return ArticleDraftPayload(time: time, blocks: blocks, blockCount: blocks.count)
    }

    public static func paragraphs(_ text: String) -> [String] {
        var result: [String] = []
        var current: [String] = []
        for line in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !current.isEmpty { result.append(current.joined(separator: "\n")); current = [] }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { result.append(current.joined(separator: "\n")) }
        return result
    }

    /// Typed text is text, never markup.
    public static func html(_ paragraph: String) -> String {
        paragraph.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br>")
    }

    public static func randomID() -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        return String((0..<10).map { _ in alphabet.randomElement() ?? "a" })
    }
}

public struct ArticleCreateRequest: Encodable, Equatable, Sendable {
    public var payload: ArticleDraftPayload
    public var isSigned: Bool

    public init(payload: ArticleDraftPayload, isSigned: Bool) {
        self.payload = payload
        self.isSigned = isSigned
    }

    enum CodingKeys: String, CodingKey {
        case payload
        case isSigned = "is_signed"
    }
}
