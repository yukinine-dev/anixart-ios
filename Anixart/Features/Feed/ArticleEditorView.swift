import SwiftUI
import AnixartKit

/// «Написать»: a text record for the viewer's own blog. Pictures, headings and the
/// other blocks of the Android editor are not offered yet.
@MainActor
struct ArticleEditorView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    /// Nil when the viewer has no blog yet; publishing then creates it first.
    let channelID: Int?
    let account: ProfileAccountKey
    let onPublished: () async -> Void

    @State private var text = ""
    @State private var isSigned = false
    @State private var isSending = false
    @State private var confirms = false
    @State private var errorMessage: String?
    /// Kept after a blog was created, so a retry does not ask for another.
    @State private var createdChannelID: Int?
    @FocusState private var isFocused: Bool

    private var isEmpty: Bool { ArticleDraftPayload.paragraphs(text).isEmpty }

    var body: some View {
        NavigationStack {
            VStack(spacing: GroupedCard.spacing) {
                TextEditor(text: $text)
                    .font(.ax(.body))
                    .scrollContentBackground(.hidden)
                    .focused($isFocused)
                    .padding(12)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Что у вас нового?").font(.ax(.body)).foregroundStyle(.tertiary)
                                .padding(.horizontal, 17).padding(.vertical, 20)
                                .allowsHitTesting(false)
                        }
                    }
                    .groupedCard(.first, fill: Color.primary.opacity(0.08))
                Toggle("Подписать запись моим ником", isOn: $isSigned)
                    .font(.ax(.body))
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .groupedCard(.last, fill: Color.primary.opacity(0.08))
                if let errorMessage {
                    Text(errorMessage).font(.ax(.subheadline)).foregroundStyle(.red).padding(.top, 8)
                }
            }
            .padding()
            .disabled(isSending)
            .navigationTitle("Новая запись")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }.disabled(isSending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending { ProgressView() }
                    else { Button("Опубликовать") { confirms = true }.disabled(isEmpty) }
                }
            }
            .confirmationDialog("Опубликовать запись?", isPresented: $confirms, titleVisibility: .visible) {
                Button("Опубликовать") { Task { await publish() } }
                Button("Отмена", role: .cancel) { }
            } message: {
                Text(channelID == nil && createdChannelID == nil
                     ? "У вас ещё нет блога: он будет создан. Запись увидят другие пользователи."
                     : "Запись увидят другие пользователи.")
            }
        }
        .interactiveDismissDisabled(isSending || !isEmpty)
        .onAppear { isFocused = true }
    }

    private func publish() async {
        guard !isSending, env.session.accountKey == account,
              let payload = ArticleDraftPayload.make(text: text, time: Int(Date().timeIntervalSince1970 * 1000)) else { return }
        isSending = true
        errorMessage = nil
        defer { isSending = false }
        do {
            var target = channelID ?? createdChannelID
            if target == nil {
                let response = try await env.session.sendAccountRequest(ChannelEndpoints.createBlog(), for: account)
                guard let created = response.channel?.id, created > 0 else {
                    errorMessage = "Сервер не создал блог (код \(response.code ?? -1))."
                    return
                }
                createdChannelID = created
                target = created
            }
            guard let target else { return }
            try await env.session.sendConfirmedAccountRequest(
                ArticleEndpoints.create(channelID: target, request: .init(payload: payload, isSigned: isSigned)),
                for: account)
            await onPublished()
            dismiss()
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Self.message(for: error) }
        }
    }

    /// The codes of the Android `ArticleCreateEditResponse`.
    static func message(for error: any Error) -> String {
        if let apiError = error as? AnixartError, case .api(let code, _) = apiError {
            switch code {
            case 3: return "Сервер не принял содержимое записи."
            case 6: return "Достигнут лимит записей. Попробуйте позже."
            case 9: return "Автору блога запрещено публиковать записи."
            case 10: return "Блог заблокирован."
            case 13: return "Блог ещё не создан."
            default: break
            }
        }
        return Paginator<Article>.message(for: error)
    }
}
