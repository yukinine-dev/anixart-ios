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
                Text(title).font(.ax(.body)).foregroundStyle(Color.primary)
                Text(value).font(.ax(.subheadline)).foregroundStyle(Color.secondary)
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

/// «Внешний вид»: the app icon, the accent colour with a sample of what it changes, and
/// everything else is a card with its value.
@MainActor
struct DeviceAppearanceSettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage(DeviceAppearancePreferenceKey.accent) private var accent = AppAccentChoice.anixart.rawValue
    @AppStorage(DeviceAppearancePreferenceKey.deepBlack) private var deepBlack = false
    @AppStorage(ProfileWatchTimeFormat.storageKey) private var watchTime = ProfileWatchTimeFormat.daysAndHours.rawValue
    @AppStorage(DeviceAppearancePreferenceKey.defaultBookmarks) private var bookmarks = BookmarksView.BookmarkTab.favorites.storageKey
    @AppStorage(DeviceAppearancePreferenceKey.launchTab) private var launchTab = "home"
    @AppStorage(DeviceAppearancePreferenceKey.hidesTabLabels) private var hidesTabLabels = false
    @AppStorage(DeviceAppearancePreferenceKey.continueWatching) private var continueWatching = true
    @AppStorage("appearance.winterDecoration") private var winterDecoration = true
    @AppStorage(DeviceAppearancePreferenceKey.bannerAutoplay) private var bannerAutoplay = true
    @AppStorage(DeviceAppearancePreferenceKey.showsSocialLinks) private var showsSocialLinks = true
    @State private var home = HomePreferences()
    @AppStorage(ReleaseDisplayStyle.storageKey) private var releaseDisplay = ReleaseDisplayStyle.list.rawValue

    private var releaseDisplayPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Вид отображения релизов").font(.ax(.body))
            HStack(alignment: .top, spacing: 16) {
                ForEach(ReleaseDisplayStyle.allCases) { style in
                    PictureChoiceCard(title: style.title, isSelected: releaseDisplay == style.rawValue,
                                      action: { releaseDisplay = style.rawValue }) {
                        if style == .list { ListLayoutPicture() } else { GridLayoutPicture() }
                    }
                    .frame(maxWidth: 110)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private static let launchTabs = [("home", "Главная"), ("discover", "Обзор"), ("bookmarks", "Закладки"), ("feed", "Лента")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SettingsPageCard { AppIconPicker() }
                group("Акцентный цвет") {
                    SettingsPageCard { accentPicker }
                }
                SettingsPageCard { releaseDisplayPicker }
                // Laid out like the other choices: a long name beside the title wrapped
                // to two lines and pushed the title off centre.
                SettingsPageCard {
                    SettingsValueRow(title: "Шрифт", value: AppTypefacePreferences.shared.typeface.title) {
                        AppTypefacePickerRow().pickerStyle(.inline)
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
                group("Сезонное оформление") {
                    SettingsPageCard(position: .single) {
                        SettingsSwitchRow(title: "Зимнее оформление", detail: "Снег в шапке и на вкладках. Анимация учитывает уменьшение движения и режим экономии ресурсов.", isOn: $winterDecoration)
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

    /// «Лаванда» looks exactly like the standard colour, so it has no circle of its own.
    private static let accents = AppAccentChoice.allCases.filter { $0 != .lavender }

    private var accentPicker: some View {
        let stored = AppAccentChoice.stored(accent)
        let selected: AppAccentChoice = stored == .lavender ? .anixart : stored
        let palette = AppThemePalette.make(theme: .original, accent: selected, dark: scheme == .dark,
                                           deepBlack: deepBlack)
        return VStack(alignment: .leading, spacing: 14) {
            // The picture first and the colours under it, as in Telegram.
            AccentSample(palette: palette)
            VStack(alignment: .leading, spacing: 3) {
                Text(selected == .anixart ? "Стандартный" : selected.title).font(.ax(.body))
                Text("Красит кнопки, ссылки, переключатели, галочки и подсветку выбранной вкладки. Фон, карточки и основной текст остаются прежними.")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 5), spacing: 8) {
                ForEach(Self.accents) { choice in
                    Button { ThemeTransition.perform { accent = choice.rawValue } } label: {
                        Circle().fill(choice.seed.color)
                            .frame(width: 38, height: 38)
                            .overlay {
                                if choice == selected {
                                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(choice.seed.luminance > 0.35 ? Color.black : Color.white)
                                }
                            }
                            .overlay(Circle().strokeBorder(Color.primary.opacity(choice == selected ? 0.9 : 0), lineWidth: 2).padding(-4))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice == .anixart ? "Стандартный" : choice.title)
                    .accessibilityAddTraits(choice == selected ? .isSelected : [])
                }
            }
        }
    }
}

/// A small page of the app in the chosen accent. Everything in it answers a tap, so the
/// colour is seen on both states; none of it changes a setting.
private struct AccentSample: View {
    let palette: AppThemePalette

    @State private var filter = 0
    @State private var isSubscribed = true
    @State private var isWatched = true
    @State private var tab = RootView.Tab.home

    private static let filters = ["Все", "Выходит", "Анонсы"]

    private var accent: Color { palette.accent.color }
    /// The accent is pale in the dark theme.
    private var onAccent: Color { palette.accent.luminance > 0.35 ? Color.black : Color.white }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            filterStrip
            releaseCard
            actions
            Toggle(isOn: $isSubscribed) {
                Text("Уведомлять о сериях").font(.ax(.subheadline)).foregroundStyle(Color.primary)
            }
            .tint(accent)
            bar
        }
        .padding(14)
        .background(palette.background.color, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .animation(.snappy(duration: 0.25), value: palette)
        .sensoryFeedback(.selection, trigger: [filter, isWatched ? 1 : 0, tab.hashValue])
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Пример акцентного цвета")
    }

    private var filterStrip: some View {
        HStack(spacing: 8) {
            ForEach(Self.filters.indices, id: \.self) { index in
                let isSelected = filter == index
                Button { withAnimation(.snappy(duration: 0.25)) { filter = index } } label: {
                    Text(Self.filters[index]).font(.ax(.subheadline, .medium))
                        .foregroundStyle(isSelected ? onAccent : Color.primary)
                        .padding(.horizontal, 14).frame(height: 32)
                        .background(isSelected ? accent : Color.primary.opacity(0.09), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }

    private var releaseCard: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(accent.opacity(0.22))
                .frame(width: 54, height: 72)
                .overlay(Image(systemName: "play.fill").foregroundStyle(accent))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Название релиза").font(.ax(.subheadline, .semibold)).foregroundStyle(Color.primary)
                Text("12 из 24 эп · 4.8 ★").font(.ax(.caption)).foregroundStyle(Color.secondary)
                Text("Подробнее").font(.ax(.caption, .medium)).foregroundStyle(accent)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(palette.surface.color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Label("Смотреть", systemImage: "play.fill").font(.ax(.subheadline, .semibold))
                .foregroundStyle(onAccent)
                .padding(.horizontal, 18).frame(height: 36)
                .background(accent, in: Capsule())
            Spacer(minLength: 0)
            Button { withAnimation(.snappy(duration: 0.2)) { isWatched.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: isWatched ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(isWatched ? accent : Color.secondary)
                        .contentTransition(.symbolEffect(.replace))
                    Text("Просмотрено").font(.ax(.subheadline)).foregroundStyle(Color.primary)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isWatched ? .isSelected : [])
        }
    }

    /// The bottom bar in small: the open section is spelled out.
    private var bar: some View {
        HStack(spacing: 2) {
            ForEach(RootView.Tab.allCases, id: \.self) { item in
                let isSelected = tab == item
                Button { withAnimation(.snappy(duration: 0.25)) { tab = item } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.systemImage).symbolVariant(isSelected ? .fill : .none)
                        if isSelected {
                            Text(item.title).font(.ax(.footnote, .semibold)).lineLimit(1).fixedSize()
                        }
                    }
                    .foregroundStyle(isSelected ? accent : Color.primary)
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(Color.primary.opacity(isSelected ? 0.12 : 0), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.primary.opacity(0.08), in: Capsule())
        .frame(maxWidth: .infinity)
    }
}

/// «Иконка приложения»: the installed icon and the alternates bundled with the app.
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
        Choice(iconName: nil, preview: "IconPreviewMain", title: "Классика"),
        Choice(iconName: "AppIconDream", preview: "IconPreviewDream", title: "Мечта"),
        Choice(iconName: "AppIconRime", preview: "IconPreviewRime", title: "Иней"),
        Choice(iconName: "AppIconSakura", preview: "IconPreviewSakura", title: "Сакура"),
        Choice(iconName: "AppIconManga", preview: "IconPreviewManga", title: "Манга"),
        Choice(iconName: "AppIconNeko", preview: "IconPreviewNeko", title: "Котик"),
        Choice(iconName: "AppIconPixel", preview: "IconPreviewPixel", title: "Пиксель"),
        Choice(iconName: "AppIconRetro", preview: "IconPreviewRetro", title: "Ретро"),
        Choice(iconName: "AppIconWave", preview: "IconPreviewWave", title: "Волна"),
        Choice(iconName: "AppIconGlitch", preview: "IconPreviewGlitch", title: "Глитч"),
        Choice(iconName: "AppIconPlanet", preview: "IconPreviewPlanet", title: "Планета")
    ]

    /// A name this build no longer carries («AppIconClassic», now the installed icon)
    /// counts as the installed one.
    @State private var current = UIApplication.shared.alternateIconName.flatMap { name in
        AppIconPicker.choices.contains { $0.iconName == name } ? name : nil
    }
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Иконка приложения").font(.ax(.headline))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Self.choices) { choice in
                        let isSelected = current == choice.iconName
                        Button { Task { await select(choice.iconName) } } label: {
                            VStack(spacing: 8) {
                                Image(choice.preview).resizable().scaledToFit()
                                    .frame(width: 84, height: 84)
                                    .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                                    // A fine edge, so white and black icons do not melt into the card.
                                    .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
                                    .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                                    .padding(5)
                                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .strokeBorder(.tint, lineWidth: 3)
                                        .opacity(isSelected ? 1 : 0))
                                    .overlay(alignment: .bottomTrailing) {
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 22))
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(Color(.systemBackground), .tint)
                                        }
                                    }
                                Text(choice.title).font(.ax(.footnote, isSelected ? .semibold : .regular))
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(!UIApplication.shared.supportsAlternateIcons)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                // Room for the shadow inside the scroll view's clip.
                .padding(.vertical, 4)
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
