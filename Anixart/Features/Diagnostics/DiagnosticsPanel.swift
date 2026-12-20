import SwiftUI
import UIKit
import AnixartKit

/// How far back a report reaches.
enum DiagnosticsSpan: Int, CaseIterable, Identifiable {
    case seconds15 = 15, seconds30 = 30, minute = 60, minutes5 = 300, everything = 0

    var id: Int { rawValue }
    var seconds: TimeInterval? { self == .everything ? nil : TimeInterval(rawValue) }
    var title: String {
        switch self {
        case .seconds15: return "15 с"
        case .seconds30: return "30 с"
        case .minute: return "1 мин"
        case .minutes5: return "5 мин"
        case .everything: return "Всё"
        }
    }
}

/// The report page: the time span, the picture of the screen and the share button.
@MainActor
struct DiagnosticsPanel: View {
    let capture: DiagnosticsCapture
    let signedIn: Bool

    @AppStorage("diagnostics.reportSpan") private var span = DiagnosticsSpan.minute.rawValue
    @AppStorage("diagnostics.reportScreenshot") private var includesScreenshot = true
    @State private var isBuilding = false
    @State private var note: String?

    private var chosen: DiagnosticsSpan { DiagnosticsSpan(rawValue: span) ?? .minute }

    var body: some View {
        Form {
            Section("Какой отрезок взять") {
                Picker("Отрезок", selection: $span) {
                    ForEach(DiagnosticsSpan.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                Text("Событий за это время: \(DiagnosticLog.shared.events(last: chosen.seconds, now: capture.date).count). "
                     + "Время считается назад от нажатия на кнопку жука.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let screenshot = capture.screenshot {
                Section {
                    Toggle("Приложить снимок экрана", isOn: $includesScreenshot)
                    if includesScreenshot {
                        Image(uiImage: screenshot).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 220)
                    }
                } footer: {
                    Text("Проверьте, что на снимке нет ничего личного.")
                }
            }
            Section {
                Button { Task { await share() } } label: {
                    Label(isBuilding ? "Собираю отчёт…" : "Поделиться логами", systemImage: "square.and.arrow.up")
                }
                .disabled(isBuilding)
                Button { Task { await copy() } } label: { Label("Скопировать текст", systemImage: "doc.on.doc") }
                    .disabled(isBuilding)
                if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
            } footer: {
                Text("В отчёте: нажатия, страницы, запросы к серверу и ошибки, системный журнал приложения, окна на экране, падения и конец двух прошлых запусков. Токен, пароль, коды и почта в него не пишутся; набранный текст тоже. Названия страниц и адреса запросов попадают.")
            }
        }
    }

    private func share() async {
        isBuilding = true
        defer { isBuilding = false }
        note = nil
        let report = await capture.report(last: chosen.seconds, signedIn: signedIn)
        do {
            let files = try Self.files(report: report, screenshot: includesScreenshot ? capture.screenshot : nil,
                                       date: capture.date)
            if !DiagnosticsOverlay.shared.present(sharing: files) { note = "Не удалось открыть окно отправки." }
        } catch {
            note = "Не удалось записать отчёт: \(error.localizedDescription)"
        }
    }

    private func copy() async {
        isBuilding = true
        defer { isBuilding = false }
        UIPasteboard.general.string = await capture.report(last: chosen.seconds, signedIn: signedIn)
        note = "Скопировано."
    }

    static func files(report: String, screenshot: UIImage?, date: Date) throws -> [URL] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "anixart-\(formatter.string(from: date))"
        let folder = FileManager.default.temporaryDirectory
        let text = folder.appendingPathComponent(name + ".txt")
        try report.write(to: text, atomically: true, encoding: .utf8)
        guard let png = screenshot?.pngData() else { return [text] }
        let image = folder.appendingPathComponent(name + ".png")
        try png.write(to: image)
        return [text, image]
    }
}

/// «Журнал диагностики» in the settings: the switch for the floating button and the
/// same report page.
@MainActor
struct DiagnosticsSettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @AppStorage(DiagnosticsOverlay.enabledKey) private var showsButton = true
    @State private var capture: DiagnosticsCapture?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle("Плавающая кнопка жука", isOn: $showsButton)
                    Button { capture = .now() } label: { Label("Собрать отчёт сейчас", systemImage: "doc.text") }
                } footer: {
                    Text("Кнопка висит поверх приложения, её можно перетащить. Нажатие открывает отчёт; долгое нажатие отмечает в логе момент, когда случился баг.")
                }
            }
        }
        .navigationTitle("Журнал диагностики").navigationBarTitleDisplayMode(.inline)
        .onChange(of: showsButton) { _, _ in DiagnosticsOverlay.shared.refresh() }
        .navigationDestination(isPresented: Binding(get: { capture != nil }, set: { if !$0 { capture = nil } })) {
            if let capture {
                DiagnosticsPanel(capture: capture, signedIn: env.session.isSignedIn)
                    .navigationTitle("Отчёт").navigationBarTitleDisplayMode(.inline)
            }
        }
    }
}
