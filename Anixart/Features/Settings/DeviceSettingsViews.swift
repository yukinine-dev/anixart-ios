import SwiftUI
import AnixartKit

enum DeviceAppearancePreferenceKey {
    static let colorScheme = "appearance.colorScheme"
    static let defaultBookmarks = "appearance.defaultBookmarks"
    static let resourceSaving = "appearance.resourceSaving"
    static let continueWatching = "appearance.continueWatching"
    static let continueWatchingDismissed = "appearance.continueWatching.dismissed"
    static let bannerAutoplay = "appearance.bannerAutoplay"
    static let showsSocialLinks = "appearance.showsSocialLinks"
    static let launchTab = "appearance.launchTab"
    static let hidesTabLabels = "appearance.hidesTabLabels"
    static let scheduleStart = "appearance.scheduleStart"
    static let scheduleEnd = "appearance.scheduleEnd"
    static let visualTheme = "appearance.visualTheme"
    static let accent = "appearance.accent"
    static let deepBlack = "appearance.deepBlack"
}

enum PlaybackPreferenceKey {
    /// Picture height the built-in player opens at; 0 is the tallest available.
    static let preferredQuality = "playback.preferredQuality"
    static let autoNext = "playback.autoNext"
    static let remembersPerRelease = "playback.remembersPerRelease"
    static let smartSkip = "playback.smartSkip"
    /// The built-in player holds landscape; off lets it follow the device.
    static let landscapeOnly = "playback.landscapeOnly"
    /// «Смотреть» turns into «Продолжить N серию». Separate from the «Продолжить
    /// просмотр» card, as on Android.
    static let continuesFromLast = "playback.continuesFromLast"
}

enum AppColorSchemePreference: String, CaseIterable, Identifiable {
    case system, light, dark, lowPower, schedule
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "По умолчанию"
        case .light: return "Выключена"
        case .dark: return "Включена"
        case .lowPower: return "В режиме энергосбережения"
        case .schedule: return "По расписанию"
        }
    }
    func colorScheme(lowPower: Bool, now: Date = .now) -> ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        case .lowPower: return lowPower ? .dark : .light
        case .schedule:
            // Dark from the start hour until the end hour, across midnight when the
            // start is later than the end (20:00 to 07:00 by default).
            let defaults = UserDefaults.standard
            let start = defaults.object(forKey: DeviceAppearancePreferenceKey.scheduleStart) as? Int ?? 20
            let end = defaults.object(forKey: DeviceAppearancePreferenceKey.scheduleEnd) as? Int ?? 7
            let hour = Calendar.current.component(.hour, from: now)
            let dark = start > end ? (hour >= start || hour < end) : (hour >= start && hour < end)
            return dark ? .dark : .light
        }
    }
}

@MainActor
struct DevicePlaybackSettingsView: View {
    @State private var preferences = PlaybackPreferences()
    @AppStorage(PlaybackPreferenceKey.preferredQuality) private var preferredQuality = 0
    @AppStorage(PlaybackPreferenceKey.autoNext) private var autoNext = false
    @AppStorage(PlaybackPreferenceKey.remembersPerRelease) private var remembersPerRelease = true
    @AppStorage(PlaybackPreferenceKey.smartSkip) private var smartSkip = true
    @AppStorage(PlaybackPreferenceKey.landscapeOnly) private var landscapeOnly = true
    @AppStorage(PlaybackPreferenceKey.continuesFromLast) private var continuesFromLast = true
    @AppStorage(ExternalPlayerApp.storageKey) private var externalPlayer = ExternalPlayerApp.ask.rawValue
    @AppStorage(ExternalPlayerApp.qualityKey) private var externalQuality = StreamQualityPick.ask
    private var player: Binding<String> {
        Binding(get: { preferences.alwaysAsk ? "ask" : preferences.choice.rawValue }, set: { value in
            if value == "ask" { preferences.save(choice: preferences.choice, alwaysAsk: true) }
            else if let choice = PlayerChoice(rawValue: value) { preferences.save(choice: choice, alwaysAsk: false) }
        })
    }
    private var rewind: Int { min(600, max(0, preferences.rewindSeconds)) }
    private func setRewind(_ seconds: Int) { preferences.setRewindSeconds(min(600, max(0, seconds))) }

    private func rewindWheel(_ title: String, unit: String, range: ClosedRange<Int>, value: Int,
                             set: @escaping (Int) -> Void) -> some View {
        Picker(title, selection: Binding(get: { value }, set: set)) {
            ForEach(Array(range), id: \.self) { Text("\($0) \(unit)").tag($0) }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    var body: some View {
        Form {
            Section {
                Picker("Видеоплеер", selection: player) {
                    Text("Спрашивать").tag("ask")
                    ForEach(PlayerChoice.allCases) { Text($0.title).tag($0.rawValue) }
                }
            } footer: { Text("АниксПлеер — отдельное Android-приложение; в клиенте iOS он не используется.") }
            Section {
                Picker("Качество по умолчанию", selection: $preferredQuality) {
                    Text("Максимально доступное").tag(0)
                    // No picture is one line tall, so this always ends at the lowest one.
                    Text("Минимально доступное").tag(1)
                    Text("360p").tag(360)
                    Text("480p").tag(480)
                    Text("720p").tag(720)
                    Text("1080p").tag(1080)
                    Text("1440p").tag(1440)
                    Text("2160p").tag(2160)
                }
            } footer: { Text("Для источников, у которых есть несколько качеств (например, Kodik). Если выбранного нет, берётся ближайшее. Во время просмотра качество можно сменить в плеере.") }
            Section {
                Toggle("Следующая серия автоматически", isOn: $autoNext)
                Toggle("Запоминать скорость и качество", isOn: $remembersPerRelease)
                Toggle("Умный пропуск заставки", isOn: $smartSkip)
            } footer: { Text("Автопереход открывает следующую серию, когда текущая досмотрена до конца (встроенный плеер). Скорость и качество запоминаются для каждого релиза. Кнопка пропуска заставки появляется там, где вы пропускали её в прошлый раз, а в первый раз — в первые две с половиной минуты.") }
            Section {
                Toggle("Продолжать с прошлого просмотра", isOn: $continuesFromLast)
            } footer: { Text("Кнопка «Смотреть» становится «Продолжить», а серии сразу открываются в озвучке и источнике прошлого просмотра. Озвучка и источник запоминаются на этом устройстве.") }
            Section("Сторонний видеоплеер") {
                Picker("Сторонний плеер", selection: $externalPlayer) {
                    ForEach(ExternalPlayerApp.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Приоритет качества в стороннем плеере", selection: $externalQuality) {
                    Text("Спрашивать").tag(StreamQualityPick.ask)
                    Text("Максимально доступное").tag(StreamQualityPick.highest)
                    Text("Минимально доступное").tag(StreamQualityPick.lowest)
                    ForEach([360, 480, 720, 1080, 1440, 2160], id: \.self) { Text("\($0)p").tag($0) }
                }
            }
            Section {
                Toggle("Горизонтальное положение", isOn: $landscapeOnly)
            } footer: { Text("Во встроенном плеере разрешить только горизонтальное положение.") }
            Section("Перемотка опенинга") {
                HStack(spacing: 0) {
                    rewindWheel("Минуты", unit: "мин", range: 0...10, value: rewind / 60) { setRewind($0 * 60 + rewind % 60) }
                    rewindWheel("Секунды", unit: "сек", range: 0...59, value: rewind % 60) { setRewind(rewind / 60 * 60 + $0) }
                }
                .frame(height: 120)
                Text("Кнопка перемотки во встроенном плеере пропускает заставку. Рекомендуемое время: 1 минута 25 секунд.")
                    .font(.ax(.caption)).foregroundStyle(.secondary)
            }
        }
        .settingsCardStyle()
        .navigationTitle("Воспроизведение").navigationBarTitleDisplayMode(.inline)
    }
}

enum ImageCacheSettings {
    static let storageKey = "data.imageCacheLimitMB"
    static let defaultLimitMB = 1024
    static let maximumLimitMB = 4096
    static func boundedLimit(_ value: Int) -> Int { min(maximumLimitMB, max(128, value)) }
}

@MainActor
struct DeviceDataSettingsView: View {
    @State private var limit = Double(ImageCacheSettings.boundedLimit(UserDefaults.standard.object(forKey: ImageCacheSettings.storageKey) as? Int ?? ImageCacheSettings.defaultLimitMB))
    @State private var usedBytes = 0
    @State private var confirmsClear = false
    @State private var isBusy = false
    @State private var showsImport = false
    @State private var showsExport = false

    private func transferRow(_ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ax(.body)).foregroundStyle(.primary)
                Text(detail).font(.ax(.subheadline)).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Управление закладками").font(.ax(.subheadline, .semibold)).foregroundStyle(.secondary).padding(.leading, 8)
                VStack(spacing: GroupedCard.spacing) {
                    SettingsPageCard(position: .first) {
                        transferRow("Импорт закладок", "Загрузить закладки в приложение со сторонних ресурсов") { showsImport = true }
                    }
                    SettingsPageCard(position: .last) {
                        transferRow("Экспорт закладок", "Выгрузить закладки из приложения отдельным файлом на свое устройство") { showsExport = true }
                    }
                }
                .padding(.bottom, 14)
                Text("Кэш").font(.ax(.subheadline, .semibold)).foregroundStyle(.secondary).padding(.leading, 8)
                VStack(spacing: GroupedCard.spacing) {
                    SettingsPageCard(position: .first) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(usedBytes), countStyle: .memory))
                                    .font(.ax(.title, .semibold)).monospacedDigit()
                                Text("из \(Int(limit)) МБ").font(.ax(.subheadline)).foregroundStyle(.secondary)
                            }
                            ProgressView(value: min(1, Double(usedBytes) / max(1, limit * 1_048_576)))
                            Text("Изображения").font(.ax(.caption)).foregroundStyle(.secondary)
                        }
                    }
                    SettingsPageCard(position: .middle) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Размер кэша изображений").font(.ax(.body))
                            Text("\(Int(limit)) МБ").font(.ax(.subheadline)).foregroundStyle(.secondary).monospacedDigit()
                            Slider(value: $limit, in: 128...Double(ImageCacheSettings.maximumLimitMB), step: 128) { editing in
                                guard !editing else { return }
                                Task {
                                    await ImageLoader.shared.setCacheLimit(mebibytes: Int(limit))
                                    usedBytes = await ImageLoader.shared.cacheUsage()
                                }
                            }
                            .accessibilityLabel("Размер кэша изображений")
                        }
                    }
                    SettingsPageCard(position: .last) {
                        Button { confirmsClear = true } label: {
                            Text("Очистить кэш").font(.ax(.body)).foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Данные и память").navigationBarTitleDisplayMode(.inline)
        .popupSheet(isPresented: $showsImport) { BookmarkImportSheet() }
        .popupSheet(isPresented: $showsExport) { BookmarkExportSheet() }
        .disabled(isBusy)
        .task { usedBytes = await ImageLoader.shared.cacheUsage() }
        .confirmationDialog("Очистить кэш изображений?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Очистить", role: .destructive) { Task {
                isBusy = true
                await ImageLoader.shared.clearCache()
                usedBytes = await ImageLoader.shared.cacheUsage()
                isBusy = false
            } }
            Button("Отмена", role: .cancel) { }
        } message: { Text("Изображения будут загружены заново. Данные аккаунта и списки просмотра не удаляются.") }
    }
}

/// Вибро-отклик, подстраивающийся под происходящее: лайки и закладки отдаются
/// коротким «пружинистым» паттерном, пропуск опенинга и смена серии -- своим,
/// а системные события (ошибки, подтверждение необратимых действий) -- резким.
/// Сила и то, какие группы событий откликаются, настраиваются здесь.
@MainActor
struct DeviceHapticsSettingsView: View {
    @AppStorage(AppHapticsPreferenceKey.enabled) private var enabled = true
    @AppStorage(AppHapticsPreferenceKey.intensity) private var intensity = AppHapticIntensity.normal.rawValue
    @AppStorage(AppHapticCategory.interface.storageKey) private var interfaceEnabled = true
    @AppStorage(AppHapticCategory.social.storageKey) private var socialEnabled = true
    @AppStorage(AppHapticCategory.player.storageKey) private var playerEnabled = true
    @AppStorage(AppHapticCategory.system.storageKey) private var systemEnabled = true
    @AppStorage(AppHapticsPreferenceKey.contentReactive) private var contentReactive = false
    @AppStorage(AppHapticsPreferenceKey.contentSensitivity) private var contentSensitivity = AppHapticContentSensitivity.normal.rawValue

    private func isOn(_ category: AppHapticCategory) -> Binding<Bool> {
        switch category {
        case .interface: return $interfaceEnabled
        case .social: return $socialEnabled
        case .player: return $playerEnabled
        case .system: return $systemEnabled
        }
    }

    var body: some View {
        Form {
            Section { Toggle("Вибро-отклик", isOn: $enabled) } footer: {
                Text("Короткая вибрация на лайки, закладки, события плеера и системные уведомления. Подстраивается под то, что происходит -- у разных событий разный характер отклика.")
            }
            Section("Сила") {
                Picker("Сила отклика", selection: $intensity) {
                    ForEach(AppHapticIntensity.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .disabled(!enabled)
                Button("Проверить") { AppHaptics.shared.play(.likeOn) }
                    .disabled(!enabled)
            }
            Section("События") {
                ForEach(AppHapticCategory.allCases) { category in
                    Toggle(isOn: isOn(category)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(category.title)
                            Text(category.detail).font(.ax(.caption)).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(!enabled)
                }
            }
            Section {
                Toggle("Реакция на звук в аниме", isOn: $contentReactive)
                    .disabled(!enabled || !playerEnabled)
                Picker("Чувствительность", selection: $contentSensitivity) {
                    ForEach(AppHapticContentSensitivity.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .disabled(!enabled || !playerEnabled || !contentReactive)
            } footer: {
                Text("Экспериментально: вибрация на резкий всплеск громкости в звуке самой серии -- выстрел, взрыв, удар. Это не распознавание сцен, а реакция на громкость, поэтому может сработать и на громкую музыку. Действует только во встроенном плеере и применяется при открытии следующей серии или смене качества.")
            }
        }
        .settingsCardStyle()
        .navigationTitle("Вибро-отклик").navigationBarTitleDisplayMode(.inline)
    }
}

/// Experiments for the case where the server answers writes (a comment, a rating)
/// with an error although reading works. They change how requests introduce
/// themselves; nothing else.
@MainActor
struct RequestCompatibilityView: View {
    @AppStorage("diagnostics.androidUserAgent") private var androidUserAgent = false
    @AppStorage("diagnostics.omitAPIVersion") private var omitAPIVersion = false

    var body: some View {
        Form {
            Section {
                Toggle("User-Agent как у Android", isOn: $androidUserAgent)
                Toggle("Не отправлять API-Version", isOn: $omitAPIVersion)
            } footer: {
                Text("Включайте по одному, затем попробуйте поставить оценку или написать комментарий. Если сервер отвечает ошибкой без причины («код 5», «аккаунт заблокирован» при чистом здоровье аккаунта), одно из этих значений может быть причиной. Сообщите, какая комбинация помогла. По умолчанию всё выключено.")
            }
        }
        .navigationTitle("Совместимость запросов")
        .navigationBarTitleDisplayMode(.inline)
    }
}
