/// Jezar's Freeverb: the channels of a signal summed and scaled by 0.015, sent through eight damped comb filters
/// in parallel and then four all-pass filters in series, once for the left and once for the right, the right's
/// delays `spread` ticks longer. Delays are Freeverb's own at 44.1 kHz, scaled to the signal's rate.
public struct Freeverb: Sendable, Hashable {
    /// How long the room rings, 0 to 1: each comb feeds back 0.7 + 0.28 × room.
    public var room: Double
    /// How much the high frequencies die away, 0 to 1: each comb's feedback is low-passed by 0.4 × damping.
    public var damping: Double
    /// How many ticks at 44.1 kHz the right side's delays are longer than the left's.
    public var spread: Cardinal

    public init(room: Double = 0.5, damping: Double = 0.5, spread: Cardinal = 23) {
        self.room = room
        self.damping = damping
        self.spread = spread
    }
}

extension Freeverb {
    public static let combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
    public static let passes = [556, 441, 341, 225]
    public static let gain = 0.015
    public static let reflection = 0.5

    /// The reverberation of `signal` alone, without the signal itself: two channels, left and right, as long as
    /// the signal.
    public func reverberation<Sample: BinaryFloatingPoint>(of signal: Signal<Sample>) throws(Signal<Sample>.Error) -> Signal<Sample> {
        let wide = Int(bitPattern: signal.channels)
        let samples = signal.samples
        let long = samples.count / wide
        let input = stride(from: 0, to: long * wide, by: wide).map { samples[$0..<$0 + wide].reduce(0, +) }
        let rate = signal.rate.frequency.approximation(as: Double.self)
        let left = wet(input, offset: 0, rate: rate)
        let right = wet(input, offset: Int(bitPattern: spread), rate: rate)
        return try Signal(rate: signal.rate, channels: [left, right])
    }

    func wet<Sample: BinaryFloatingPoint>(_ input: [Sample], offset: Int, rate: Double) -> [Sample] {
        let feedback = Sample(0.7 + 0.28 * room)
        let damp = Sample(0.4 * damping)
        let gain = Sample(Self.gain)
        let reflection = Sample(Self.reflection)
        func length(_ ticks: Int) -> Int { Swift.max(1, Int(Double(ticks + offset) * rate / 44_100)) }
        var output = [Sample](repeating: 0, count: input.count)
        for comb in Self.combs {
            var line = [Sample](repeating: 0, count: length(comb))
            var place = 0
            var store: Sample = 0
            for index in input.indices {
                let out = line[place]
                store = out * (1 - damp) + store * damp
                line[place] = input[index] * gain + store * feedback
                place = (place + 1) % line.count
                output[index] += out
            }
        }
        for pass in Self.passes {
            var line = [Sample](repeating: 0, count: length(pass))
            var place = 0
            for index in output.indices {
                let buffered = line[place]
                let out = buffered - output[index]
                line[place] = output[index] + buffered * reflection
                place = (place + 1) % line.count
                output[index] = out
            }
        }
        return output
    }
}

extension Freeverb {
    public func roomed<Sample: BinaryFloatingPoint>(
        _ signal: Signal<Sample>,
        share: Signal<Sample>.Gain
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        guard signal.channels == 2 else { throw .channels }
        let samples = signal.samples
        let middle = try Signal(rate: signal.rate, channels: [stride(from: 0, to: samples.count, by: 2).map { (samples[$0] + samples[$0 + 1]) / 2 }])
        let wet = try reverberation(of: middle)
        let left = try Signal(rate: signal.rate, channels: [wet.channel(0)])
        return try signal.mixed(with: wet.scaled(by: share.value * middle.rootMeanSquare / Swift.max(left.rootMeanSquare, 1e-9)))
    }
}
