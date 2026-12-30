import CoreGraphics
import Foundation
@testable import SwipeTypeKit

/// Deterministic pseudo-random numbers so accuracy tests are reproducible.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func gaussian() -> Double {
        let u1 = Double.random(in: Double.leastNonzeroMagnitude ... 1, using: &self)
        let u2 = Double.random(in: 0 ... 1, using: &self)
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }
}

enum SyntheticSwipe {
    /// A human-ish swipe for `word`: every key is missed by a random offset, corners
    /// are cut (Chaikin smoothing), and the result is sampled like touch events.
    static func make(
        _ word: String,
        on decoder: SwipeDecoder,
        keyNoise: Double,
        rng: inout SplitMix64
    ) -> [CGPoint]? {
        guard let ideal = decoder.idealPath(for: word) else { return nil }
        let keyWidth = Double(decoder.layout.keyWidth)
        var points = ideal.map { point in
            CGPoint(
                x: Double(point.x) + rng.gaussian() * keyNoise * keyWidth,
                y: Double(point.y) + rng.gaussian() * keyNoise * keyWidth
            )
        }
        for _ in 0 ..< 2 where points.count > 2 {
            var smoothed = [points[0]]
            for index in 0 ..< points.count - 1 {
                let a = points[index]
                let b = points[index + 1]
                smoothed.append(CGPoint(x: 0.75 * a.x + 0.25 * b.x, y: 0.75 * a.y + 0.25 * b.y))
                smoothed.append(CGPoint(x: 0.25 * a.x + 0.75 * b.x, y: 0.25 * a.y + 0.75 * b.y))
            }
            smoothed.append(points[points.count - 1])
            points = smoothed
        }
        // Densify to roughly one event every fifth of a key.
        var dense: [CGPoint] = [points[0]]
        for index in 1 ..< points.count {
            let a = points[index - 1]
            let b = points[index]
            let steps = max(1, Int((hypot(b.x - a.x, b.y - a.y) / (keyWidth * 0.2)).rounded(.up)))
            for step in 1 ... steps {
                let t = CGFloat(step) / CGFloat(steps)
                dense.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        return dense
    }
}
