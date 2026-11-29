import CoreImage
import SwiftUI
import UIKit
import os

/// The top and bottom average colors of a poster, for the gradient tint
/// Android's `ReleaseBackdropTint` paints behind the release header -- that
/// backdrop has no blur, just a gradient pulled from the artwork's own colors.
struct PosterTint: Equatable {
    var top: Color
    var bottom: Color

    /// A light, readable version of the top color for text drawn over the tinted header:
    /// hue kept, saturation held in a mid range, brightness raised.
    var accent: Color {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(top).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else { return .secondary }
        return Color(hue: Double(hue), saturation: Double(min(max(saturation, 0.3), 0.55)), brightness: 0.88)
    }

    static let neutral = PosterTint(top: Color(white: 0.16), bottom: Color(white: 0.08))
}

enum PosterColorExtractor {
    /// The edge strips behind the two sides of the header, in top-down unit coordinates.
    /// They skip the top and bottom of a poster, where the lettering usually is.
    static let leftEdge = CGRect(x: 0, y: 0.2, width: 0.25, height: 0.55)
    static let rightEdge = CGRect(x: 0.75, y: 0.2, width: 0.25, height: 0.55)

    /// The poster's most vivid hue, lightened, for text drawn on the dark header. Pixels are
    /// bucketed by hue and weighted by saturation x brightness, so a pink-haired character
    /// outweighs a grey background; the result is the average of the heaviest bucket.
    static func dominantAccent(of image: UIImage, in unitRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> Color? {
        guard let source = image.cgImage else { return nil }
        let crop = CGRect(x: unitRect.minX * CGFloat(source.width), y: unitRect.minY * CGFloat(source.height),
                          width: unitRect.width * CGFloat(source.width), height: unitRect.height * CGFloat(source.height))
        guard let cgImage = source.cropping(to: crop) else { return nil }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }

        let buckets = 12
        var weight = [Double](repeating: 0, count: buckets)
        var hueSum = [Double](repeating: 0, count: buckets)
        var saturationSum = [Double](repeating: 0, count: buckets)
        var count = [Double](repeating: 0, count: buckets)
        for index in 0..<(side * side) {
            let color = UIColor(red: CGFloat(pixels[index * 4]) / 255, green: CGFloat(pixels[index * 4 + 1]) / 255,
                                blue: CGFloat(pixels[index * 4 + 2]) / 255, alpha: 1)
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            guard color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha),
                  saturation > 0.25, brightness > 0.2 else { continue }
            let bucket = min(buckets - 1, Int(hue * CGFloat(buckets)))
            weight[bucket] += Double(saturation * brightness)
            hueSum[bucket] += Double(hue)
            saturationSum[bucket] += Double(saturation)
            count[bucket] += 1
        }
        guard let best = weight.indices.max(by: { weight[$0] < weight[$1] }), count[best] > 0 else { return nil }
        let hue = hueSum[best] / count[best]
        let saturation = min(max(saturationSum[best] / count[best], 0.4), 0.65)
        return Color(hue: hue, saturation: saturation, brightness: 0.92)
    }

    /// The hue that covers the largest part of the picture, counting only clearly
    /// coloured pixels and halving the warm ones, which are mostly skin and paper.
    static func widestHue(of image: UIImage) -> Color? {
        guard let source = image.cgImage else { return nil }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        let samples: [(hue: Double, saturation: Double, brightness: Double)] = (0..<(side * side)).map { index in
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            UIColor(red: CGFloat(pixels[index * 4]) / 255, green: CGFloat(pixels[index * 4 + 1]) / 255,
                    blue: CGFloat(pixels[index * 4 + 2]) / 255, alpha: 1)
                .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
            return (Double(hue), Double(saturation), Double(brightness))
        }
        guard let hue = widestHue(samples) else { return nil }
        return Color(hue: hue, saturation: 0.72, brightness: 0.95)
    }

    /// Pure part of `widestHue(of:)`: hues in 0...1.
    static func widestHue(_ samples: [(hue: Double, saturation: Double, brightness: Double)]) -> Double? {
        let buckets = 12
        var weight = [Double](repeating: 0, count: buckets)
        var sum = [Double](repeating: 0, count: buckets)
        var count = [Double](repeating: 0, count: buckets)
        for sample in samples where sample.saturation > 0.22 && sample.brightness > 0.2 {
            let bucket = min(buckets - 1, max(0, Int(sample.hue * Double(buckets))))
            let isWarm = sample.hue < 0.14 || sample.hue > 0.93
            weight[bucket] += isWarm ? 0.5 : 1
            sum[bucket] += sample.hue
            count[bucket] += 1
        }
        guard let best = weight.indices.max(by: { weight[$0] < weight[$1] }), count[best] > 0 else { return nil }
        return sum[best] / count[best]
    }

    private static let context = CIContext(options: [.workingColorSpace: NSNull()])
    private static let log = Logger(subsystem: "app.anixart.client", category: "release-tint")

    /// Samples the top and bottom thirds of `image` with `CIAreaAverage`, the
    /// same cheap single-pixel reduction `Palette`/Glide-style extraction uses.
    /// `image` should already be a small thumbnail -- this does no downsampling
    /// of its own.
    static func tint(of image: UIImage) -> PosterTint {
        guard let cgImage = image.cgImage else {
            log.notice("tint: no cgImage, falling back to neutral")
            return .neutral
        }
        let ciImage = CIImage(cgImage: cgImage)
        let top = average(of: ciImage, in: CGRect(x: 0, y: 0, width: 1, height: 1.0 / 3))
        let bottom = average(of: ciImage, in: CGRect(x: 0, y: 2.0 / 3, width: 1, height: 1.0 / 3))
        let result = PosterTint(top: top?.color ?? PosterTint.neutral.top, bottom: bottom?.color ?? PosterTint.neutral.bottom)
        // Read live via iMazing's device console, filtered to "release-tint", while
        // opening a release page -- no screenshot needed to check these numbers.
        log.notice("tint: source=\(cgImage.width, privacy: .public)x\(cgImage.height, privacy: .public) top=\(top?.hex ?? "nil->neutral", privacy: .public) bottom=\(bottom?.hex ?? "nil->neutral", privacy: .public)")
        return result
    }

    /// `unitRect` is top-down (y=0 at the visual top), matching `UIImage`'s own
    /// convention; Core Image's extent is bottom-up, so y is flipped here.
    private static func average(of image: CIImage, in unitRect: CGRect) -> (color: Color, hex: String)? {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return nil }
        let region = CGRect(
            x: extent.minX + unitRect.minX * extent.width,
            y: extent.minY + (1 - unitRect.maxY) * extent.height,
            width: unitRect.width * extent.width,
            height: unitRect.height * extent.height
        ).intersection(extent)
        guard !region.isEmpty,
              let filter = CIFilter(name: "CIAreaAverage",
                                     parameters: [kCIInputImageKey: image, kCIInputExtentKey: CIVector(cgRect: region)]),
              let output = filter.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                        format: .RGBA8, colorSpace: nil)
        let color = Color(red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[2]) / 255)
        let hex = String(format: "#%02X%02X%02X", pixel[0], pixel[1], pixel[2])
        return (color, hex)
    }
}
