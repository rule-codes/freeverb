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
        let wide = Int(bitPattern: signal.channels)
        let samples = signal.samples
        let long = samples.count / wide
        let input = stride(from: 0, to: long * wide, by: wide).map { samples[$0..<$0 + wide].reduce(0, +) }
        let rate = signal.rate.frequency.approximation(as: Double.self)
        let left = wet(input, offset: 0, rate: rate)
        let right = wet(input, offset: Int(bitPattern: spread), rate: rate)
        return try Signal(rate: signal.rate, channels: [left, right])
    }

    @inlinable
    func wet<Sample: BinaryFloatingPoint>(_ input: [Sample], offset: Int, rate: Double) -> [Sample] {
        let feedback = Sample(0.7 + 0.28 * room)
        let damp = Sample(0.4 * damping)
        let gain = Sample(Self.gain)
        let reflection = Sample(Self.reflection)
        func length(_ ticks: Int) -> Int { Swift.max(1, Int(Double(ticks + offset) * rate / 44_100)) }
        var output = [Sample](repeating: 0, count: input.count)
        var line: [Sample] = []
        line.reserveCapacity(Swift.max(Self.combs.reduce(1) { Swift.max($0, length($1)) }, Self.passes.reduce(1) { Swift.max($0, length($1)) }))
        for comb in Self.combs {
            line.removeAll(keepingCapacity: true)
            line.append(contentsOf: repeatElement(0, count: length(comb)))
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
            line.removeAll(keepingCapacity: true)
            line.append(contentsOf: repeatElement(0, count: length(pass)))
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
    @inlinable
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
