import Photos
import SwiftUI

/// Frames full screen: swipe sideways to page, up or down to close, pinch or double
/// tap to zoom. Reduce Motion shows one stationary page with VoiceOver adjustment.
@MainActor
struct ReleaseScreenshotGalleryView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let presentation: ReleaseScreenshotPresentation
    @State private var model: ReleaseScreenshotGalleryModel?
    /// The page the pager rests on; follows the finger and, animated, the arrow buttons.
    @State private var position: Int?
    @State private var dragOffset: CGFloat = 0
    @State private var isSaving = false
    @State private var saveMessage: String?

    init(presentation: ReleaseScreenshotPresentation) {
        self.presentation = presentation
        _position = State(initialValue: presentation.initialIndex)
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = displayScale.isFinite ? max(1, displayScale) : 1
            let edge = max(geometry.size.width, geometry.size.height)
            let pixels = edge.isFinite ? min(2048, max(1, edge * scale)) : 1200
            Group {
                if presentation.viewer == env.session.viewerKey, let model, !model.isInvalidated {
                    if model.urls.isEmpty {
                        Text("Кадров нет").font(.ax(.subheadline))
                    } else if reduceMotion {
                        page(model.selectedIndex, model: model)
                    } else {
                        pager(model)
                    }
                } else { ProgressView().tint(.white) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityAdjustableAction { direction in
                guard let model else { return }
                switch direction {
                case .increment: model.select(model.selectedIndex + 1)
                case .decrement: model.select(model.selectedIndex - 1)
                @unknown default: break
                }
            }
            .task(id: GalleryLoadKey(pixels: Int(pixels.rounded(.up)), active: scenePhase == .active, viewer: env.session.viewerKey)) {
                if model == nil {
                    model = ReleaseScreenshotGalleryModel(urls: presentation.urls, initialIndex: presentation.initialIndex,
                                                          viewer: presentation.viewer, session: env.session)
                }
                if scenePhase == .active { await model?.loadVisibleImages(pixelSize: pixels) }
                else { model?.suspend() }
            }
        }
        .offset(y: dragOffset)
        .background(Color.black.opacity(backdropOpacity).ignoresSafeArea())
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .presentationBackground(.clear)
        .safeAreaInset(edge: .top) { header.opacity(dragOffset == 0 ? 1 : 0) }
        .alert("Кадры", isPresented: Binding(get: { saveMessage != nil }, set: { if !$0 { saveMessage = nil } })) {
            Button("Понятно", role: .cancel) { }
        } message: { Text(saveMessage ?? "") }
        .onDisappear { model?.invalidate() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { model?.suspend() } }
        .onChange(of: env.session.viewerKey) { _, current in
            if presentation.viewer != current { model?.invalidate(); dismiss() }
        }
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
    }

    /// The black behind the frame thins out while it is dragged away.
    private var backdropOpacity: Double {
        let progress = Double(abs(dragOffset)) / 500
        return 1 - min(0.6, progress)
    }

    /// Close on the left; the counter and «Загрузить» on the right. Nothing sits over
    /// the frame itself and there is no bottom bar.
    private var header: some View {
        HStack(spacing: 8) {
            Button { close() } label: {
                Image(systemName: "xmark").font(.ax(.headline)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Закрыть кадры")
            Spacer()
            if presentation.urls.count > 1 {
                let current = (model?.selectedIndex ?? presentation.initialIndex) + 1
                Text("\(current) из \(presentation.urls.count)")
                    .font(.ax(.subheadline, .medium)).monospacedDigit()
            }
            Button { Task { await save() } } label: {
                Group {
                    if isSaving { ProgressView().tint(.white) }
                    else { Image(systemName: "arrow.down.to.line").font(.ax(.headline)) }
                }
                .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Загрузить")
            .disabled(isSaving || model == nil)
        }
        .padding(.horizontal, 8)
    }

    private func close() {
        model?.invalidate()
        dismiss()
    }

    /// Saves the file as the server sent it, not the downsampled copy on screen.
    private func save() async {
        guard !isSaving, let model, model.urls.indices.contains(model.selectedIndex) else { return }
        isSaving = true
        defer { isSaving = false }
        guard let data = await ImageLoader.shared.data(for: model.urls[model.selectedIndex]) else {
            saveMessage = "Не удалось загрузить кадр."
            return
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            saveMessage = "Нет доступа к Фото. Разрешите добавление в настройках iOS."
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            saveMessage = "Кадр сохранён в Фото."
        } catch {
            saveMessage = "Не удалось сохранить: \(error.localizedDescription)"
        }
    }

    /// A paging scroll view, one frame per screen with a gap between frames. A page-style
    /// `TabView` was rebuilt while the finger was still moving (the model swaps its three
    /// resident images as the selection changes) and the neighbouring frames touched, so
    /// they read as one sheet.
    private func pager(_ model: ReleaseScreenshotGalleryModel) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(model.urls.indices, id: \.self) { index in
                    page(index, model: model)
                        .padding(.horizontal, 10)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $position)
        .scrollIndicators(.hidden)
        // The swipe moves the selection; the buttons and VoiceOver move the pager.
        .onChange(of: position) { _, page in
            if let page { model.select(page) }
        }
        .onChange(of: model.selectedIndex) { _, index in
            guard position != index else { return }
            withAnimation(.smooth(duration: 0.3)) { position = index }
        }
        // The model ignores selections until it is active, and reloading it after the
        // app returns must not leave the pager somewhere else.
        .onAppear { position = model.selectedIndex }
    }

    @ViewBuilder
    private func page(_ index: Int, model: ReleaseScreenshotGalleryModel) -> some View {
        Group {
            if let image = model.images[index] {
                ZoomableFrameView(image: image, onDrag: { distance in
                    if distance == 0 {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragOffset = 0 }
                    } else { dragOffset = distance }
                }, onDismiss: { close() })
                    .accessibilityLabel("Кадр \(index + 1) из \(model.urls.count)")
            } else if case .some(.failed(let problem)) = model.pageStates[index] {
                VStack(spacing: 16) {
                    Image(systemName: "photo.badge.exclamationmark").font(.ax(.largeTitle))
                    Text(problem.message).font(.ax(.subheadline)).multilineTextAlignment(.center)
                    if problem == .loadFailed {
                        Button("Попробовать ещё раз") { Task { await model.retry(index) } }
                            .font(.ax(.headline)).buttonStyle(.bordered)
                    }
                }
                .padding()
            } else if model.residentIndices.contains(index) {
                ProgressView().tint(.white).accessibilityLabel("Загрузка кадра \(index + 1)")
            } else { Color.clear }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct GalleryLoadKey: Equatable {
    let pixels: Int
    let active: Bool
    let viewer: ProfileViewerKey
}
