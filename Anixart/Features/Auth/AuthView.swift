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
    @State private var isRegisterHub = false
    @State private var showsPassword = false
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
                if !showsForm { landing }
                else if mode == .signIn, pendingHash == nil { signInPage }
                else { form }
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

    /// The Android start page and its registration twin: the logo, the services, mail,
    /// the other page and «Пропустить».
    private var landing: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image("BrandLogo").resizable().scaledToFit().frame(width: 104, height: 104)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
                Text("Anixart").font(.ax(.largeTitle, .semibold)).padding(.bottom, 24)

                Text(isRegisterHub ? "Регистрация с помощью" : "Войти с помощью")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                serviceButton("Яндекс", mark: "Я")
                serviceButton("ВКонтакте", icon: "SocialVK")
                serviceButton("Telegram", icon: "SocialTelegram")
                serviceButton("Google", mark: "G")
                Button { open(isRegisterHub ? .signUp : .signIn) } label: {
                    pill { Image(systemName: "envelope") } title: { Text(isRegisterHub ? "Почта" : "Почта или никнейм") }
                }
                .buttonStyle(.plain)
                if let unavailableService {
                    Text("Вход через \(unavailableService) в этом клиенте пока не работает. Используйте почту.")
                        .font(.ax(.footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                HStack(spacing: 6) {
                    Text(isRegisterHub ? "Уже есть профиль?" : "Нет профиля?").foregroundStyle(.secondary)
                    Button(isRegisterHub ? "Войти" : "Регистрация") { isRegisterHub.toggle(); unavailableService = nil }
                        .fontWeight(.semibold).foregroundStyle(.primary)
                }
                .font(.ax(.subheadline))
                .frame(minHeight: 44)

                Button { dismiss() } label: {
                    Text("Пропустить").font(.ax(.body, .semibold))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.2)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                VStack(spacing: 6) {
                    Text("Регистрируясь или продолжая использовать приложение, вы принимаете условия Пользовательского соглашения и подтверждаете, что ознакомлены с Политикой конфиденциальности.")
                    Link("Пользовательское соглашение", destination: AnixartEnvironment.webBaseURL.appendingPathComponent("terms"))
                }
                .font(.ax(.caption)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.top, 28)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Theme.popupBackground.ignoresSafeArea())
    }

    private func pill<Icon: View, Title: View>(@ViewBuilder icon: () -> Icon, @ViewBuilder title: () -> Title) -> some View {
        ZStack {
            title().font(.ax(.body, .medium))
            HStack { icon().frame(width: 24, height: 24); Spacer() }.padding(.horizontal, 22)
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(Color.primary.opacity(0.1), in: Capsule())
        .contentShape(Capsule())
    }

    /// A service the original signs in with. None of them is connected here yet, and
    /// each button says so.
    private func serviceButton(_ title: String, icon: String? = nil, mark: String = "") -> some View {
        Button { unavailableService = title } label: {
            pill {
                if let icon { Image(icon).resizable().scaledToFit() }
                else { Text(mark).font(.system(size: 19, weight: .bold)) }
            } title: {
                VStack(spacing: 1) {
                    Text(title)
                    Text("пока не работает").font(.ax(.caption2)).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// «С возвращением»: the two fields, restore, registration and the white button.
    private var signInPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image("BrandLogo").resizable().scaledToFit().frame(width: 52, height: 52).accessibilityHidden(true)
                    Text("Anixart").font(.ax(.largeTitle, .semibold))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("С возвращением").font(.ax(.title2, .semibold))
                    Text("Войдите, чтобы продолжить").font(.ax(.subheadline)).foregroundStyle(.secondary)
                }
                .padding(.top, 16)
                TextField("Почта или никнейм", text: $login)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .modifier(OutlinedField())
                HStack {
                    Group {
                        if showsPassword {
                            TextField("Пароль", text: $password)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                        } else {
                            SecureField("Пароль", text: $password)
                        }
                    }
                    .textContentType(.password)
                    Button { showsPassword.toggle() } label: {
                        Image(systemName: showsPassword ? "eye.slash" : "eye").foregroundStyle(.secondary)
                            .frame(width: 44, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showsPassword ? "Скрыть пароль" : "Показать пароль")
                }
                .modifier(OutlinedField())
                HStack(spacing: 6) {
                    Text("Забыли пароль?").foregroundStyle(.secondary)
                    Button("Восстановить") { open(.restore) }.fontWeight(.semibold).foregroundStyle(.primary)
                }
                .font(.ax(.subheadline)).frame(minHeight: 32)
                HStack(spacing: 6) {
                    Text("Нет профиля?").foregroundStyle(.secondary)
                    Button("Регистрация") { open(.signUp) }.fontWeight(.semibold).foregroundStyle(.primary)
                }
                .font(.ax(.subheadline)).frame(minHeight: 32)
                if let errorMessage {
                    Text(errorMessage).font(.ax(.footnote)).foregroundStyle(.red)
                }
                Button { Task { await submit() } } label: {
                    Group {
                        if isBusy { ProgressView() } else { Text("Войти").font(.ax(.headline)) }
                    }
                    .foregroundStyle(Theme.popupBackground)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.primary.opacity(canSubmit ? 0.9 : 0.4), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isBusy || !canSubmit)
                .padding(.top, 12)
            }
            .padding(24)
        }
        .background(Theme.popupBackground.ignoresSafeArea())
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

    private struct OutlinedField: ViewModifier {
        func body(content: Content) -> some View {
            content.font(.ax(.body))
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.3)))
        }
    }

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
