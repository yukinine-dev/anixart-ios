import SwiftUI
import AnixartKit

/// «Воспроизведение», grouped and worded as on Android. Items that only make sense on
/// Android (AniXplayer, the backup DNS) are not here.
@MainActor
struct DevicePlaybackSettingsView: View {
    @State private var preferences = PlaybackPreferences()
    @State private var showsRewind = false
    @AppStorage(PlaybackPreferenceKey.preferredQuality) private var preferredQuality = 0
    @AppStorage(PlaybackPreferenceKey.autoNext) private var autoNext = false
    @AppStorage(PlaybackPreferenceKey.remembersPerRelease) private var remembersPerRelease = true
    @AppStorage(PlaybackPreferenceKey.smartSkip) private var smartSkip = true
    @AppStorage(PlaybackPreferenceKey.landscapeOnly) private var landscapeOnly = true
    @AppStorage(PlaybackPreferenceKey.continuesFromLast) private var continuesFromLast = true
    @AppStorage(ExternalPlayerApp.storageKey) private var externalPlayer = ExternalPlayerApp.ask.rawValue
    @AppStorage(ExternalPlayerApp.qualityKey) private var externalQuality = StreamQualityPick.ask
    @AppStorage(DownloadPreferenceKey.quality) private var downloadQuality = StreamQualityPick.highest
    @AppStorage(DownloadPreferenceKey.method) private var downloadMethod = DownloadMethod.builtIn.rawValue
    @AppStorage(PlaybackPreferenceKey.prefersUnofficialSources) private var prefersUnofficialSources = true
    @AppStorage(PlaybackPreferenceKey.kodikHeightLimit) private var kodikHeightLimit = 0

    private static let heights = [360, 480, 720, 1080, 1440, 2160]

    private var player: Binding<String> {
        Binding(get: { preferences.alwaysAsk ? "ask" : preferences.choice.rawValue }, set: { value in
            if value == "ask" { preferences.save(choice: preferences.choice, alwaysAsk: true) }
            else if let choice = PlayerChoice(rawValue: value) { preferences.save(choice: choice, alwaysAsk: false) }
        })
    }

    private var rewind: Int { min(600, max(0, preferences.rewindSeconds)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SettingsPageCard {
                    SettingsValueRow(title: "Видеоплеер",
                                     value: preferences.alwaysAsk ? "Спрашивать" : preferences.choice.title) {
                        Picker("Видеоплеер", selection: player) {
                            Text("Спрашивать").tag("ask")
                            ForEach(PlayerChoice.allCases) { Text($0.title).tag($0.rawValue) }
                        }
                    }
                }
                group("Встроенный видеоплеер") {
                    SettingsPageCard(position: .first) {
                        qualityRow("Приоритет качества во встроенном плеере", selection: $preferredQuality, asks: false)
                    }
                    SettingsPageCard(position: .middle) {
                        Button { showsRewind = true } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Время перемотки опенингов во встроенном плеере").font(.ax(.body))
                                Text("\(rewind / 60) мин \(rewind % 60) сек").font(.ax(.subheadline)).foregroundStyle(.secondary)
                            }
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    SettingsPageCard(position: .middle) {
                        SettingsSwitchRow(title: "Горизонтальное положение",
                                          detail: "Во встроенном плеере разрешить только горизонтальное положение",
                                          isOn: $landscapeOnly)
                    }
                    SettingsPageCard(position: .middle) {
                        SettingsSwitchRow(title: "Автовоспроизведение",
                                          detail: "Во встроенном плеере сразу после окончания видео начинает воспроизводиться следующее",
                                          isOn: $autoNext)
                    }
                    SettingsPageCard(position: .middle) {
                        SettingsSwitchRow(title: "Запоминать скорость и качество",
                                          detail: "Отдельно для каждого релиза", isOn: $remembersPerRelease)
                    }
                    SettingsPageCard(position: .last) {
                        SettingsSwitchRow(title: "Умный пропуск заставки",
                                          detail: "Кнопка появляется там, где вы пропускали заставку в прошлый раз",
                                          isOn: $smartSkip)
                    }
                }
                group("Сторонний видеоплеер") {
                    SettingsPageCard(position: .first) {
                        SettingsValueRow(title: "Сторонний плеер",
                                         value: ExternalPlayerApp(rawValue: externalPlayer)?.title ?? "Спрашивать") {
                            Picker("Сторонний плеер", selection: $externalPlayer) {
                                ForEach(ExternalPlayerApp.allCases) { Text($0.title).tag($0.rawValue) }
                            }
                        }
                    }
                    SettingsPageCard(position: .last) {
                        qualityRow("Приоритет качества в стороннем плеере", selection: $externalQuality, asks: true)
                    }
                }
                group("Загрузка видео") {
                    SettingsPageCard(position: .first) {
                        SettingsValueRow(title: "Способ загрузки видео",
                                         value: (DownloadMethod(rawValue: downloadMethod) ?? .builtIn).title) {
                            Picker("Способ загрузки видео", selection: $downloadMethod) {
                                ForEach(DownloadMethod.allCases) { Text($0.title).tag($0.rawValue) }
                            }
                        }
                    }
                    SettingsPageCard(position: .last) {
                        qualityRow("Приоритет качества при скачивании", selection: $downloadQuality, asks: true)
                    }
                }
                group("Дополнительно") {
                    SettingsPageCard(position: .first) {
                        SettingsSwitchRow(title: "Продолжать с прошлого просмотра",
                                          detail: "Кнопка «Смотреть» становится «Продолжить», а серии сразу открываются в озвучке и источнике прошлого просмотра",
                                          isOn: $continuesFromLast)
                    }
                    SettingsPageCard(position: .last) {
                        SettingsSwitchRow(title: "Непроверенные источники",
                                          detail: "По умолчанию переходить к вариантам из непроверенных источников",
                                          isOn: $prefersUnofficialSources)
                    }
                }
                group("Источники видео") {
                    SettingsPageCard {
                        SettingsValueRow(title: "Качество видео Kodik",
                                         value: kodikHeightLimit == 0 ? "Высокое" : "Среднее") {
                            Picker("Качество видео Kodik", selection: $kodikHeightLimit) {
                                Text("Высокое").tag(0)
                                Text("Среднее, не выше 480p").tag(480)
                            }
                        }
                    }
                    // Android's «Среднее» also drops the advert; here the stream only
                    // exists after it, so the page must not promise that.
                    Text("Реклама Kodik на iPhone показывается при любом выборе: без неё ссылка на видео не выдаётся.")
                        .font(.ax(.footnote)).foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.top, 6)
                }
            }
            .padding()
        }
        .navigationTitle("Воспроизведение").navigationBarTitleDisplayMode(.inline)
        .popupSheet(isPresented: $showsRewind) { RewindTimeSheet(preferences: preferences) }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.ax(.subheadline, .semibold)).foregroundStyle(.tint).padding(.leading, 8)
            VStack(spacing: GroupedCard.spacing) { content() }
        }
    }

    private func qualityTitle(_ value: Int) -> String {
        switch value {
        case StreamQualityPick.ask: return "Спрашивать"
        case StreamQualityPick.highest: return "Максимально доступное"
        case StreamQualityPick.lowest: return "Минимально доступное"
        default: return "\(value)p"
        }
    }

    private func qualityRow(_ title: String, selection: Binding<Int>, asks: Bool) -> some View {
        SettingsValueRow(title: title, value: qualityTitle(selection.wrappedValue)) {
            Picker(title, selection: selection) {
                ForEach((asks ? [StreamQualityPick.ask] : []) + [StreamQualityPick.highest, StreamQualityPick.lowest]
                        + Self.heights, id: \.self) { Text(qualityTitle($0)).tag($0) }
            }
        }
    }
}

/// «Перемотка опенинга»: minutes and seconds on two wheels, saved on request.
@MainActor
private struct RewindTimeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let preferences: PlaybackPreferences
    @State private var minutes: Int
    @State private var seconds: Int

    init(preferences: PlaybackPreferences) {
        self.preferences = preferences
        let total = min(600, max(0, preferences.rewindSeconds))
        _minutes = State(initialValue: total / 60)
        _seconds = State(initialValue: total % 60)
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Перемотка опенинга").font(.ax(.title2, .semibold))
            Text("Вы можете пропустить заставку во время её начала кнопкой перемотки во встроенном плеере. Рекомендуемое время перемотки 1 минута 25 секунд.")
                .font(.ax(.subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack(spacing: 0) {
                wheel("Минуты", unit: "мин", range: 0...10, selection: $minutes)
                wheel("Секунды", unit: "сек", range: 0...59, selection: $seconds)
            }
            .frame(height: 150)
            HStack(spacing: 24) {
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Сохранить") {
                    preferences.setRewindSeconds(min(600, minutes * 60 + seconds))
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .padding(24)
        .presentationDetents([.height(420), .large])
        .presentationDragIndicator(.visible)
    }

    private func wheel(_ title: String, unit: String, range: ClosedRange<Int>, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(Array(range), id: \.self) { Text("\($0) \(unit)").tag($0) }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}
