import SwiftUI
import UIKit
import WebKit
import AnixartKit

/// One card of a settings page, part of a group with MD3 corners.
struct SettingsPageCard<Content: View>: View {
    var position: GroupedCard.Position = .single
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .groupedCard(position, fill: Color.primary.opacity(0.08))
    }
}

/// A title with its current value under it; a tap opens the choices.
struct SettingsValueRow<Choices: View>: View {
    let title: String
    let value: String
    @ViewBuilder var choices: Choices

    var body: some View {
        Menu { choices } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ax(.body)).foregroundStyle(.primary)
                Text(value).font(.ax(.subheadline)).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityValue(value)
    }
}

/// A switch with the explanation inside its own card.
struct SettingsSwitchRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ax(.body))
                if let detail { Text(detail).font(.ax(.subheadline)).foregroundStyle(.secondary) }
            }
        }
    }
}

/// «Тёмная тема» as on Android: when it is on, and «Глубокий чёрный» beside it.
@MainActor
struct DarkThemeSettingsView: View {
    @AppStorage(DeviceAppearancePreferenceKey.colorScheme) private var colorScheme = AppColorSchemePreference.system.rawValue
    @AppStorage(DeviceAppearancePreferenceKey.deepBlack) private var deepBlack = false
    @AppStorage(DeviceAppearancePreferenceKey.scheduleStart) private var scheduleStart = 20
    @AppStorage(DeviceAppearancePreferenceKey.scheduleEnd) private var scheduleEnd = 7

    /// The Android order; the schedule is this client's own addition and goes last.
    private static let order: [AppColorSchemePreference] = [.light, .dark, .system, .lowPower, .schedule]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: GroupedCard.spacing) {
                    ForEach(Array(Self.order.enumerated()), id: \.element) { index, option in
                        SettingsPageCard(position: index == 0 ? .first : (index == Self.order.count - 1 ? .last : .middle)) {
                            row(option)
                        }
                    }
                }
                if colorScheme == AppColorSchemePreference.schedule.rawValue {
                    VStack(spacing: GroupedCard.spacing) {
                        SettingsPageCard(position: .first) { hourRow("Включать в", selection: $scheduleStart) }
                        SettingsPageCard(position: .last) { hourRow("Выключать в", selection: $scheduleEnd) }
                    }
                }
                SettingsPageCard {
                    SettingsSwitchRow(title: "Глубокий чёрный",
                                      detail: "Чёрный фон в тёмной теме: меньше расход на OLED-экране.",
                                      isOn: Binding(get: { deepBlack },
                                                    set: { value in ThemeTransition.perform { deepBlack = value } }))
                }
            }
            .padding()
        }
        .navigationTitle("Тёмная тема").navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ option: AppColorSchemePreference) -> some View {
        let isSelected = colorScheme == option.rawValue
        return Button { ThemeTransition.perform { colorScheme = option.rawValue } } label: {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(option.title).font(.ax(.body)).foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func hourRow(_ title: String, selection: Binding<Int>) -> some View {
        SettingsValueRow(title: title, value: String(format: "%02d:00", selection.wrappedValue)) {
            Picker(title, selection: selection) {
                ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
            }
        }
    }
}

/// «Внешний вид»: the theme is chosen from small pictures of it, the accent from its
/// colour, and everything else is a card with its value.
@MainActor
struct DeviceAppearanceSettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage(DeviceAppearancePreferenceKey.visualTheme) private var visualTheme = AppVisualTheme.original.rawValue
    @AppStorage(DeviceAppearancePreferenceKey.accent) private var accent = AppAccentChoice.anixart.rawValue
    @AppStorage(DeviceAppearancePreferenceKey.deepBlack) private var deepBlack = false
    @AppStorage(ProfileWatchTimeFormat.storageKey) private var watchTime = ProfileWatchTimeFormat.daysAndHours.rawValue
    @AppStorage(DeviceAppearancePreferenceKey.defaultBookmarks) private var bookmarks = BookmarksView.BookmarkTab.favorites.storageKey
    @AppStorage(DeviceAppearancePreferenceKey.launchTab) private var launchTab = "home"
    @AppStorage(DeviceAppearancePreferenceKey.hidesTabLabels) private var hidesTabLabels = false
    @AppStorage(DeviceAppearancePreferenceKey.continueWatching) private var continueWatching = true
    @AppStorage(DeviceAppearancePreferenceKey.bannerAutoplay) private var bannerAutoplay = true
    @AppStorage(DeviceAppearancePreferenceKey.showsSocialLinks) private var showsSocialLinks = true
    @State private var home = HomePreferences()
    @AppStorage(ReleaseDisplayStyle.storageKey) private var releaseDisplay = ReleaseDisplayStyle.list.rawValue

    private var releaseDisplayPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Вид отображения релизов").font(.ax(.body))
            HStack(alignment: .top, spacing: 16) {
                ForEach(ReleaseDisplayStyle.allCases) { style in
                    let isSelected = releaseDisplay == style.rawValue
                    Button { releaseDisplay = style.rawValue } label: {
                        VStack(spacing: 8) {
                            Image(systemName: style == .list ? "list.bullet" : "square.grid.3x2")
                                .font(.system(size: 30))
                                .frame(width: 92, height: 108)
                                .background(Color.primary.opacity(isSelected ? 0.14 : 0.05),
                                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(isSelected ? 0.9 : 0.25), lineWidth: isSelected ? 2.5 : 1))
                            Text(style.title).font(.ax(.footnote, isSelected ? .semibold : .regular))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private static let themes: [AppVisualTheme] = [.original, .accented, .monet]
    private static let launchTabs = [("home", "Главная"), ("discover", "Обзор"), ("bookmarks", "Закладки"), ("feed", "Лента")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                group("Тема") {
                    SettingsPageCard(position: .first) { themePicker }
                    SettingsPageCard(position: .last) { accentPicker }
                }
                SettingsPageCard(position: .first) { AppIconPicker() }
                    .padding(.bottom, -21)
                SettingsPageCard(position: .last) { releaseDisplayPicker }
                SettingsPageCard {
                    HStack {
                        Text("Шрифт").font(.ax(.body))
                        Spacer()
                        AppTypefacePickerRow().labelsHidden().pickerStyle(.menu)
                    }
                }
                group("Вкладки по умолчанию") {
                    SettingsPageCard(position: .first) {
                        SettingsValueRow(title: "Открывать при запуске",
                                         value: Self.launchTabs.first { $0.0 == launchTab }?.1 ?? "Главная") {
                            Picker("Открывать при запуске", selection: $launchTab) {
                                ForEach(Self.launchTabs, id: \.0) { Text($0.1).tag($0.0) }
                            }
                        }
                    }
                    SettingsPageCard(position: .middle) {
                        SettingsValueRow(title: "Вкладка на главной по умолчанию", value: home.defaultTab.title) {
                            Picker("Главная", selection: Binding(get: { home.defaultTab.storageKey }, set: { key in
                                if let tab = HomeTab(storageKey: key) { home.setDefaultTab(tab) }
                            })) { ForEach(HomeTab.allCases) { Text($0.title).tag($0.storageKey) } }
                        }
                    }
                    SettingsPageCard(position: .last) {
                        SettingsValueRow(title: "Вкладка в закладках по умолчанию",
                                         value: BookmarksView.BookmarkTab(storageKey: bookmarks)?.title ?? "Избранное") {
                            Picker("Закладки", selection: $bookmarks) {
                                ForEach(BookmarksView.BookmarkTab.allCases, id: \.self) { Text($0.title).tag($0.storageKey) }
                            }
                        }
                    }
                }
                group("Интерфейс") {
                    SettingsPageCard(position: .first) {
                        SettingsSwitchRow(title: "Продолжить просмотр",
                                          detail: "Показывать на главной и в закладках плашку с последней просмотренной серией.",
                                          isOn: $continueWatching)
                    }
                    SettingsPageCard(position: .middle) {
                        SettingsValueRow(title: "Формат времени просмотра в профиле",
                                         value: ProfileWatchTimeFormat(rawValue: watchTime)?.title ?? "—") {
                            Picker("Формат времени", selection: $watchTime) {
                                ForEach(ProfileWatchTimeFormat.allCases) { Text($0.title).tag($0.rawValue) }
                            }
                        }
                    }
                    SettingsPageCard(position: .last) {
                        SettingsSwitchRow(title: "Компактный вид меню",
                                          detail: "Убрать надписи в нижнем меню, оставить только значки.",
                                          isOn: $hidesTabLabels)
                    }
                }
                group("Обзор") {
                    SettingsPageCard(position: .first) { SettingsSwitchRow(title: "Автолистание баннеров", isOn: $bannerAutoplay) }
                    SettingsPageCard(position: .last) { SettingsSwitchRow(title: "Ссылки на соцсети", isOn: $showsSocialLinks) }
                }
            }
            .padding()
        }
        .navigationTitle("Внешний вид").navigationBarTitleDisplayMode(.inline)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.ax(.subheadline, .semibold)).foregroundStyle(.secondary).padding(.leading, 8)
            VStack(spacing: GroupedCard.spacing) { content() }
        }
    }

    private var themePicker: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Self.themes) { theme in
                let isSelected = AppVisualTheme.stored(visualTheme) == theme
                let palette = AppThemePalette.make(theme: theme, accent: AppAccentChoice.stored(accent),
                                                   dark: scheme == .dark, deepBlack: deepBlack)
                Button { ThemeTransition.perform { visualTheme = theme.rawValue } } label: {
                    VStack(spacing: 8) {
                        ThemePreview(palette: palette, isSelected: isSelected)
                        Text(theme.shortTitle).font(.ax(.footnote, isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(theme.title)
                .accessibilityHint(theme.detail)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var accentPicker: some View {
        let selected = AppAccentChoice.stored(accent)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Акцентный цвет").font(.ax(.body))
                Text(selected.title).font(.ax(.subheadline)).foregroundStyle(.secondary)
            }
            HStack(spacing: 0) {
                ForEach(AppAccentChoice.allCases) { choice in
                    Button { ThemeTransition.perform { accent = choice.rawValue } } label: {
                        Circle().fill(choice.seed.color)
                            .frame(width: 32, height: 32)
                            .overlay {
                                if choice == selected {
                                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                                } else if choice == .anixart {
                                    Text("A").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                                }
                            }
                            .overlay(Circle().strokeBorder(Color.primary.opacity(choice == selected ? 0.9 : 0), lineWidth: 2).padding(-4))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(choice == selected ? .isSelected : [])
                }
            }
        }
    }
}

/// «Иконка приложения»: the four icons of the Android app.
@MainActor
private struct AppIconPicker: View {
    private struct Choice: Identifiable {
        /// Nil is the icon the app is installed with.
        let iconName: String?
        let preview: String
        let title: String
        var id: String { preview }
    }

    private static let choices = [
        Choice(iconName: nil, preview: "IconPreviewMain", title: "Основная"),
        Choice(iconName: "AppIconClassic", preview: "IconPreviewClassic", title: "Классика"),
        Choice(iconName: "AppIconDream", preview: "IconPreviewDream", title: "Мечта"),
        Choice(iconName: "AppIconRime", preview: "IconPreviewRime", title: "Иней")
    ]

    @State private var current = UIApplication.shared.alternateIconName
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Иконка приложения").font(.ax(.body))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Self.choices) { choice in
                        let isSelected = current == choice.iconName
                        Button { Task { await select(choice.iconName) } } label: {
                            VStack(spacing: 8) {
                                Image(choice.preview).resizable().scaledToFit()
                                    .frame(width: 68, height: 68)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .padding(4)
                                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(isSelected ? 0.9 : 0.2), lineWidth: isSelected ? 2.5 : 1))
                                Text(choice.title).font(.ax(.footnote, isSelected ? .semibold : .regular))
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(!UIApplication.shared.supportsAlternateIcons)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .limitedRowOverscroll()
            }
            if let failure { Text(failure).font(.ax(.footnote)).foregroundStyle(.red) }
        }
    }

    private func select(_ name: String?) async {
        guard name != current else { return }
        failure = nil
        do {
            try await UIApplication.shared.setAlternateIconName(name)
            current = name
        } catch {
            failure = "Не удалось сменить иконку: \(error.localizedDescription)"
        }
    }
}

/// A miniature page in the colours of a theme.
private struct ThemePreview: View {
    let palette: AppThemePalette
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Capsule().fill(palette.text.color.opacity(0.8)).frame(width: 36, height: 6)
            ForEach(0..<2, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 6).fill(palette.surface.color).frame(height: 26)
            }
            Spacer(minLength: 0)
            Capsule().fill(palette.accent.color).frame(height: 12)
        }
        .padding(10)
        .frame(height: 118)
        .frame(maxWidth: .infinity)
        .background(palette.background.color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(isSelected ? Color.primary.opacity(0.9) : Color.primary.opacity(0.2), lineWidth: isSelected ? 2.5 : 1))
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).padding(6)
                    .foregroundStyle(palette.accent.color)
            }
        }
        .accessibilityHidden(true)
    }
}

/// «Дополнительно».
@MainActor
struct DeviceAdditionalSettingsView: View {
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @AppStorage(AnixartClient.alternativeConnectionKey) private var alternativeConnection = false
    @State private var confirmsClear = false
    @State private var isCleared = false

    var body: some View {
        ScrollView {
            VStack(spacing: GroupedCard.spacing) {
                SettingsPageCard(position: .first) {
                    SettingsSwitchRow(title: "Режим экономии ресурсов",
                                      detail: "Приостанавливает анимацию витрины и анимированных аватаров. Системное уменьшение движения тоже учитывается.",
                                      isOn: $resourceSaving)
                }
                SettingsPageCard(position: .middle) {
                    SettingsSwitchRow(title: "Альтернативное соединение",
                                      detail: "Активируйте только по рекомендации службы поддержки. Может как помочь, так и нарушить работу приложения.",
                                      isOn: $alternativeConnection)
                }
                SettingsPageCard(position: .last) {
                    Button { confirmsClear = true } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Очистить веб-кэш").font(.ax(.body)).foregroundStyle(.primary)
                            Text(isCleared ? "Веб-кэш очищен." : "Помогает, если веб-плеер или реклама не загружаются.")
                                .font(.ax(.subheadline)).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .navigationTitle("Дополнительно").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Очистить веб-кэш?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Очистить", role: .destructive) { Task { await clearWebCache() } }
            Button("Отмена", role: .cancel) { }
        } message: { Text("Кэш и куки встроенных веб-страниц будут удалены. Вход в Anixart не затрагивается.") }
    }

    private func clearWebCache() async {
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                      modifiedSince: .distantPast)
        isCleared = true
    }
}
