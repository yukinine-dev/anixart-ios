import CoreImage
import XCTest
@testable import Anixart

final class Anime4KPresetTests: XCTestCase {
    private let context = CIContext(options: [.workingColorSpace: NSNull(), .workingFormat: CIFormat.RGBAh])

    /// Grey with a darker square: enough of an edge for the networks to work on.
    private var picture: CIImage {
        let ground = CIImage(color: CIColor(red: 0.6, green: 0.6, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 64, height: 48))
        return CIImage(color: CIColor(red: 0.2, green: 0.2, blue: 0.2))
            .cropped(to: CGRect(x: 20, y: 12, width: 24, height: 24))
            .composited(over: ground)
    }

    /// Mean of the colour channels, 0...1.
    private func brightness(_ image: CIImage) -> Double {
        let width = Int(image.extent.width), height = Int(image.extent.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            context.render(image, toBitmap: buffer.baseAddress!, rowBytes: width * 4,
                           bounds: image.extent, format: .RGBA8, colorSpace: nil)
        }
        var total = 0
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            for channel in 0..<3 { total += Int(pixels[offset + channel]) }
        }
        return Double(total) / Double(width * height * 3 * 255)
    }

    /// Both networks add a correction to the picture, so a broken kernel or a wrong
    /// wiring shows as a picture that is black, white or far from the source.
    func testEveryNetworkLoadsAndKeepsThePicture() throws {
        let expected = brightness(picture)
        for model in Anime4KModel.allCases {
            XCTAssertTrue(Anime4KFilter.isAvailable(model), "\(model) kernels did not load")
            let restored = try XCTUnwrap(Anime4KFilter.restore(picture, model: model), "\(model) restore")
            XCTAssertEqual(restored.extent.size, CGSize(width: 64, height: 48), "\(model) restore")
            XCTAssertEqual(brightness(restored), expected, accuracy: 0.08, "\(model) restore")
            let doubled = try XCTUnwrap(Anime4KFilter.upscaleX2(picture, model: model), "\(model) upscale")
            XCTAssertEqual(doubled.extent.size, CGSize(width: 128, height: 96), "\(model) upscale")
            XCTAssertEqual(brightness(doubled), expected, accuracy: 0.08, "\(model) upscale")
        }
    }

    func testPresetsMapToNetworksAndStoredValuesStay() {
        XCTAssertEqual(VideoEnhanceFilter.Strength.presets.compactMap(\.model), [.small, .medium, .large])
        XCTAssertTrue(VideoEnhanceFilter.Strength.sharpeners.allSatisfy { $0.model == nil })
        XCTAssertEqual(VideoEnhanceFilter.Strength.allCases.map(\.rawValue), [0, 1, 2, 3, 4, 5])
    }

    func testQualityMenuRunsFromTheLowestPictureToTheHighest() {
        func quality(_ title: String) -> VideoQuality { VideoQuality(id: title, title: title, peakBitRate: 0) }
        let menu = VideoQuality.menuOrder([.auto, quality("1080p"), quality("360p"), quality("720p")])
        XCTAssertEqual(menu.map(\.title), ["Авто", "360p", "720p", "1080p"])
    }

    func testFrameRateMeterCountsASecondAndDropsPauses() {
        var meter = FrameRateMeter()
        var readings: [FrameRateMeter.Reading] = []
        for frame in 0...24 {
            if let reading = meter.record(at: 10 + Double(frame) / 24, gpuSeconds: 0.02) { readings.append(reading) }
        }
        XCTAssertEqual(readings.count, 1)
        XCTAssertEqual(readings.first?.framesPerSecond ?? 0, 24, accuracy: 0.01)
        XCTAssertEqual(readings.first?.gpuMilliseconds ?? 0, 20, accuracy: 0.01)
        // After a pause the first frame opens a new window instead of reading as slow.
        XCTAssertNil(meter.record(at: 60, gpuSeconds: nil))
        XCTAssertNil(meter.record(at: 60.1, gpuSeconds: nil))
    }
}
