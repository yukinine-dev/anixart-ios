import Foundation

/// Counts the processed frames of about one second. Pure bookkeeping: the caller
/// brings the clock and the GPU time.
struct FrameRateMeter {
    struct Reading: Equatable {
        let framesPerSecond: Double
        /// Mean GPU time of one frame; nil when the GPU reported none.
        let gpuMilliseconds: Double?
    }

    private static let window: TimeInterval = 1
    /// A silence this long is a pause or buffering, not a slow frame.
    private static let longestGap: TimeInterval = 0.5

    private var start: TimeInterval?
    private var last: TimeInterval = 0
    private var frames = 0
    private var gpuTotal = 0.0
    private var gpuSamples = 0

    /// Records one finished frame; returns a reading each time a second has passed.
    mutating func record(at time: TimeInterval, gpuSeconds: Double?) -> Reading? {
        guard let begin = start, time >= last, time - last <= Self.longestGap else {
            // The first frame only opens the window.
            self = FrameRateMeter()
            start = time
            last = time
            return nil
        }
        last = time
        frames += 1
        if let gpuSeconds, gpuSeconds.isFinite, gpuSeconds > 0 {
            gpuTotal += gpuSeconds
            gpuSamples += 1
        }
        let elapsed = time - begin
        guard elapsed >= Self.window else { return nil }
        let reading = Reading(framesPerSecond: Double(frames) / elapsed,
                              gpuMilliseconds: gpuSamples > 0 ? gpuTotal / Double(gpuSamples) * 1000 : nil)
        self = FrameRateMeter()
        start = time
        last = time
        return reading
    }
}
