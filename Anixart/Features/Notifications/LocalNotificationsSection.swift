import SwiftUI
import UIKit
import UserNotifications
import AnixartKit

/// The switch for notifications on this device, with an honest account of how they
/// arrive and what the last background run did.
@MainActor
struct LocalNotificationsSection: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @AppStorage(BackgroundNotifications.enabledKey) private var isEnabled = false
    @AppStorage(BackgroundNotifications.lastRunDateKey) private var lastRunDate = 0.0
    @AppStorage(BackgroundNotifications.lastRunResultKey) private var lastRunResult = ""
    @State private var isDenied = false
    @State private var refreshIsOff = false
    @State private var isWorking = false
    @State private var checkResult: String?

    var body: some View {
        VStack(alignment: .leading, spacing: GroupedCard.spacing) {
            Text("На этом iPhone").font(.ax(.subheadline, .medium)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 12).padding(.bottom, 8)
            Toggle(isOn: Binding(get: { isEnabled }, set: { value in Task { await change(to: value) } })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Показывать уведомления").font(.ax(.body))
                    Text("Приложение само проверяет новое в фоне и сообщает о нём")
                        .font(.ax(.subheadline)).foregroundStyle(.secondary)
                }
            }
            .disabled(isWorking)
            .padding(.horizontal, 18).padding(.vertical, 16)
            .groupedCard(isEnabled || isDenied ? .first : .single, fill: Color.primary.opacity(0.08))

            if isDenied {
                row(.last) {
                    Text("iOS запретила уведомления для Anixart.").font(.ax(.subheadline)).foregroundStyle(.red)
                    Button("Открыть настройки iOS") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            } else if isEnabled {
                row(.last) {
                    if refreshIsOff {
                        Text("В настройках iOS выключено «Обновление контента», поэтому в фоне проверок не будет.")
                            .font(.ax(.subheadline)).foregroundStyle(.red)
                    }
                    Text(lastRunText).font(.ax(.subheadline)).foregroundStyle(.secondary)
                    Button(isWorking ? "Проверяю…" : "Проверить сейчас") { Task { await checkNow() } }
                        .disabled(isWorking)
                    if let checkResult {
                        Text("Проверка: \(checkResult)").font(.ax(.subheadline)).foregroundStyle(.secondary)
                    }
                }
            }
            Text("Это не мгновенные push: когда запускать проверку, решает сама iOS, поэтому уведомление может прийти позже, иногда на несколько часов. Если смахнуть Anixart из списка открытых приложений, проверки остановятся до следующего запуска.")
                .font(.ax(.caption)).foregroundStyle(.secondary)
                .padding(.horizontal, 12).padding(.top, 8)
        }
        .task { await readSystemState() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await readSystemState() } }
        }
    }

    private var lastRunText: String {
        guard lastRunDate > 0 else { return "Фоновых проверок ещё не было." }
        let date = Date(timeIntervalSince1970: lastRunDate)
        return "Последняя фоновая проверка: \(date.formatted(date: .abbreviated, time: .shortened)), \(lastRunResult)."
    }

    private func row<Content: View>(_ position: GroupedCard.Position,
                                    @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 16)
            .groupedCard(position, fill: Color.primary.opacity(0.08))
    }

    private func change(to value: Bool) async {
        guard !isWorking else { return }
        checkResult = nil
        guard value else {
            isEnabled = false
            BackgroundNotifications.disable()
            return
        }
        isWorking = true
        defer { isWorking = false }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        isDenied = !granted
        isEnabled = granted
        guard granted else { return }
        // Remembers what is already there, so only later entries are announced.
        await BackgroundNotifications.check(client: env.client, tokenStore: env.tokenStore)
        BackgroundNotifications.schedule()
    }

    private func checkNow() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        checkResult = await BackgroundNotifications.check(client: env.client, tokenStore: env.tokenStore).summary
    }

    private func readSystemState() async {
        refreshIsOff = UIApplication.shared.backgroundRefreshStatus != .available
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        // «Denied» matters only to someone who tried to switch notifications on.
        if status == .denied, isEnabled || isDenied { isDenied = true; isEnabled = false }
        else if status != .denied { isDenied = false }
    }
}
