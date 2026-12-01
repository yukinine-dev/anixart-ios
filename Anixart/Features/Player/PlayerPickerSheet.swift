import SwiftUI

/// "Выберите плеер": the Android dialog's three options and "Спрашивать всегда",
/// laid out as an iOS dialog of large buttons.
@MainActor
struct PlayerPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let preferences: PlaybackPreferences
    /// False when nothing was found but the hosting's own page, which the
    /// embedded and external players cannot do anything with.
    let supportsDirectPlayback: Bool
    /// Where the stream came from, when it is not the hosting the user picked.
    let streamSourceName: String?
    /// True for Kodik, which does serve the episode but only tells its own page,
    /// and only once its advert has played. So the built-in player is reachable
    /// -- at the cost of watching the advert first, exactly as in the original
    /// app -- even though nothing was resolved ahead of time.
    let embeddedNeedsAdvert: Bool
    /// A hosting of the same voice-over that does hand over a stream, if there
    /// is one. Naming it beats telling the user playback is simply impossible.
    let alternativeSourceName: String?
    let onContinue: (PlayerChoice) -> Void

    /// The player used last time; its button is the highlighted one.
    @State private var preferred: PlayerChoice = .web
    @State private var alwaysAsk = true

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                VStack(spacing: 4) {
                    Text("Выберите плеер")
                        .font(.ax(.headline))
                    // Anixart's hostings serve player pages, so a stream that was
                    // found came from somewhere else; say where before playing it.
                    if supportsDirectPlayback, let streamSourceName {
                        Text("Видео найдено на «\(streamSourceName)»")
                            .font(.ax(.subheadline))
                            .foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.bottom, 6)

                ForEach(PlayerChoice.allCases) { option in
                    optionButton(option)
                }

                Toggle(isOn: $alwaysAsk) {
                    Text("Спрашивать всегда").font(.ax(.body))
                }
                .tint(Theme.accent)
                .padding(.horizontal, 20)
                .frame(minHeight: 52)

                Button { dismiss() } label: {
                    Text("Отмена")
                        .font(.ax(.body, .medium))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.primary.opacity(0.1), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.fraction(0.68), .large])
        .onAppear {
            preferred = isAvailable(preferences.choice) ? preferences.choice : .web
            alwaysAsk = preferences.alwaysAsk
        }
    }

    /// One tap picks the player and starts it, as in an iOS action dialog.
    private func optionButton(_ option: PlayerChoice) -> some View {
        let available = isAvailable(option)
        let isPreferred = preferred == option
        return Button {
            preferences.save(choice: option, alwaysAsk: alwaysAsk)
            onContinue(option)
            dismiss()
        } label: {
            VStack(spacing: 3) {
                Text(option.title).font(.ax(.body, .semibold))
                Text(summary(for: option, available: available))
                    .font(.ax(.footnote))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(isPreferred ? Theme.accent.opacity(0.28) : Color.primary.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .opacity(available ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .accessibilityAddTraits(isPreferred ? .isSelected : [])
    }

    /// Only the web player can show a hosting's own page; the other two need a
    /// stream they can hand to AVFoundation.
    private func isAvailable(_ option: PlayerChoice) -> Bool {
        if option == .web || supportsDirectPlayback { return true }
        return option == .embedded && embeddedNeedsAdvert
    }

    private func summary(for option: PlayerChoice, available: Bool) -> String {
        guard available else { return unavailableReason }
        if option == .embedded, !supportsDirectPlayback, embeddedNeedsAdvert {
            return "Сначала реклама источника, затем серия здесь"
        }
        return option.summary
    }

    private var unavailableReason: String {
        if let alternativeSourceName {
            return "Источник отдаёт страницу плеера, а не видео. Видео есть у источника «\(alternativeSourceName)» — закройте и выберите его."
        }
        return "Источник отдаёт страницу плеера, а не видео — его может показать только Веб-плеер"
    }
}
