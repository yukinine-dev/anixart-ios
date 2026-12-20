import SwiftUI
import UniformTypeIdentifiers
import AnixartKit

private struct BookmarkFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.url)
    }
}

/// A choice drawn as the Android dialogs draw it: a frame that lights up when chosen.
private struct FramedChoice: View {
    let title: String
    let detail: String
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.ax(.body, .semibold))
            Text(detail).font(.ax(.subheadline)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.primary.opacity(isSelected ? 0.8 : 0.2), lineWidth: isSelected ? 2 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// «Экспорт закладок»: the format, the order, the extra columns and the lists; the file
/// is then handed to the system to save or send.
@MainActor
struct BookmarkExportSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var format = BookmarkTransfer.Format.table
    @State private var sort = BookmarkTransfer.Sort.title
    @State private var extra: Set<BookmarkTransfer.ExtraField> = []
    @State private var lists: Set<Int> = Set(BookmarkTransfer.lists.map(\.value))
    @State private var file: BookmarkFile?
    @State private var isBusy = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(BookmarkTransfer.Format.allCases) { candidate in
                        Button { format = candidate } label: {
                            FramedChoice(title: candidate.title, detail: candidate.detail, isSelected: format == candidate)
                        }
                        .buttonStyle(.plain)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .accessibilityAddTraits(format == candidate ? .isSelected : [])
                    }
                    Picker("Сортировать по:", selection: $sort) {
                        ForEach(BookmarkTransfer.Sort.allCases) { Text($0.name).tag($0) }
                    }
                }
                Section("Дополнительные данные:") {
                    ForEach(BookmarkTransfer.ExtraField.allCases) { field in
                        Toggle(field.title, isOn: membership(field, in: $extra))
                    }
                }
                Section("Выберите списки") {
                    ForEach(BookmarkTransfer.lists, id: \.value) { list in
                        Toggle(list.title, isOn: membership(list.value, in: $lists))
                    }
                }
                Section {
                    if let file {
                        ShareLink(item: file, preview: SharePreview(file.url.lastPathComponent)) {
                            Label("Сохранить файл", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button { Task { await export() } } label: {
                        if isBusy { ProgressView() } else { Text(file == nil ? "Продолжить" : "Выгрузить заново") }
                    }
                    .disabled(isBusy || lists.isEmpty || env.session.accountKey == nil)
                    if env.session.accountKey == nil { Text("Войдите, чтобы выгрузить закладки.").foregroundStyle(.secondary) }
                    if let message { Text(message).font(.ax(.footnote)).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Экспорт закладок").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            // A file made with other choices must not be offered under the new ones.
            .onChange(of: format) { _, _ in file = nil }
            .onChange(of: sort) { _, _ in file = nil }
            .onChange(of: extra) { _, _ in file = nil }
            .onChange(of: lists) { _, _ in file = nil }
            .onChange(of: env.session.accountKey) { _, _ in file = nil }
        }
    }

    private func membership<Value: Hashable>(_ value: Value, in set: Binding<Set<Value>>) -> Binding<Bool> {
        Binding(get: { set.wrappedValue.contains(value) }, set: { isOn in
            if isOn { set.wrappedValue.insert(value) } else { set.wrappedValue.remove(value) }
        })
    }

    private func export() async {
        guard !isBusy, let account = env.session.accountKey else { return }
        isBusy = true
        message = nil
        file = nil
        defer { isBusy = false }
        do {
            let response = try await env.session.sendConfirmedAccountRequest(
                BookmarkTransferEndpoints.export(lists: lists.sorted(), sort: sort), for: account)
            let releases = response.releases ?? []
            guard !releases.isEmpty else { message = "В выбранных списках пусто."; return }
            let text = BookmarkTransfer.file(releases, format: format, extra: extra)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("anixart-bookmarks.\(format.fileExtension)")
            try Data(text.utf8).write(to: url, options: .atomic)
            file = BookmarkFile(url: url)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { message = Paginator<Release>.message(for: error) }
        }
    }
}

/// «Импорт закладок» from a Shikimori JSON file.
@MainActor
struct BookmarkImportSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var request: BookmarkTransfer.ImportRequest?
    @State private var showsFilePicker = false
    @State private var confirms = false
    @State private var isBusy = false
    @State private var message: String?
    @State private var isDone = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FramedChoice(title: "Shikimori", detail: "Импорт закладок с сайта энциклопедии аниме и манги",
                                 isSelected: true)
                    Button { showsFilePicker = true } label: {
                        Text(request.map { "Выбран файл: релизов \($0.count)" } ?? "Нажмите сюда, чтобы выбрать файл с данными")
                            .font(.ax(.body)).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 88)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [10, 8])))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy || isDone)
                    Text("Чтобы получить файл с данными, перейдите в настройки своего профиля на сайте Shikimori > Список аниме и манги > Экспортировать список > JSON")
                        .font(.ax(.footnote)).foregroundStyle(.secondary)
                    Text("Обратите внимание, что импорт возможен лишь раз в месяц.").font(.ax(.subheadline))
                    if let message { Text(message).font(.ax(.subheadline)).foregroundStyle(isDone ? Color.primary : Color.red) }
                    Button { confirms = true } label: {
                        Group { if isBusy { ProgressView() } else { Text("Перенести").font(.ax(.headline)) } }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Color.primary.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(request == nil || isBusy || isDone || env.session.accountKey == nil)
                    if env.session.accountKey == nil { Text("Войдите, чтобы перенести закладки.").foregroundStyle(.secondary) }
                }
                .padding(20)
            }
            .navigationTitle("Импорт закладок").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .fileImporter(isPresented: $showsFilePicker, allowedContentTypes: [.json]) { result in read(result) }
            .confirmationDialog("Перенести закладки?", isPresented: $confirms, titleVisibility: .visible) {
                Button("Перенести") { Task { await send() } }
                Button("Отмена", role: .cancel) { }
            } message: { Text("Списки аккаунта изменятся. Импорт возможен лишь раз в месяц.") }
            .onChange(of: env.session.accountKey) { _, _ in request = nil; message = nil; isDone = false }
        }
    }

    private func read(_ result: Result<URL, any Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // A list export is small; anything huge is not one.
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= 10_000_000, let data = try? Data(contentsOf: url),
              let parsed = BookmarkTransfer.shikimori(data) else {
            request = nil
            message = "Это не файл экспорта Shikimori в формате JSON."
            return
        }
        request = parsed
        message = nil
    }

    private func send() async {
        guard !isBusy, let account = env.session.accountKey, let request else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            try await env.session.sendConfirmedAccountRequest(BookmarkTransferEndpoints.importStatus(), for: account)
            try await env.session.sendConfirmedAccountRequest(BookmarkTransferEndpoints.importBookmarks(request), for: account)
            isDone = true
            message = "Сервер принял закладки."
        } catch {
            if ProfileRequestFailure.isCancellation(error) { return }
            if let apiError = error as? AnixartError, case .api(let code, _) = apiError,
               code == BookmarkTransfer.importLimitCode {
                message = "Лимит импорта исчерпан: он возможен раз в месяц."
            } else {
                message = Paginator<Release>.message(for: error)
            }
        }
    }
}
