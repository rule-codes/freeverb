public struct Freeverb: Sendable, Hashable {
    public var room: Double
    public var damping: Double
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

    @inlinable
    public func reverberation<Sample: BinaryFloatingPoint>(of signal: Signal<Sample>) throws(Signal<Sample>.Error) -> Signal<Sample> {
        let input = Self.sums(of: signal)
        let rate = signal.rate.frequency.approximation(as: Double.self)
        let left = wet(input, offset: 0, rate: rate)
        let right = wet(input, offset: Double(Int(clamping: spread)), rate: rate)
        return try Signal(rate: signal.rate, channels: [left, right])
    }

    @inlinable
    static func sums<Sample: BinaryFloatingPoint>(of signal: Signal<Sample>) -> [Sample] {
        let samples = signal.samples
        let wide = Swift.max(1, Int(clamping: signal.channels))
        let last = wide - 1
        var sums: [Sample] = []
        sums.reserveCapacity(samples.count / wide)
        var sum: Sample = 0
        var channel = 0
        for sample in samples {
            sum += sample
            if channel < last {
                channel += 1
            } else {
                sums.append(sum)
                sum = 0
                channel = 0
            }
        }
        return sums
    }

    @inlinable
    static func delay(_ ticks: Int, offset: Double, rate: Double, within count: Int) -> Int {
        let delay = Int(exactly: ((Double(ticks) + offset) * rate / 44_100).rounded(.down)) ?? count
        return Swift.max(1, Swift.min(delay, count))
    }

    @inlinable
    static func silence<Sample: BinaryFloatingPoint>(_ line: inout [Sample], for delay: Int) {
        line.removeAll(keepingCapacity: true)
        line.append(contentsOf: repeatElement(0, count: delay))
    }

    @inlinable
    func wet<Sample: BinaryFloatingPoint>(_ input: [Sample], offset: Double, rate: Double) -> [Sample] {
        let feedback = Sample(0.7 + 0.28 * room)
        let damp = Sample(0.4 * damping)
        let bright = 1 - damp
        let gain = Sample(Self.gain)
        let reflection = Sample(Self.reflection)
        func length(_ ticks: Int) -> Int { Self.delay(ticks, offset: offset, rate: rate, within: input.count) }
        var output = [Sample](repeating: 0, count: input.count)
        var line: [Sample] = []
        line.reserveCapacity(Swift.max(Self.combs.reduce(1) { Swift.max($0, length($1)) }, Self.passes.reduce(1) { Swift.max($0, length($1)) }))
        for comb in Self.combs {
            Self.silence(&line, for: length(comb))
            var store: Sample = 0
            var index = 0
            while index < input.count {
                for place in line.indices where index < input.count {
                    let out = line[place]
                    store = out * bright + store * damp
                    line[place] = input[index] * gain + store * feedback
                    output[index] += out
                    index += 1
                }
            }
        }
        for pass in Self.passes {
            Self.silence(&line, for: length(pass))
            var index = 0
            while index < output.count {
                for place in line.indices where index < output.count {
                    let buffered = line[place]
                    let out = buffered - output[index]
                    line[place] = output[index] + buffered * reflection
                    output[index] = out
                    index += 1
                }
            }
        }
        return output
    }
}

extension Freeverb {
    @inlinable
    public func roomed<Sample: BinaryFloatingPoint>(
        _ signal: Signal<Sample>,
        share: Signal<Sample>.Gain
    ) throws(Signal<Sample>.Error) -> Signal<Sample> {
        guard signal.channels == 2 else { throw .channels }
        var halves = Self.sums(of: signal)
        for index in halves.indices { halves[index] /= 2 }
        let middle = try Signal(rate: signal.rate, channels: [halves])
        let wet = try reverberation(of: middle)
        let left = try Signal(rate: signal.rate, channels: [wet.channel(0)])
        return try signal.mixed(with: wet.scaled(by: share.value * middle.rootMeanSquare / Swift.max(left.rootMeanSquare, 1e-9)))
    }
}
