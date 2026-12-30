import CoreGraphics
import Foundation

/// One ranked interpretation of a swipe.
public struct SwipeCandidate: Sendable, Equatable {
    /// The lexicon entry, exactly as it was supplied.
    public let word: String
    /// Log-domain score. Higher is better; only differences are meaningful.
    public let score: Double
    /// Share of belief among the returned candidates, `0...1`. The values of one
    /// ``SwipeDecoder/decode(_:limit:)`` call sum to `1`.
    public let confidence: Double
    /// Mean distance between the gesture and the word's ideal path, in key widths.
    public let locationDistance: Double
    /// Mean distance between the two paths after both are normalised for position
    /// and size, in normalised units (`0` is an identical shape).
    public let shapeDistance: Double
}

/// Turns a finger path into ranked words.
///
/// The decoder implements the classic two-channel template matcher used by
/// shape-writing keyboards (Kristensson & Zhai, *SHARK²*, UIST 2004):
///
/// 1. **Pruning.** Only words that start near where the finger went down and end
///    near where it lifted are considered.
/// 2. **Location channel.** How far the gesture is from the word's ideal
///    key-centre-to-key-centre path, on the keyboard.
/// 3. **Shape channel.** How similar the two paths are once position and size are
///    normalised away, which forgives a swipe that is offset or too small.
/// 4. **Endpoints.** How close the touch-down and lift-off points are to the word's
///    first and last key.
/// 5. **Language prior.** The entry's weight, so the likelier of two similar words wins.
///
/// A decoder is immutable and `Sendable`: build it once, off the main thread if the
/// lexicon is large, and call ``decode(_:limit:)`` from anywhere.
public final class SwipeDecoder: Sendable {
    /// Tunable constants. The defaults suit a phone-sized QWERTY keyboard.
    public struct Configuration: Sendable, Equatable {
        /// Points each path is resampled to before comparison. More points cost
        /// time linearly and help mostly with long words.
        public var sampleCount = 40
        /// A word is considered when its first key lies within this many key widths
        /// of the touch-down point. The nearest key is always considered.
        public var startRadius = 1.25
        /// The same tolerance for the last key and the lift-off point.
        public var endRadius = 1.4
        /// Expected spread of the location distance, in key widths. Lower is stricter.
        public var locationSigma = 0.30
        /// Expected spread of the shape distance, in normalised units. Lower is stricter.
        public var shapeSigma = 0.10
        /// Expected miss at the first and last key, in key widths. Where the finger
        /// lands and lifts is the most deliberate part of a swipe, so it is scored on
        /// its own: this is what lets `hello` beat the far more common `help`.
        public var endpointSigma = 0.55
        /// How much the lexicon weight matters (`0` ignores it entirely).
        public var frequencyExponent = 0.22
        /// Candidates farther than this from the gesture, in key widths, are dropped.
        public var maximumLocationDistance = 1.6
        /// Gestures shorter than this, in key widths, decode to nothing: they are taps.
        public var minimumGestureLength = 0.6

        public init() {}
    }

    public let layout: SwipeKeyboardLayout
    public let configuration: Configuration

    private let compiled: CompiledLexicon
    /// Key centre for each alphabet index, in key widths.
    private let centers: [SIMD2<Float>]

    /// Compiles `lexicon` against `layout`.
    ///
    /// Cost is linear in the size of the lexicon (about 10 ms per 10,000 words on a
    /// current phone); the compiled form uses roughly the UTF-8 size of the word list.
    public convenience init(
        layout: SwipeKeyboardLayout,
        lexicon: SwipeLexicon,
        configuration: Configuration = Configuration()
    ) {
        self.init(
            layout: layout,
            compiled: CompiledLexicon(lexicon: lexicon, keys: Set(layout.keyCenters.keys)),
            configuration: configuration
        )
    }

    private init(layout: SwipeKeyboardLayout, compiled: CompiledLexicon, configuration: Configuration) {
        self.layout = layout
        self.compiled = compiled
        self.configuration = configuration
        let scale = 1 / Float(layout.keyWidth)
        centers = compiled.alphabet.map { character in
            let center = layout.keyCenters[character] ?? .zero
            return SIMD2(Float(center.x), Float(center.y)) * scale
        }
    }

    /// A decoder for the same lexicon on a different layout.
    ///
    /// When the new layout has the same set of keys (rotation, resizing, a different
    /// keyboard height) the compiled lexicon is shared and this is effectively free.
    public func with(layout newLayout: SwipeKeyboardLayout) -> SwipeDecoder {
        if Set(newLayout.keyCenters.keys) == compiled.keys {
            return SwipeDecoder(layout: newLayout, compiled: compiled, configuration: configuration)
        }
        return SwipeDecoder(
            layout: newLayout,
            compiled: compiled.recompiled(keys: Set(newLayout.keyCenters.keys)),
            configuration: configuration
        )
    }

    /// A decoder with different tuning, sharing the compiled lexicon.
    public func with(configuration newConfiguration: Configuration) -> SwipeDecoder {
        SwipeDecoder(layout: layout, compiled: compiled, configuration: newConfiguration)
    }

    /// Number of lexicon entries that can be reached on this layout.
    public var wordCount: Int {
        compiled.words.count
    }

    /// Ranks the lexicon against a finger path.
    ///
    /// - Parameters:
    ///   - path: Touch locations in the layout's coordinate space, in order.
    ///   - limit: Maximum number of candidates to return.
    /// - Returns: Best first. Empty when the path is too short to be a swipe or
    ///   nothing in the lexicon is plausible.
    public func decode(_ path: [CGPoint], limit: Int = 8) -> [SwipeCandidate] {
        guard limit > 0, !compiled.words.isEmpty else { return [] }
        let scale = 1 / Float(layout.keyWidth)
        var points: [SIMD2<Float>] = []
        points.reserveCapacity(path.count)
        for point in path {
            let scaled = SIMD2(Float(point.x), Float(point.y)) * scale
            if let last = points.last, last == scaled {
                continue
            }
            points.append(scaled)
        }
        guard points.count >= 2 else { return [] }
        let gestureLength = Geometry.length(points)
        guard gestureLength >= Float(configuration.minimumGestureLength) else { return [] }

        let sampleCount = max(configuration.sampleCount, 8)
        var gesture = [SIMD2<Float>](repeating: .zero, count: sampleCount)
        Geometry.resample(points, length: gestureLength, into: &gesture)
        var gestureShape = gesture
        Geometry.normalizeShape(&gestureShape)

        let starts = keys(near: points[0], radius: Float(configuration.startRadius))
        let ends = keys(near: points[points.count - 1], radius: Float(configuration.endRadius))

        let maxLength = gestureLength * 1.7 + 2.5
        let minLength = gestureLength * 0.45 - 2.0
        let locationFactor = -0.5 / Float(configuration.locationSigma * configuration.locationSigma)
        let shapeFactor = -0.5 / Float(configuration.shapeSigma * configuration.shapeSigma)
        let endpointFactor = -0.5 / Float(configuration.endpointSigma * configuration.endpointSigma)
        let frequencyFactor = Float(configuration.frequencyExponent)
        let maxLocation = Float(configuration.maximumLocationDistance)
        let inverseCount = 1 / Float(sampleCount)

        var ideal: [SIMD2<Float>] = []
        ideal.reserveCapacity(32)
        var template = [SIMD2<Float>](repeating: .zero, count: sampleCount)
        var scored: [Scored] = []

        for start in starts {
            for end in ends {
                guard let bucket = compiled.buckets[CompiledLexicon.bucketKey(start, end)] else { continue }
                for wordIndex in bucket {
                    let range = compiled.keyRange(of: Int(wordIndex))
                    ideal.removeAll(keepingCapacity: true)
                    for position in range {
                        ideal.append(centers[Int(compiled.keySequence[position])])
                    }
                    let idealLength = Geometry.length(ideal)
                    if idealLength > maxLength || idealLength < minLength {
                        continue
                    }
                    Geometry.resample(ideal, length: idealLength, into: &template)

                    var locationSum: Float = 0
                    for index in 0 ..< sampleCount {
                        locationSum += Geometry.distance(gesture[index], template[index])
                    }
                    let location = locationSum * inverseCount
                    if location > maxLocation {
                        continue
                    }

                    let startMiss = Geometry.distance(gesture[0], template[0])
                    let endMiss = Geometry.distance(gesture[sampleCount - 1], template[sampleCount - 1])

                    Geometry.normalizeShape(&template)
                    var shapeSum: Float = 0
                    for index in 0 ..< sampleCount {
                        shapeSum += Geometry.distance(gestureShape[index], template[index])
                    }
                    let shape = shapeSum * inverseCount

                    let score = locationFactor * location * location
                        + shapeFactor * shape * shape
                        + endpointFactor * (startMiss * startMiss + endMiss * endMiss)
                        + frequencyFactor * compiled.logWeights[Int(wordIndex)]
                    scored.append(Scored(index: wordIndex, score: score, location: location, shape: shape))
                }
            }
        }

        guard !scored.isEmpty else { return [] }
        scored.sort { $0.score > $1.score }
        let top = scored.prefix(limit)
        let best = Double(top[top.startIndex].score)
        let mass = top.reduce(0.0) { $0 + exp(Double($1.score) - best) }
        return top.map { item in
            SwipeCandidate(
                word: compiled.words[Int(item.index)],
                score: Double(item.score),
                confidence: exp(Double(item.score) - best) / mass,
                locationDistance: Double(item.location),
                shapeDistance: Double(item.shape)
            )
        }
    }

    /// The ideal path of `word` on this layout (key centre to key centre), or `nil`
    /// when fewer than two of its characters are on the layout.
    ///
    /// Handy for drawing hints and for generating test gestures.
    public func idealPath(for word: String) -> [CGPoint]? {
        var result: [CGPoint] = []
        var previous: Character?
        for character in word {
            let folded = SwipeKeyboardLayout.fold(character)
            guard folded != previous, let center = layout.keyCenters[folded] else { continue }
            result.append(center)
            previous = folded
        }
        return result.count >= 2 ? result : nil
    }

    private struct Scored {
        let index: Int32
        let score: Float
        let location: Float
        let shape: Float
    }

    private func keys(near point: SIMD2<Float>, radius: Float) -> [UInt8] {
        var result: [UInt8] = []
        var nearest: UInt8 = 0
        var nearestDistance = Float.greatestFiniteMagnitude
        for (index, center) in centers.enumerated() {
            let distance = Geometry.distance(center, point)
            if distance <= radius {
                result.append(UInt8(index))
            }
            if distance < nearestDistance {
                nearestDistance = distance
                nearest = UInt8(index)
            }
        }
        if result.isEmpty, !centers.isEmpty {
            result.append(nearest)
        }
        return result
    }
}

// MARK: - Compiled lexicon

/// The lexicon reduced to key-index sequences, bucketed by first and last key.
struct CompiledLexicon: Sendable {
    let source: SwipeLexicon
    let keys: Set<Character>
    let alphabet: [Character]
    let words: [String]
    let logWeights: [Float]
    /// All key sequences back to back; `offsets[i] ..< offsets[i + 1]` is word `i`.
    let keySequence: [UInt8]
    let offsets: [Int32]
    let buckets: [UInt16: [Int32]]

    init(lexicon: SwipeLexicon, keys: Set<Character>) {
        source = lexicon
        self.keys = keys
        // More than 255 distinct keys cannot be indexed by a byte; keep the layout's
        // first 255 in a stable order. Real keyboards are far below this.
        let alphabet = Array(keys.sorted { String($0) < String($1) }.prefix(255))
        self.alphabet = alphabet
        var indexOf: [Character: UInt8] = [:]
        for (index, character) in alphabet.enumerated() {
            indexOf[character] = UInt8(index)
        }

        let maxWeight = lexicon.entries.reduce(0.0) { max($0, $1.weight) }
        var words: [String] = []
        var logWeights: [Float] = []
        var keySequence: [UInt8] = []
        var offsets: [Int32] = [0]
        var buckets: [UInt16: [Int32]] = [:]
        words.reserveCapacity(lexicon.count)
        logWeights.reserveCapacity(lexicon.count)
        offsets.reserveCapacity(lexicon.count + 1)

        var scratch: [UInt8] = []
        for entry in lexicon.entries {
            scratch.removeAll(keepingCapacity: true)
            for character in entry.word {
                guard let index = indexOf[SwipeKeyboardLayout.fold(character)] else { continue }
                if scratch.last != index {
                    scratch.append(index)
                }
            }
            // A single key cannot be swiped; such words are typed with a tap.
            guard scratch.count >= 2 else { continue }
            let wordIndex = Int32(words.count)
            words.append(entry.word)
            logWeights.append(Float(log(entry.weight / maxWeight)))
            keySequence.append(contentsOf: scratch)
            offsets.append(Int32(keySequence.count))
            buckets[CompiledLexicon.bucketKey(scratch[0], scratch[scratch.count - 1]), default: []]
                .append(wordIndex)
        }
        self.words = words
        self.logWeights = logWeights
        self.keySequence = keySequence
        self.offsets = offsets
        self.buckets = buckets
    }

    func recompiled(keys: Set<Character>) -> CompiledLexicon {
        CompiledLexicon(lexicon: source, keys: keys)
    }

    @inline(__always)
    func keyRange(of word: Int) -> Range<Int> {
        Int(offsets[word]) ..< Int(offsets[word + 1])
    }

    @inline(__always)
    static func bucketKey(_ first: UInt8, _ last: UInt8) -> UInt16 {
        UInt16(first) << 8 | UInt16(last)
    }
}

// MARK: - Geometry

enum Geometry {
    @inline(__always)
    static func distance(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let delta = a - b
        return (delta * delta).sum().squareRoot()
    }

    static func length(_ points: [SIMD2<Float>]) -> Float {
        var total: Float = 0
        for index in 1 ..< max(points.count, 1) {
            total += distance(points[index - 1], points[index])
        }
        return total
    }

    /// Fills `output` with points spaced evenly along the polyline `points`.
    static func resample(_ points: [SIMD2<Float>], length: Float, into output: inout [SIMD2<Float>]) {
        let count = output.count
        guard let first = points.first, let last = points.last, count > 0 else { return }
        guard points.count > 1, length > 0, count > 1 else {
            for index in 0 ..< count {
                output[index] = first
            }
            return
        }
        let step = length / Float(count - 1)
        output[0] = first
        var produced = 1
        var segment = 1
        var segmentStart = first
        var travelled: Float = 0 // distance covered inside the current step
        while produced < count - 1, segment < points.count {
            let segmentEnd = points[segment]
            let segmentLength = distance(segmentStart, segmentEnd)
            if segmentLength > 0, travelled + segmentLength >= step {
                let fraction = (step - travelled) / segmentLength
                let point = segmentStart + (segmentEnd - segmentStart) * fraction
                output[produced] = point
                produced += 1
                segmentStart = point
                travelled = 0
            } else {
                travelled += segmentLength
                segmentStart = segmentEnd
                segment += 1
            }
        }
        while produced < count {
            output[produced] = last
            produced += 1
        }
    }

    /// Moves the centroid to the origin and scales the longer bounding-box side to 1.
    static func normalizeShape(_ points: inout [SIMD2<Float>]) {
        guard let first = points.first else { return }
        var low = first
        var high = first
        var sum = SIMD2<Float>.zero
        for point in points {
            low = pointwiseMin(low, point)
            high = pointwiseMax(high, point)
            sum += point
        }
        let centroid = sum / Float(points.count)
        let side = (high - low).max()
        // A degenerate (near-stationary) path keeps its real size instead of being
        // blown up into noise.
        let scale: Float = side > 0.05 ? 1 / side : 1
        for index in points.indices {
            points[index] = (points[index] - centroid) * scale
        }
    }
}
