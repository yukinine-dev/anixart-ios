import SwiftUI

/// The pieces the Android account pages are built of: an outlined field, a wide button,
/// an empty page and a dialog.
struct AndroidOutlined: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.ax(.body))
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.3)))
    }
}

/// «24/32» under a field.
struct AndroidCounter: View {
    let count: Int
    let limit: Int

    var body: some View {
        Text("\(count)/\(limit)").font(.ax(.caption)).monospacedDigit().foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 16)
    }
}

/// A password with the eye that shows it.
struct AndroidPasswordField: View {
    let title: String
    @Binding var text: String
    var content: UITextContentType = .password
    @State private var isShown = false

    var body: some View {
        HStack {
            Group {
                if isShown {
                    TextField(title, text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
                } else {
                    SecureField(title, text: $text)
                }
            }
            .textContentType(content)
            Button { isShown.toggle() } label: {
                Image(systemName: isShown ? "eye.slash.fill" : "eye.fill").foregroundStyle(Color.secondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isShown ? "Скрыть пароль" : "Показать пароль")
        }
        .modifier(AndroidOutlined())
    }
}

/// The wide grey capsule under a form; its words fade while there is nothing to send.
struct AndroidWideButton: View {
    let title: String
    var isBusy = false
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isBusy {
                    ProgressView()
                } else {
                    Text(title).font(.ax(.body, .medium))
                        .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.primary.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isBusy)
    }
}

/// Words in the middle of an otherwise empty page.
struct AndroidEmptyPage: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(spacing: 10) {
            Text(title).font(.ax(.body, .semibold))
            if let detail { Text(detail).font(.ax(.body)).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity)
    }
}

/// The centred dialog over a dimmed page: a title, the fields and two quiet buttons at
/// the bottom right. Shown as a full-screen cover.
struct AndroidDialog<Content: View>: View {
    let title: String
    let confirmTitle: String
    var canConfirm = true
    var isBusy = false
    var showsCancel = true
    let onCancel: () -> Void
    let onConfirm: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(title).font(.ax(.title, .regular))
                    content
                    HStack(spacing: 28) {
                        Spacer()
                        if showsCancel { Button("Отмена", action: onCancel).disabled(isBusy) }
                        if isBusy {
                            ProgressView()
                        } else {
                            Button(confirmTitle, action: onConfirm).disabled(!canConfirm)
                        }
                    }
                    .font(.ax(.body, .medium))
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                }
                .padding(26)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .frame(maxWidth: 420)
                .padding(24)
                .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .presentationBackground(.clear)
    }
}
