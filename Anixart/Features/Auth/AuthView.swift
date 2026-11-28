import SwiftUI
import AnixartKit

/// Sign-in and registration.
///
/// Registration is two steps on Anixart: `auth/signUp` returns a `hash` and mails a
/// code, then `auth/verify` exchanges hash + code for a token. The same `verify`
/// call finishes social registration, which is why it takes every credential field.
@MainActor
struct AuthView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Mode = .signIn
    /// The first page: the ways in. The form opens from it.
    @State private var showsForm = false
    @State private var unavailableService: String?
    @State private var login = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var pendingHash: String?
    @State private var isBusy = false
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    enum Mode: Hashable {
        case signIn, signUp, restore
    }

    var body: some View {
        NavigationStack {
            Group {
                if showsForm { form } else { landing }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if showsForm {
                        Button { showsForm = false; resetFlow() } label: { Label("Назад", systemImage: "chevron.left") }
                            .disabled(isBusy)
                    } else {
                        Button("Закрыть") { dismiss() }
                    }
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    /// The Android sign-in page: the logo, «Войти с помощью», the services, then the
    /// login by mail or nickname, registration and «Пропустить».
    private var landing: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image("BrandLogo").resizable().scaledToFit().frame(width: 88, height: 88)
                    .padding(.top, 24)
                    .accessibilityHidden(true)
                Text("Anixart").font(.ax(.largeTitle, .bold)).padding(.bottom, 20)

                Text("Войти с помощью").font(.ax(.subheadline)).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    serviceButton("Яндекс", mark: "Я")
                    serviceButton("ВКонтакте", icon: "SocialVK")
                }
                HStack(spacing: 10) {
                    serviceButton("Telegram", icon: "SocialTelegram")
                    serviceButton("Google", mark: "G")
                }
                if let unavailableService {
                    Text("Вход через \(unavailableService) в этом клиенте пока не работает. Войдите по почте или никнейму.")
                        .font(.ax(.footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                Divider().padding(.vertical, 8)

                Button { open(.signIn) } label: {
                    Label("Почта или никнейм", systemImage: "envelope.fill")
                        .font(.ax(.headline)).foregroundStyle(Theme.popupBackground)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.primary.opacity(0.9), in: Capsule())
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Text("Нет профиля?").foregroundStyle(.secondary)
                    Button("Регистрация") { open(.signUp) }.fontWeight(.semibold)
                }
                .font(.ax(.subheadline))
                .frame(minHeight: 44)

                Button("Пропустить") { dismiss() }
                    .font(.ax(.body, .semibold))
                    .frame(minHeight: 44)

                VStack(spacing: 6) {
                    Text("Регистрируясь или продолжая использовать приложение, вы принимаете условия Пользовательского соглашения и подтверждаете, что ознакомлены с Политикой конфиденциальности.")
                    Link("Пользовательское соглашение", destination: AnixartEnvironment.webBaseURL.appendingPathComponent("terms"))
                }
                .font(.ax(.caption)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.top, 16)
            }
            .padding(24)
        }
    }

    /// A service the original signs in with. None of them is connected here yet, and
    /// each button says so.
    private func serviceButton(_ title: String, icon: String? = nil, mark: String = "") -> some View {
        Button { unavailableService = title } label: {
            VStack(spacing: 3) {
                HStack(spacing: 8) {
                    if let icon { Image(icon).resizable().scaledToFit().frame(width: 20, height: 20) }
                    else { Text(mark).font(.system(size: 18, weight: .bold)) }
                    Text(title).font(.ax(.subheadline, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                }
                Text("пока не работает").font(.ax(.caption2)).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func open(_ target: Mode) {
        mode = target
        resetFlow()
        showsForm = true
    }

    private var form: some View {
            Form {
                Picker("Режим", selection: $mode) {
                    Text("Вход").tag(Mode.signIn)
                    Text("Регистрация").tag(Mode.signUp)
                    Text("Сброс пароля").tag(Mode.restore)
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { _, _ in resetFlow() }

                if pendingHash == nil {
                    credentialFields
                } else {
                    codeField
                }

                if let errorMessage {
                    Text(errorMessage).font(.ax(.footnote)).foregroundStyle(.red)
                }
                if let infoMessage {
                    Text(infoMessage).font(.ax(.footnote)).foregroundStyle(.secondary)
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Spacer()
                            if isBusy { ProgressView() } else { Text(primaryActionTitle).fontWeight(.semibold) }
                            Spacer()
                        }
                    }
                    .disabled(isBusy || !canSubmit)
                }
            }
            .navigationTitle("Аккаунт")
    }

    // MARK: - Fields

    @ViewBuilder
    private var credentialFields: some View {
        Section {
            switch mode {
            case .signIn:
                TextField("Никнейм или email", text: $login)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Пароль", text: $password)
                    .textContentType(.password)

            case .signUp:
                TextField("Никнейм", text: $login)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Пароль", text: $password)
                    .textContentType(.newPassword)

            case .restore:
                TextField("Никнейм или email", text: $login)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        } footer: {
            if mode == .signUp {
                Text("На указанный email придёт код подтверждения.")
            }
        }
    }

    private var codeField: some View {
        Section {
            TextField("Код из письма", text: $code)
                .keyboardType(.numberPad)
            if mode == .restore {
                SecureField("Новый пароль", text: $password)
                    .textContentType(.newPassword)
            }
        } footer: {
            Text("Код отправлен на \(mode == .signUp ? email : login).")
        }
    }

    private var primaryActionTitle: String {
        if pendingHash != nil { return "Подтвердить" }
        switch mode {
        case .signIn: return "Войти"
        case .signUp: return "Зарегистрироваться"
        case .restore: return "Отправить код"
        }
    }

    private var canSubmit: Bool {
        if pendingHash != nil {
            return code.count >= 4 && (mode != .restore || password.count >= 6)
        }
        switch mode {
        case .signIn:
            return !login.isEmpty && !password.isEmpty
        case .signUp:
            return !login.isEmpty && email.contains("@") && password.count >= 6
        case .restore:
            return !login.isEmpty
        }
    }

    // MARK: - Actions

    private func submit() async {
        isBusy = true
        errorMessage = nil
        infoMessage = nil

        do {
            if let hash = pendingHash {
                try await confirm(hash: hash)
            } else {
                try await begin()
            }
        } catch {
            errorMessage = Paginator<Release>.message(for: error)
        }

        isBusy = false
    }

    private func begin() async throws {
        switch mode {
        case .signIn:
            try await env.session.signIn(login: login, password: password)
            dismiss()

        case .signUp:
            let response = try await env.client.send(
                AuthEndpoints.signUp(login: login, email: email, password: password)
            )
            guard let hash = response.hash else {
                throw AnixartError.api(code: AnixartStatus.failed, path: "auth/signUp")
            }
            pendingHash = hash
            infoMessage = "Код отправлен. Проверьте почту."

        case .restore:
            let response = try await env.client.send(AuthEndpoints.restore(data: login))
            guard let hash = response.hash else {
                throw AnixartError.api(code: AnixartStatus.failed, path: "auth/restore")
            }
            pendingHash = hash
            password = ""
            infoMessage = "Код отправлен. Укажите новый пароль."
        }
    }

    private func confirm(hash: String) async throws {
        switch mode {
        case .signUp:
            try await env.session.verify(
                login: login,
                email: email,
                password: password,
                hash: hash,
                code: code
            )
            dismiss()

        case .restore:
            let response = try await env.client.send(
                AuthEndpoints.restoreVerify(data: login, password: password, hash: hash, code: code)
            )
            guard response.profileToken?.token != nil else {
                throw AnixartError.api(code: AnixartStatus.failed, path: "auth/restore/verify")
            }
            // The restore flow returns a usable session, so sign in with the new password.
            try await env.session.signIn(login: login, password: password)
            dismiss()

        case .signIn:
            break
        }
    }

    private func resetFlow() {
        pendingHash = nil
        code = ""
        errorMessage = nil
        infoMessage = nil
    }
}
