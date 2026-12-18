import Foundation
import Testing
@testable import IslaCore

/// A tone after a moment of quiet noise: each bar reads against its own recent level, so the band the
/// tone lands in is the one that jumps.
private func levels(for hz: Float, amplitude: Float = 0.5) -> [Float] {
    var meter = SpectrumMeter(sampleRate: 48_000)
    var seed: UInt32 = 1
    let noise = (0..<SpectrumMeter.window * 3).map { _ -> Float in
        seed = seed &* 1_664_525 &+ 1_013_904_223
        return amplitude == 0 ? 0 : Float(seed >> 8) / Float(1 << 24) * 0.2 - 0.1
    }
    _ = noise.withUnsafeBufferPointer { meter.feed($0) }
    let tone = (0..<SpectrumMeter.window).map { amplitude * sin(2 * .pi * hz * Float($0) / 48_000) }
    return tone.withUnsafeBufferPointer { meter.feed($0) } ?? []
}

@Test func toneLightsItsOwnBand() {
    let bass = levels(for: 90), mids = levels(for: 700), air = levels(for: 5_000)
    #expect(bass.count == 5)
    #expect(bass.firstIndex(of: bass.max()!) == 0)
    #expect(mids.firstIndex(of: mids.max()!) == 2)
    #expect(air.firstIndex(of: air.max()!) == 4)
}

@Test func silenceIsFlat() {
    #expect(levels(for: 440, amplitude: 0) == [0, 0, 0, 0, 0])
}
