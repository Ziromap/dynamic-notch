import Accelerate

/// Turns audio into five bar heights (0…1), low to high frequencies, like a music app's level meter.
/// Fed from the audio queue; reuses its buffers (only the returned levels are a new array).
public struct SpectrumMeter {
    public static let window = 1024
    /// Band edges in Hz: bass, low mids, mids, presence, air.
    static let edges: [Float] = [40, 150, 400, 1_000, 3_000, 9_000]

    private let fft = vDSP.FFT(log2n: 10, radix: .radix2, ofType: DSPSplitComplex.self)!
    private let hann = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: window, isHalfWindow: false)
    private var samples = [Float](repeating: 0, count: window)
    private var windowed = [Float](repeating: 0, count: window)
    private var filled = 0
    private var real = [Float](repeating: 0, count: window / 2)
    private var imag = [Float](repeating: 0, count: window / 2)
    private var power = [Float](repeating: 0, count: window / 2)
    private var smoothed = [Float](repeating: 0, count: 5)
    private var peaks = [Float](repeating: 0.3, count: 5)
    private var floors = [Float](repeating: 0, count: 5)
    private var primed = false
    public let sampleRate: Float

    public init(sampleRate: Float) { self.sampleRate = sampleRate }

    /// Adds mono samples; returns new levels each time a window fills.
    public mutating func feed(_ input: UnsafeBufferPointer<Float>) -> [Float]? {
        var result: [Float]?
        var index = 0
        while index < input.count {
            let take = min(Self.window - filled, input.count - index)
            for k in 0..<take { samples[filled + k] = input[index + k] }
            filled += take
            index += take
            if filled == Self.window { result = analyse(); filled = 0 }
        }
        return result
    }

    private mutating func analyse() -> [Float] {
        vDSP.multiply(samples, hann, result: &windowed)
        real.withUnsafeMutableBufferPointer { re in
            imag.withUnsafeMutableBufferPointer { im in
                var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                windowed.withUnsafeBufferPointer { w in
                    w.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: Self.window / 2) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(Self.window / 2))
                    }
                }
                fft.forward(input: split, output: &split)
                vDSP.squareMagnitudes(split, result: &power)
            }
        }
        let binHz = sampleRate / Float(Self.window)
        var levels = [Float](repeating: 0, count: 5)
        for band in 0..<5 {
            let lo = max(1, Int(Self.edges[band] / binHz)), hi = max(lo + 1, min(power.count, Int(Self.edges[band + 1] / binHz)))
            let mean = vDSP.mean(power[lo..<hi])
            levels[band] = Self.normalise(mean)
        }
        for i in 0..<5 {
            // Each bar against its own recent loudest and quietest (a few seconds): bass no longer pins
            // every bar, and the hi-hats get the whole height to move in.
            if !primed { peaks[i] = levels[i] + 0.15; floors[i] = levels[i] } // starts from the song, not from zero
            peaks[i] = max(levels[i], peaks[i] - 0.0015)
            floors[i] = min(levels[i], floors[i] + 0.0015)
            let range = max(0.18, peaks[i] - floors[i]) // a steady pad mustn't make the bar twitch
            let level = min(1, max(0, (levels[i] - floors[i]) / range))
            // Rises quickly but not instantly, falls slowly: follows the beat without twitching.
            let ease: Float = level > smoothed[i] ? 0.4 : 0.1
            smoothed[i] += (level - smoothed[i]) * ease
        }
        if levels.contains(where: { $0 > 0 }) { primed = true }
        return smoothed
    }

    /// Power to 0…1 on a decibel scale: about 60 dB of range above near-silence.
    static func normalise(_ power: Float) -> Float {
        guard power > 0 else { return 0 }
        let db = 10 * log10(power)
        return min(1, max(0, (db - 10) / 60))
    }
}
