import SwiftUI
import AnixartKit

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

/// «Проверить обновления»: first only the verdict, and the list of changes behind
/// «Что нового?». A pushed page, not a sheet over the settings sheet: opening a second
/// sheet turned the black page under it grey.
@MainActor
struct UpdateCheckView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var outcome: UpdateCheck.Outcome?
    @State private var failure: String?
    @State private var showsChanges = false

    var body: some View {
        VStack(spacing: 16) {
            switch outcome {
            case .newer(let release):
                verdict("arrow.down.circle.fill", "Появилось новое обновление",
                        "Сборка \(release.build ?? 0). Установлена \(UpdateCheck.installedBuild).")
                changesButton(release)
                Spacer(minLength: 0)
                mainButton("Скачать", icon: "arrow.down") { openURL(release.htmlUrl) }
            case .upToDate(let release):
                verdict("checkmark.circle.fill", "Приложение обновлено",
                        "Установлена новейшая версия приложения, обновление не требуется.")
                if let release { changesButton(release) }
                Spacer(minLength: 0)
                mainButton("Отлично", icon: "hand.thumbsup.fill") { dismiss() }
            case nil:
                if let failure {
                    verdict("exclamationmark.triangle.fill", "Не удалось проверить обновления", failure)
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
        .navigationTitle("Обновления")
        .navigationBarTitleDisplayMode(.inline)
        .task { await check() }
    }

    private func verdict(_ icon: String, _ heading: String, _ detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 56)).foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(heading).font(.ax(.title2, .bold)).multilineTextAlignment(.center)
            Text(detail).font(.ax(.subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.top, 40)
    }

    @ViewBuilder
    private func changesButton(_ release: PortRelease) -> some View {
        if showsChanges {
            ReleaseChangesView(sections: ReleaseNotes.sections(of: release.body ?? ""))
        } else {
            Button { withAnimation(.snappy) { showsChanges = true } } label: {
                Text("Что нового?")
                    .font(.ax(.headline))
                    .padding(.horizontal, 24).frame(minHeight: 44)
                    .background(Color.primary.opacity(0.1), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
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
        showsChanges = false
        do {
            let releases = try await UpdateCheck.fetch()
            if let found = UpdateCheck.outcome(of: releases, installed: UpdateCheck.installedBuild) { outcome = found }
            else { failure = "В списке нет ни одной опубликованной сборки." }
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// Each change under its own heading with blue diamond points, the fixes at the end.
private struct ReleaseChangesView: View {
    let sections: [ReleaseNotes.Section]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if sections.isEmpty {
                    Text("Список изменений для этой сборки не опубликован.")
                        .font(.ax(.subheadline)).foregroundStyle(.secondary)
                }
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        if !section.title.isEmpty { Text(section.title).font(.ax(.headline)) }
                        ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: "diamond.fill")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.blue)
                                    .accessibilityHidden(true)
                                Text(item).font(.ax(.subheadline))
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
            .padding(18)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}
