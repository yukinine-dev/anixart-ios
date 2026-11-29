import Foundation

/// Bookmark export and import as Android 11 beta 3 does them
/// (`DataPreferenceFragment`, `ShikimoriImporter`).
public enum BookmarkTransfer {
    // MARK: - Export

    /// `profile_lists` of the APK with `profile_lists_values`: 0 is favourites, the rest
    /// are the five lists.
    public static let lists: [(value: Int, title: String)] =
        [(0, "Избранное"), (1, "Смотрю"), (2, "В планах"), (3, "Просмотрено"), (4, "Отложено"), (5, "Брошено")]

    /// The order of the Android sort menu; the position is what the server gets.
    public enum Sort: Int, CaseIterable, Sendable, Identifiable {
        case title, status, vote
        public var id: Int { rawValue }
        public var name: String {
            switch self {
            case .title: return "названию"
            case .status: return "статусу просмотра"
            case .vote: return "оценке"
            }
        }
    }

    public enum Format: Int, CaseIterable, Sendable, Identifiable {
        case table, text
        public var id: Int { rawValue }
        public var title: String { self == .table ? "Таблица CSV" : "Текстовый документ" }
        public var detail: String {
            self == .table ? "Ваши закладки будут выгружены в виде таблицы"
                : "Ваши закладки будут выгружены в виде текстового документа"
        }
        public var fileExtension: String { self == .table ? "csv" : "txt" }
    }

    public enum ExtraField: Int, CaseIterable, Sendable, Identifiable {
        case originalTitle, alternativeTitles, status, vote
        public var id: Int { rawValue }
        public var title: String {
            switch self {
            case .originalTitle: return "Оригинальное название"
            case .alternativeTitles: return "Альтернативные названия"
            case .status: return "Статус просмотра"
            case .vote: return "Моя оценка"
            }
        }
    }

    public struct ExportRequest: Encodable, Equatable, Sendable {
        public var bookmarksExportProfileLists: [Int]
        public init(bookmarksExportProfileLists: [Int]) { self.bookmarksExportProfileLists = bookmarksExportProfileLists }
    }

    public struct ExportResponse: Codable, Sendable, AnixartResponse {
        public var code: Int?
        public var releases: [Release]?
    }

    /// The file Android writes: a numbered line per release, comma-separated under a
    /// header for the table, « / » between the parts for the text document. Android
    /// does not double quotes inside a title; here they are doubled so the table stays
    /// readable.
    public static func file(_ releases: [Release], format: Format, extra: Set<ExtraField>) -> String {
        let isText = format == .text
        func quoted(_ value: String) -> String { "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        func name(_ value: String?, missing: String, short: String) -> String {
            if let value, !value.isEmpty { return quoted(value.replacingOccurrences(of: "\n", with: ", ")) }
            return isText ? missing : short
        }
        let rows = releases.enumerated().map { index, release -> [String] in
            var row = ["\(index + 1)", name(release.titleRu, missing: "Не указано русское название", short: "Не указано")]
            if extra.contains(.originalTitle) {
                row.append(name(release.titleOriginal, missing: "Не указано оригинальное название", short: "Не указано"))
            }
            if extra.contains(.alternativeTitles) {
                row.append(name(release.titleAlt, missing: "Не указаны альтернативные названия", short: "Не указаны"))
            }
            if extra.contains(.status) {
                if release.isFavorite == true { row.append(isText ? "В избранном" : "Добавлено") }
                else { row.append(isText ? "Не добавлено в избранное" : "Не добавлено") }
                let status = release.profileListStatus ?? 0
                row.append(lists.first { $0.value == status && status > 0 }?.title ?? "Не смотрю")
            }
            if extra.contains(.vote) {
                if let vote = release.yourVote, vote > 0 { row.append("\(vote) из 5") }
                else { row.append("Не оценено") }
            }
            return row
        }
        guard isText else {
            var header = ["#", "Русское название"]
            if extra.contains(.originalTitle) { header.append("Оригинальное название") }
            if extra.contains(.alternativeTitles) { header.append("Альтернативные названия") }
            if extra.contains(.status) { header += ["Добавлено в избранное", "Статус просмотра"] }
            if extra.contains(.vote) { header.append("Моя оценка") }
            return ([header] + rows).map { $0.joined(separator: ",") + "\n" }.joined()
        }
        return rows.map { $0.joined(separator: " / ") + "\n" }.joined()
    }

    // MARK: - Import

    /// `BookmarksImportRequest`: release numbers of the other site by list.
    public struct ImportRequest: Encodable, Equatable, Sendable {
        public var selectedImporterName = "Shikimori"
        public var watching: [Int] = []
        public var plans: [Int] = []
        public var completed: [Int] = []
        public var dropped: [Int] = []
        public var holdOn: [Int] = []

        enum CodingKeys: String, CodingKey {
            case selectedImporterName = "selected_importer_name"
            case watching, plans, completed, dropped, holdOn
        }

        public var count: Int { watching.count + plans.count + completed.count + dropped.count + holdOn.count }
    }

    /// The JSON Shikimori exports: an array of `{target_id, status}`. As in the Android
    /// importer, «rewatching» is read but not sent. Nil when the file is something else.
    public static func shikimori(_ data: Data) -> ImportRequest? {
        guard let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        var sets: [String: Set<Int>] = [:]
        for item in items {
            guard let id = (item["target_id"] as? NSNumber)?.intValue, id > 0,
                  let status = item["status"] as? String else { return nil }
            sets[status, default: []].insert(id)
        }
        func list(_ key: String) -> [Int] { (sets[key] ?? []).sorted() }
        let request = ImportRequest(watching: list("watching"), plans: list("planned"), completed: list("completed"),
                                    dropped: list("dropped"), holdOn: list("on_hold"))
        return request.count > 0 ? request : nil
    }

    /// `IMPORT_LIMIT_REACHED` of both import answers.
    public static let importLimitCode = 2
}

public enum BookmarkTransferEndpoints {
    public static func export(lists: [Int], sort: BookmarkTransfer.Sort) -> Endpoint<BookmarkTransfer.ExportResponse> {
        Endpoint(method: .post, path: "export/bookmarks", query: ["sort": String(sort.rawValue)],
                 body: .json(BookmarkTransfer.ExportRequest(bookmarksExportProfileLists: lists)), auth: .required)
    }

    public static func importStatus() -> Endpoint<StatusResponse> {
        Endpoint(method: .post, path: "import/status", auth: .required)
    }

    public static func importBookmarks(_ request: BookmarkTransfer.ImportRequest) -> Endpoint<StatusResponse> {
        Endpoint(method: .post, path: "import/bookmarks", body: .json(request), auth: .required)
    }
}
