import CoreImage
import Foundation
import os

/// The size of the network, as upstream names them. A larger one restores more and
/// costs more GPU time per frame.
enum Anime4KModel: CaseIterable, Sendable {
    case small, medium, large

    var restorePasses: [Anime4KPass] {
        switch self {
        case .small: return Anime4KChain.restore
        case .medium: return Anime4KChain.restoreM
        case .large: return Anime4KChain.restoreL
        }
    }

    var upscalePasses: [Anime4KPass] {
        switch self {
        case .small: return Anime4KChain.upscaleX2
        case .medium: return Anime4KChain.upscaleX2M
        case .large: return Anime4KChain.upscaleX2L
        }
    }
}

/// Runs a converted Anime4K chain over one frame.
///
/// The hand-written kernel next door measures an edge and sharpens it. These are
/// trained convolutions: `restore` is four 3x3 layers with a residual connection
/// that was fitted to undo the blur and compression a low-bitrate encode leaves,
/// and `upscaleX2` is four more plus a depth-to-space layer that doubles the
/// picture. That is a different kind of thing from a sharpener, and it is why
/// faces come back rather than just getting crisper edges.
///
/// Each job comes in three sizes of network, see `Anime4KModel`.
///
/// The passes and their wiring are generated from the upstream shaders -- see
/// `Anime4KChain.swift` and `Tools/convert-anime4k.py`. Nothing here knows what
/// any pass does; it only knows how to feed one.
enum Anime4KFilter {
    private static let log = Logger(subsystem: "app.anixart.client", category: "player")

    private static let library: Data? = {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib") else {
            log.notice("no default.metallib in the bundle; Anime4K is unavailable")
            return nil
        }
        return try? Data(contentsOf: url)
    }()

    /// One `CIKernel` per generated function, built once per model, and only for a
    /// model that is asked for.
    ///
    /// There are several kernels in each chain, and `CIKernel(functionName:)` parses
    /// the library each time it is called -- doing that sixty times a second
    /// would cost more than the convolutions.
    private static let smallKernels = build(.small)
    private static let mediumKernels = build(.medium)
    private static let largeKernels = build(.large)

    private static func kernels(for model: Anime4KModel) -> [String: CIKernel] {
        switch model {
        case .small: return smallKernels
        case .medium: return mediumKernels
        case .large: return largeKernels
        }
    }

    /// Empty when any kernel of the model fails: half a network is no network.
    private static func build(_ model: Anime4KModel) -> [String: CIKernel] {
        guard let library else { return [:] }
        var built: [String: CIKernel] = [:]
        for pass in model.restorePasses + model.upscalePasses {
            guard built[pass.function] == nil else { continue }
            do {
                built[pass.function] = try CIKernel(
                    functionName: pass.function,
                    fromMetalLibraryData: library
                )
            } catch {
                log.error(
                    "Anime4K kernel \(pass.function, privacy: .public) failed: \(error.localizedDescription, privacy: .public)"
                )
                return [:]
            }
        }
        return built
    }

    static func isAvailable(_ model: Anime4KModel) -> Bool { !kernels(for: model).isEmpty }

    /// Undoes what the encode did, at the frame's own resolution.
    static func restore(_ image: CIImage, model: Anime4KModel) -> CIImage? {
        run(model.restorePasses, with: kernels(for: model), on: image)
    }

    /// Doubles the picture.
    ///
    /// Worth it only when the display is actually asking for more pixels than
    /// the frame has; the caller decides, as mpv does with its `WHEN` directive.
    static func upscaleX2(_ image: CIImage, model: Anime4KModel) -> CIImage? {
        run(model.upscalePasses, with: kernels(for: model), on: image)
    }

    private static func run(_ chain: [Anime4KPass], with kernels: [String: CIKernel], on image: CIImage) -> CIImage? {
        guard !kernels.isEmpty else { return nil }

        // Every pass computes its own sampling position from `dest.coord()` and
        // the sizes it is handed, and that arithmetic assumes an image whose
        // extent starts at the origin. A frame off the player does, but say so
        // rather than rely on it.
        let start = image.extent
        guard start.width > 0, start.height > 0 else { return nil }
        var images: [String: CIImage] = [
            "MAIN": image.transformed(by: CGAffineTransform(
                translationX: -start.origin.x,
                y: -start.origin.y
            ))
        ]

        for pass in chain {
            guard let kernel = kernels[pass.function],
                  let sized = images[pass.sizedLike]
            else { return nil }

            let width = (sized.extent.width * pass.scale).rounded()
            let height = (sized.extent.height * pass.scale).rounded()
            let extent = CGRect(x: 0, y: 0, width: width, height: height)

            var arguments: [Any] = []
            var sources: [CGSize] = []
            for name in pass.binds {
                guard let bound = images[name] else { return nil }
                // The convolutions read a one-pixel ring, so the edge rows have
                // to sample something.
                arguments.append(bound.clampedToExtent())
                arguments.append(CIVector(x: bound.extent.width, y: bound.extent.height))
                sources.append(CGSize(width: bound.extent.width, height: bound.extent.height))
            }
            arguments.append(CIVector(x: width, y: height))

            guard let output = kernel.apply(
                extent: extent,
                roiCallback: { index, rect in
                    // The region of interest is in the *source's* pixels, which
                    // are not the destination's when a pass doubles the picture.
                    let source = sources[Int(index)]
                    let scaleX = source.width / width
                    let scaleY = source.height / height
                    return rect
                        .applying(CGAffineTransform(scaleX: scaleX, y: scaleY))
                        .insetBy(dx: -2, dy: -2)
                },
                arguments: arguments
            ) else { return nil }

            images[pass.save] = output.cropped(to: extent)
        }

        return images["MAIN"]
    }
}
