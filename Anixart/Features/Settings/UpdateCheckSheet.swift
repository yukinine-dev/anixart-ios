import SwiftUI

/// One published build of this port, as GitHub lists it.
struct PortRelease: Decodable, Equatable, Sendable {
    let tagName: String
    let body: String?
    let htmlUrl: URL
    let draft: Bool?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case body
        case htmlUrl = "html_url"
        case draft
    }

    /// The build number of a preview tag, «v0.1.0-agent.194» -> 194.
    var build: Int? {
        guard let marker = tagName.range(of: "-agent.") else { return nil }
        return Int(tagName[marker.upperBound...])
    }

    /// The Russian list of changes: what follows «## Что нового» in the notes.
    var changes: String? {
        guard let body, let heading = body.range(of: "## Что нового") else { return nil }
        let text = body[heading.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

enum UpdateCheck {
    static let address = URL(string: "https://api.github.com/repos/yukinine-dev/anixart-ios/releases?per_page=15")!

    enum Outcome: Equatable {
        case newer(PortRelease)
        /// Nothing newer; the release of the installed build, when it is still listed.
        case upToDate(PortRelease?)
    }

    static func outcome(of releases: [PortRelease], installed: Int) -> Outcome? {
        let previews = releases.filter { $0.draft != true && $0.build != nil }
        guard let latest = previews.max(by: { ($0.build ?? 0) < ($1.build ?? 0) }) else { return nil }
        if (latest.build ?? 0) > installed { return .newer(latest) }
        return .upToDate(previews.first { $0.build == installed })
    }

    static func fetch() async throws -> [PortRelease] {
        var request = URLRequest(url: address)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode([PortRelease].self, from: data)
    }

    static var installedBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }
}

/// «Проверить обновления»: compares the installed build with the published ones.
@MainActor
struct UpdateCheckSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var outcome: UpdateCheck.Outcome?
    @State private var failure: String?

    var body: some View {
        VStack(spacing: 16) {
            switch outcome {
            case .newer(let release):
                title("Появилось новое обновление", "Сборка \(release.build ?? 0). Установлена \(UpdateCheck.installedBuild).")
                changes(release)
                mainButton("Скачать", icon: "arrow.down") { openURL(release.htmlUrl) }
                Button("Позже") { dismiss() }.font(.ax(.body)).foregroundStyle(.secondary)
            case .upToDate(let release):
                title("Приложение обновлено", "Установлена новейшая версия приложения, обновление не требуется.")
                if let release { changes(release) } else { Spacer(minLength: 0) }
                mainButton("Отлично", icon: "hand.thumbsup.fill") { dismiss() }
            case nil:
                if let failure {
                    title("Не удалось проверить обновления", failure)
                    Spacer(minLength: 0)
                    mainButton("Повторить", icon: "arrow.clockwise") { Task { await check() } }
                } else {
                    Spacer()
                    ProgressView("Проверяем обновления…")
                    Spacer()
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await check() }
    }

    private func title(_ heading: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(heading).font(.ax(.title2, .bold)).multilineTextAlignment(.center)
            Text(detail).font(.ax(.subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private func changes(_ release: PortRelease) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Что нового").font(.ax(.headline))
                Text(release.changes ?? "Список изменений для этой сборки не опубликован.")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func mainButton(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.ax(.headline)).foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color(white: 0.9), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func check() async {
        outcome = nil
        failure = nil
        do {
            let releases = try await UpdateCheck.fetch()
            if let found = UpdateCheck.outcome(of: releases, installed: UpdateCheck.installedBuild) { outcome = found }
            else { failure = "В списке нет ни одной опубликованной сборки." }
        } catch {
            failure = error.localizedDescription
        }
    }
}
