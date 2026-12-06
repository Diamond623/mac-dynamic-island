import Foundation

/// Splits the audio into six bands with a cascade of low-pass filters. Each
/// band keeps its own envelope so a kick and a hi-hat move different bars.
struct RhythmBands {
    static let count = 6
    static let cutoffs: [Float] = [130, 350, 900, 2_200, 5_500]
    private let coefficients: [Float]
    private var filtered = Array(repeating: Float.zero, count: cutoffs.count)
    private var squares = Array(repeating: Float.zero, count: count)
    private var samples = 0

    init(sampleRate: Double) {
        coefficients = Self.cutoffs.map { 1 - exp(-2 * Float.pi * $0 / Float(sampleRate)) }
    }

    mutating func append(_ sample: Float) {
        guard sample.isFinite else { return }
        var upper = sample
        for index in filtered.indices {
            let low = filtered[index] + coefficients[index] * (upper - filtered[index])
            filtered[index] = low
            upper -= low
            squares[index] += low * low
        }
        squares[Self.count - 1] += upper * upper
        samples += 1
    }

    mutating func read() -> [Float] {
        guard samples > 0 else { return squares }
        let count = Float(samples)
        let rms = squares.map { sqrt($0 / count) }
        for index in squares.indices { squares[index] = 0 }
        samples = 0
        return rms
    }
}

struct RhythmEnvelope {
    private(set) var levels = Array(repeating: 0.0, count: RhythmBands.count)
    private var reference = Array(repeating: 0.015, count: RhythmBands.count)

    mutating func update(_ energy: [Float]) {
        for index in levels.indices {
            let value = Double(energy[index])
            reference[index] += 0.035 * (max(0.003, value) - reference[index])
            let ratio = value / reference[index]
            let target = value < 0.0015 ? 0 : min(1, max(0, (ratio - 0.32) * 0.52))
            let smoothing = target > levels[index] ? 0.82 : 0.29
            levels[index] += smoothing * (target - levels[index])
        }
    }
}
