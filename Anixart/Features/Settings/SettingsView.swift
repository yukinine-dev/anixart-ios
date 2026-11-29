import SwiftUI
import AnixartKit

/// Settings, reached from the gear on Главная.
///
/// Laid out like the Android beta 3 settings: rounded groups of cards, each with a round
/// icon, a title and a line saying what is inside. Only implemented subsystems are
/// exposed; Android's ad and import/export cards have no counterpart here, and the
/// iOS-only items (haptics, Kodik diagnostics, request compatibility) sit beside them.
@MainActor
struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @AppStorage(DeviceAppearancePreferenceKey.colorScheme) private var colorScheme = AppColorSchemePreference.system.rawValue
    @AppStorage(DeviceAppearancePreferenceKey.deepBlack) private var deepBlack = false

    /// «Тёмная тема» stands alone at the top, as on Android.
    private var themeRows: [SettingsRowModel] {
        let mode = (AppColorSchemePreference(rawValue: colorScheme) ?? .system).title
        return [
            SettingsRowModel(icon: "moon.fill", title: "Тёмная тема",
                             subtitle: deepBlack ? "\(mode) · Глубокий чёрный" : mode,
                             kind: .destination({ AnyView(DarkThemeSettingsView()) }))
        ]
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        if let label = info?["AnixartVersionLabel"] as? String { return "Версия \(label) · Сборка \(build) (\(short))" }
        return "Версия \(short) · Сборка \(build)"
    }

    /// «11 beta 3 · сборка 195» under «Проверить обновления».
    private var updateSubtitle: String {
        let info = Bundle.main.infoDictionary
        let version = info?["AnixartVersionLabel"] as? String ?? info?["CFBundleShortVersionString"] as? String ?? "—"
        return "Версия \(version) · сборка \(info?["CFBundleVersion"] as? String ?? "—")"
    }

    /// Account settings and signing out live in «Редактировать профиль».
    private var accountRows: [SettingsRowModel] {
        guard env.session.profile == nil else { return [] }
        return [
            SettingsRowModel(icon: "person.crop.circle", title: "Войти", subtitle: "Списки, закладки и комментарии",
                             kind: .action { dismiss(); env.session.promptSignIn(direct: true) })
        ]
    }

    private var appRows: [SettingsRowModel] {
        [
            SettingsRowModel(icon: "bell.fill", title: "Уведомления", subtitle: "Новые серии и релизы, записи, комментарии",
                             kind: .destination({ AnyView(ProfileNotificationPreferencesView(account: env.session.accountKey)) })),
            SettingsRowModel(icon: "play.fill", title: "Воспроизведение", subtitle: "Видеоплеер, качество, автовоспроизведение",
                             kind: .destination({ AnyView(DevicePlaybackSettingsView()) })),
            SettingsRowModel(icon: "arrow.down.to.line", title: "Загрузки", subtitle: "Качество, сеть, скачанные серии",
                             kind: .destination({ AnyView(DownloadsView()) })),
            SettingsRowModel(icon: "paintpalette.fill", title: "Внешний вид", subtitle: "Акцентный цвет, шрифт, вкладки по умолчанию",
                             kind: .destination({ AnyView(DeviceAppearanceSettingsView()) })),
            SettingsRowModel(icon: "internaldrive.fill", title: "Данные и память", subtitle: "Импорт и экспорт закладок, кэш",
                             kind: .destination({ AnyView(DeviceDataSettingsView()) })),
            SettingsRowModel(icon: "waveform", title: "Вибро-отклик", subtitle: "Сила и события, которые откликаются",
                             kind: .destination({ AnyView(DeviceHapticsSettingsView()) })),
            SettingsRowModel(icon: "ellipsis", title: "Дополнительно", subtitle: "Экономия ресурсов, альтернативное соединение, веб-кэш",
                             kind: .destination({ AnyView(DeviceAdditionalSettingsView()) }))
        ]
    }

    private var infoRows: [SettingsRowModel] {
        let web = AnixartEnvironment.webBaseURL
        return [
            SettingsRowModel(icon: "questionmark", title: "Помощь", subtitle: "Ответы на частые вопросы",
                             kind: .url(web.appendingPathComponent("faq"))),
            SettingsRowModel(icon: "checkmark.shield.fill", title: "Правила сообщества", subtitle: "Правила общения и публикаций",
                             kind: .url(web.appendingPathComponent("rules"))),
            SettingsRowModel(icon: "doc.text.fill", title: "Пользовательское соглашение", subtitle: "Условия использования",
                             kind: .url(web.appendingPathComponent("terms"))),
            SettingsRowModel(icon: "arrow.down.app.fill", title: "Проверить обновления", subtitle: updateSubtitle,
                             kind: .destination({ AnyView(UpdateCheckView()) }))
        ]
    }

    private var reportRows: [SettingsRowModel] {
        [
            SettingsRowModel(icon: "ladybug.fill", title: "Сообщить об ошибке", subtitle: "Страница ошибок этого клиента на GitHub",
                             kind: .url(URL(string: "https://github.com/yukinine-dev/anixart-ios/issues/new")!))
        ]
    }

    // Kodik carries almost every voice-over, and what its page does can only be measured on
    // a real device -- four runs in a simulator saw nothing at all.
    private var diagnosticsRows: [SettingsRowModel] {
        [
            SettingsRowModel(icon: "doc.text.magnifyingglass", title: "Журнал диагностики",
                             subtitle: "Отправить, если был чёрный экран",
                             kind: .destination({ AnyView(ScreenLogView()) })),
            SettingsRowModel(icon: "stethoscope", title: "Проверить Kodik", subtitle: "Что отдаёт страница плеера на этом устройстве",
                             kind: .destination({ AnyView(KodikDiagnosticsView()) })),
            SettingsRowModel(icon: "arrow.left.arrow.right", title: "Совместимость запросов", subtitle: "Переключатели для поиска причины отказов сервера",
                             kind: .destination({ AnyView(RequestCompatibilityView()) }))
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    SettingsGroup(rows: accountRows)
                    SettingsGroup(rows: themeRows)
                    SettingsGroup(rows: appRows)
                    SettingsGroup(rows: infoRows)
                    SettingsGroup(rows: reportRows)
                    SettingsGroup(rows: diagnosticsRows)

                    VStack(spacing: 8) {
                        Text(versionText).font(.ax(.subheadline)).foregroundStyle(.secondary).monospacedDigit()
                        Text("Неофициальный клиент Anixart для iOS. Приложение не связано с "
                             + "командой Anixart и использует её общедоступный API.")
                            .font(.ax(.caption)).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 8)
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .anixartAppearance()
        .onAppear { ScreenDiagnostics.shared.snapshot("settings opened") }
    }
}

/// The black-screen log: what it holds and the button that shares it.
@MainActor
private struct ScreenLogView: View {
    private let url = ScreenDiagnostics.shared.fileURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Если был чёрный экран, перезапустите приложение и отправьте этот файл. В нём только названия экранов, их размеры и отметки о зависаниях: ни ника, ни токена.")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary)
                if FileManager.default.fileExists(atPath: url.path) {
                    ShareLink(item: url) { Label("Отправить журнал", systemImage: "square.and.arrow.up") }
                        .buttonStyle(.borderedProminent)
                    Text(String(((try? String(contentsOf: url, encoding: .utf8)) ?? "").suffix(4_000)))
                        .font(.system(size: 10, design: .monospaced)).textSelection(.enabled)
                } else {
                    Text("Журнал пока пуст.").font(.ax(.subheadline))
                }
            }
            .padding()
        }
        .navigationTitle("Журнал диагностики").navigationBarTitleDisplayMode(.inline)
    }
}
