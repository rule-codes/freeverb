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
