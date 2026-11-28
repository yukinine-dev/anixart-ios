import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// One full-screen frame: pinch and double-tap zoom on a scroll view, and a vertical
/// drag that dismisses the viewer while the picture is not zoomed.
///
/// SwiftUI has no zoomable container, and a magnify gesture alone can neither keep the
/// zoom nor pan inside it.
@MainActor
struct ZoomableFrameView: UIViewRepresentable {
    let image: UIImage
    /// Vertical distance the picture has been dragged; zero when released and kept.
    let onDrag: (CGFloat) -> Void
    let onDismiss: () -> Void

    func makeUIView(context: Context) -> FrameScrollView {
        let view = FrameScrollView()
        view.set(image)
        view.onDrag = onDrag
        view.onDismiss = onDismiss
        return view
    }

    func updateUIView(_ view: FrameScrollView, context: Context) {
        view.onDrag = onDrag
        view.onDismiss = onDismiss
        view.set(image)
    }
}

enum FrameZoom {
    static let maximum: CGFloat = 4
    static let doubleTap: CGFloat = 2.5
    /// A drag this long, or a flick this fast, closes the viewer.
    static let dismissDistance: CGFloat = 120
    static let dismissVelocity: CGFloat = 900
    /// Zoom from which the picture is worth upscaling, and the largest side it may get.
    static let upscaleThreshold: CGFloat = 1.6
    static let upscaledSideLimit: CGFloat = 4096
    /// Frames looked duller on the iPhone than in the Android viewer. This lift is
    /// tuned by eye and not calibrated against Android.
    static let brightnessLift: Float = 0.03
    static let saturationLift: Float = 1.06

    /// The lifted copy of a frame, optionally Lanczos-enlarged and lightly sharpened.
    /// Enlarging smooths what is there; it cannot add detail.
    static func render(_ bitmap: CGImage, upscale: CGFloat) -> UIImage? {
        let colors = CIFilter.colorControls()
        colors.inputImage = CIImage(cgImage: bitmap)
        colors.brightness = brightnessLift
        colors.saturation = saturationLift
        colors.contrast = 1
        var output = colors.outputImage
        if upscale > 1 {
            let scale = CIFilter.lanczosScaleTransform()
            scale.inputImage = output
            scale.scale = Float(upscale)
            scale.aspectRatio = 1
            let sharpen = CIFilter.sharpenLuminance()
            sharpen.inputImage = scale.outputImage
            sharpen.sharpness = 0.25
            output = sharpen.outputImage
        }
        let space = bitmap.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let output,
              let rendered = CIContext().createCGImage(output, from: output.extent.integral, format: .RGBA8,
                                                       colorSpace: space.model == .rgb ? space : CGColorSpaceCreateDeviceRGB())
        else { return nil }
        return UIImage(cgImage: rendered)
    }

    static func shouldDismiss(distance: CGFloat, velocity: CGFloat) -> Bool {
        abs(distance) > dismissDistance || (abs(velocity) > dismissVelocity && distance * velocity > 0)
    }

    /// The rectangle, in picture coordinates, that a double tap zooms into.
    static func tapRect(around point: CGPoint, bounds: CGSize, scale: CGFloat) -> CGRect {
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        return CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height)
    }
}

final class FrameScrollView: UIScrollView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var onDrag: ((CGFloat) -> Void)?
    var onDismiss: (() -> Void)?

    private let imageView = UIImageView()
    private var source: UIImage?
    private var isUpscaled = false
    private var renderTask: Task<Void, Never>?
    private var laidOutSize = CGSize.zero
    private lazy var dismissPan = UIPanGestureRecognizer(target: self, action: #selector(dragged(_:)))

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = FrameZoom.maximum
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
        // Unzoomed, the picture does not scroll, so the pager underneath gets the swipe.
        isScrollEnabled = false
        imageView.contentMode = .scaleAspectFit
        imageView.layer.minificationFilter = .trilinear
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        dismissPan.delegate = self
        dismissPan.maximumNumberOfTouches = 1
        addGestureRecognizer(dismissPan)
    }

    required init?(coder: NSCoder) { fatalError("not used from a nib") }

    deinit { renderTask?.cancel() }

    func set(_ image: UIImage) {
        guard image !== source else { return }
        renderTask?.cancel()
        source = image
        isUpscaled = false
        imageView.image = image
        zoomScale = 1
        isScrollEnabled = false
        laidOutSize = .zero
        setNeedsLayout()
        render(upscale: 1)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != laidOutSize, bounds.width > 0, bounds.height > 0 {
            laidOutSize = bounds.size
            zoomScale = 1
            imageView.frame = CGRect(origin: .zero, size: bounds.size)
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        isScrollEnabled = zoomScale > 1.01
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        isScrollEnabled = scale > 1.01
        if scale >= FrameZoom.upscaleThreshold { upscale() }
    }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        if zoomScale > 1.01 {
            setZoomScale(1, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            zoom(to: FrameZoom.tapRect(around: point, bounds: bounds.size, scale: FrameZoom.doubleTap), animated: true)
        }
    }

    /// Only a mostly vertical drag on an unzoomed picture is a dismissal.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === dismissPan else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        let velocity = dismissPan.velocity(in: self)
        return zoomScale <= 1.01 && abs(velocity.y) > abs(velocity.x)
    }

    @objc private func dragged(_ gesture: UIPanGestureRecognizer) {
        // Measured against the window: this view moves with the finger.
        let distance = gesture.translation(in: window).y
        switch gesture.state {
        case .changed:
            onDrag?(distance)
        case .ended:
            if FrameZoom.shouldDismiss(distance: distance, velocity: gesture.velocity(in: window).y) { onDismiss?() }
            else { onDrag?(0) }
        case .cancelled, .failed:
            onDrag?(0)
        default:
            break
        }
    }

    /// Once the viewer zooms in, the frame is replaced by an enlarged copy.
    private func upscale() {
        guard !isUpscaled, let bitmap = source?.cgImage else { return }
        let side = CGFloat(max(bitmap.width, bitmap.height))
        let factor = min(2, FrameZoom.upscaledSideLimit / max(1, side))
        guard factor > 1.2 else { return }
        isUpscaled = true
        render(upscale: factor)
    }

    private func render(upscale factor: CGFloat) {
        guard let source, let bitmap = source.cgImage else { return }
        renderTask?.cancel()
        renderTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { FrameZoom.render(bitmap, upscale: factor) }.value
            guard !Task.isCancelled, let self, self.source === source, let result else { return }
            self.imageView.image = result
        }
    }
}
