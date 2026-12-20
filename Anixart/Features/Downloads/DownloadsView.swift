import AVKit
import SwiftUI
import AnixartKit

/// «Загрузки»: downloaded episodes, the queue, and the download settings.
@MainActor
struct DownloadsView: View {
    @State private var center = EpisodeDownloadCenter.shared
    @State private var playing: URL?
    @State private var confirmsClear = false
    @State private var usedBytes: Int64 = 0
    @State private var freeBytes: Int64?
    @AppStorage(DownloadPreferenceKey.quality) private var quality = 0
    @AppStorage(DownloadPreferenceKey.wifiOnly) private var wifiOnly = true

    private var groups: [(title: String, items: [EpisodeDownloadRecord])] {
        Dictionary(grouping: center.records, by: \.releaseTitle)
            .map { (title: $0.key, items: $0.value.sorted { $0.episodeNumber < $1.episodeNumber }) }
            .sorted { $0.title < $1.title }
    }

    var body: some View {
        List {
            if center.records.isEmpty {
                ContentUnavailableView(
                    "Загрузок пока нет",
                    systemImage: "arrow.down.circle",
                    description: Text("В списке серий откройте меню ⋮ и выберите «Скачать все серии».")
                )
                .listRowBackground(Color.clear)
            }
            Section("Место на устройстве") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(ByteCountFormatter.string(fromByteCount: usedBytes, countStyle: .file))
                            .font(.ax(.title2, .bold))
                        Text("занято загрузками").font(.ax(.subheadline)).foregroundStyle(.secondary)
                    }
                    if let freeBytes, freeBytes + usedBytes > 0 {
                        ProgressView(value: Double(usedBytes), total: Double(freeBytes + usedBytes))
                    }
                    Text("Скачано видео: \(center.records.filter { $0.state == .finished }.count)"
                         + (freeBytes.map { " · Свободно \(ByteCountFormatter.string(fromByteCount: $0, countStyle: .file))" } ?? ""))
                        .font(.ax(.caption)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.items) { record in
                        row(record)
                    }
                }
            }
            Section {
                Picker("Качество загрузки", selection: $quality) {
                    Text("Спрашивать").tag(StreamQualityPick.ask)
                    Text("Максимально доступное").tag(StreamQualityPick.highest)
                    Text("Минимально доступное").tag(StreamQualityPick.lowest)
                    Text("360p").tag(360)
                    Text("480p").tag(480)
                    Text("720p").tag(720)
                    Text("1080p").tag(1080)
                    Text("1440p").tag(1440)
                    Text("2160p").tag(2160)
                }
                Toggle(isOn: $wifiOnly) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Только по Wi-Fi")
                        Text("В мобильной сети загрузка дождётся Wi-Fi").font(.ax(.caption)).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Загрузка видео")
            } footer: {
                Text("Смена параметра «Только по Wi-Fi» действует после перезапуска приложения. Серии хранятся в самом приложении.")
            }
            Section {
                Button("Удалить все загрузки", role: .destructive) { confirmsClear = true }
                    .disabled(center.records.isEmpty)
            } footer: {
                if center.records.isEmpty { Text("Загрузок нет") }
            }
        }
        .settingsCardStyle()
        .task(id: center.records.filter { $0.state == .finished }.count) {
            usedBytes = center.usedBytes()
            freeBytes = EpisodeDownloadCenter.freeBytes()
        }
        .navigationTitle("Загрузки")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: Binding(get: { playing != nil }, set: { if !$0 { playing = nil } })) {
            if let playing {
                VideoPlayer(player: AVPlayer(url: playing)).ignoresSafeArea()
            }
        }
        .confirmationDialog("Удалить все загрузки?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { center.deleteAll() }
            Button("Отмена", role: .cancel) { }
        }
    }

    @ViewBuilder
    private func row(_ record: EpisodeDownloadRecord) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.episodeName).font(.ax(.subheadline, .medium))
                switch record.state {
                case .queued:
                    Text("В очереди").font(.ax(.caption)).foregroundStyle(.secondary)
                case .downloading:
                    ProgressView(value: record.progress)
                    Text("\(Int(record.progress * 100))%").font(.ax(.caption)).foregroundStyle(.secondary)
                case .finished:
                    Text("Готово").font(.ax(.caption)).foregroundStyle(.secondary)
                case .failed:
                    Text(record.message ?? "Не удалось скачать").font(.ax(.caption)).foregroundStyle(.red)
                }
            }
            Spacer(minLength: 0)
            if record.state == .finished, let url = center.fileURL(for: record) {
                Button { playing = url } label: { Image(systemName: "play.circle.fill").font(.title2) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Смотреть \(record.episodeName)")
            } else if record.state == .queued || record.state == .downloading {
                Button { center.cancel(record) } label: { Image(systemName: "xmark.circle").font(.title2) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Отменить загрузку")
            }
        }
        .swipeActions {
            Button("Удалить", role: .destructive) { center.delete(record) }
        }
    }
}
