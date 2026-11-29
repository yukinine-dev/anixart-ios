import SwiftUI
import UIKit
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
    @State private var repeatedPassword = ""
    @State private var showsTelegram = false
    @State private var telegramToken: String?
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
                else if pendingHash != nil { form }
                else if mode == .signIn { signInPage }
                else if mode == .signUp { signUpPage }
                else { restorePage }
            }
            .toolbar {
                if showsForm {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { showsForm = false; resetFlow() } label: { Label("Назад", systemImage: "chevron.left") }
                            .disabled(isBusy)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
        .popupSheet(isPresented: $showsTelegram, onDismiss: {
            // Signing in closes this page too; closing both at once left a black screen.
            guard let token = telegramToken else { return }
            telegramToken = nil
            Task { await signInWithTelegram(token) }
        }) {
            TelegramLoginView { token in telegramToken = token }
        }
    }

    private func signInWithTelegram(_ token: String) async {
        isBusy = true
        errorMessage = nil
        unavailableService = nil
        defer { isBusy = false }
        do {
            try await env.session.signInWithTelegram(idToken: token)
            dismiss()
        } catch {
            // 3 is `NOT_REGISTERED` of the Android `TelegramResponse`.
            if let apiError = error as? AnixartError, case .api(let code, _) = apiError, code == 3 {
                errorMessage = "К этому Telegram не привязан профиль Anixart. Войдите другим способом или создайте профиль по почте. Чтобы входить через Telegram, привяжите его в профиле."
            } else {
                errorMessage = Paginator<Release>.message(for: error)
            }
        }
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
                serviceButton("Яндекс", icon: "SocialYandex")
                serviceButton("ВКонтакте", icon: "SocialVK")
                Button { unavailableService = nil; errorMessage = nil; showsTelegram = true } label: {
                    pill { Image("SocialTelegram").resizable().scaledToFit() } title: { Text("Telegram") }
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                serviceButton("Google", icon: "SocialGoogle")
                Button { open(isRegisterHub ? .signUp : .signIn) } label: {
                    pill { Image(systemName: "envelope") } title: { Text(isRegisterHub ? "Почта" : "Почта или никнейм") }
                }
                .buttonStyle(.plain)
                if let errorMessage {
                    Text(errorMessage).font(.ax(.footnote)).foregroundStyle(.red).multilineTextAlignment(.center)
                }
                if let unavailableService {
                    Text("Вход через \(unavailableService) в этом клиенте пока не работает. Используйте почту.")
                        .font(.ax(.footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                HStack(spacing: 6) {
                    Text(isRegisterHub ? "Уже есть профиль?" : "Нет профиля?").foregroundStyle(.secondary)
                    Button(isRegisterHub ? "Войти" : "Регистрация") { isRegisterHub.toggle(); unavailableService = nil; errorMessage = nil }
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
    private func serviceButton(_ title: String, icon: String) -> some View {
        Button { unavailableService = title } label: {
            pill {
                Image(icon).resizable().scaledToFit()
            } title: {
                VStack(spacing: 1) {
                    Text(title)
                    Text("пока не работает").font(.ax(.caption2)).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// «С возвращением».
    private var signInPage: some View {
        mailPage("С возвращением", "Войдите, чтобы продолжить", button: "Войти") {
            plainField("Почта или никнейм", text: $login, content: .username)
            passwordField("Пароль", text: $password, content: .password)
            linkRow("Забыли пароль?", "Восстановить") { open(.restore) }
            linkRow("Нет профиля?", "Регистрация") { open(.signUp) }
        }
    }

    /// «Создать профиль».
    private var signUpPage: some View {
        mailPage("Создать профиль", "Это займёт меньше минуты", button: "Создать профиль") {
            plainField("Никнейм", text: $login, content: .username)
            plainField("Email", text: $email, content: .emailAddress, keyboard: .emailAddress)
            passwordField("Пароль", text: $password, content: .newPassword)
            passwordField("Повторите пароль", text: $repeatedPassword, content: .newPassword)
            mismatchNote
            linkRow("Уже есть профиль?", "Войти") { open(.signIn) }
        }
    }

    /// «Забыли пароль?»: the new password is asked first, the mailed code after.
    private var restorePage: some View {
        mailPage("Забыли пароль?", "Укажите никнейм или почту, к которой привязан ваш профиль", button: "Продолжить") {
            plainField("Почта или никнейм", text: $login, content: .username)
            passwordField("Новый пароль", text: $password, content: .newPassword)
            passwordField("Повторите пароль", text: $repeatedPassword, content: .newPassword)
            mismatchNote
        }
    }

    @ViewBuilder
    private var mismatchNote: some View {
        if !repeatedPassword.isEmpty, repeatedPassword != password {
            Text("Пароли не совпадают").font(.ax(.footnote)).foregroundStyle(.red)
        }
    }

    private func mailPage<Fields: View>(_ title: String, _ detail: String, button: String,
                                        @ViewBuilder fields: () -> Fields) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image("BrandLogo").resizable().scaledToFit().frame(width: 52, height: 52).accessibilityHidden(true)
                    Text("Anixart").font(.ax(.largeTitle, .semibold))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.ax(.title2, .semibold))
                    Text(detail).font(.ax(.subheadline)).foregroundStyle(.secondary)
                }
                .padding(.top, 16)
                fields()
                if let errorMessage {
                    Text(errorMessage).font(.ax(.footnote)).foregroundStyle(.red)
                }
                Button { Task { await submit() } } label: {
                    Group {
                        if isBusy { ProgressView() } else { Text(button).font(.ax(.headline)) }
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

    private func plainField(_ title: String, text: Binding<String>, content: UITextContentType,
                            keyboard: UIKeyboardType = .default) -> some View {
        TextField(title, text: text)
            .textContentType(content)
            .keyboardType(keyboard)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .modifier(OutlinedField())
    }

    private func passwordField(_ title: String, text: Binding<String>, content: UITextContentType) -> some View {
        HStack {
            Group {
                if showsPassword {
                    TextField(title, text: text).textInputAutocapitalization(.never).autocorrectionDisabled()
                } else {
                    SecureField(title, text: text)
                }
            }
            .textContentType(content)
            Button { showsPassword.toggle() } label: {
                Image(systemName: showsPassword ? "eye.slash" : "eye").foregroundStyle(.secondary)
                    .frame(width: 44, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showsPassword ? "Скрыть пароль" : "Показать пароль")
        }
        .modifier(OutlinedField())
    }

    private func linkRow(_ question: String, _ action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Text(question).foregroundStyle(.secondary)
            Button(action, action: perform).fontWeight(.semibold).foregroundStyle(.primary)
        }
        .font(.ax(.subheadline)).frame(minHeight: 32)
    }

    private func open(_ target: Mode) {
        mode = target
        resetFlow()
        password = ""
        repeatedPassword = ""
        showsPassword = false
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
            return code.count >= 4
        }
        switch mode {
        case .signIn:
            return !login.isEmpty && !password.isEmpty
        case .signUp:
            return !login.isEmpty && email.contains("@") && password.count >= 6 && repeatedPassword == password
        case .restore:
            return !login.isEmpty && password.count >= 6 && repeatedPassword == password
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
            infoMessage = "Код отправлен. Проверьте почту."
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
