#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Freeverb
    import Testing

    extension Allocations {
        nonisolated(unsafe) static let mono: Signal<Double> = try! Signal(rate: try! Rate(48_000), channels: 1, count: 4_800) { tick, _ in
            tick == 0 ? 1 : 0
        }

        nonisolated(unsafe) static let stereo: Signal<Double> = try! Signal(rate: try! Rate(48_000), channels: 2, count: 4_800) { tick, _ in
            tick == 0 ? 1 : 0
        }

        @Test
        func `Freeverb.reverberation(of:) makes at most six allocations`() {
            Self.record("Freeverb.reverberation(of:)", expected: 6) {
                Benchmark.consume(try? Freeverb().reverberation(of: Self.mono))
            }
        }

        @Test
        func `Freeverb.roomed(_:share:) makes at most twelve allocations`() {
            Self.record("Freeverb.roomed(_:share:)", expected: 12) {
                Benchmark.consume(try? Freeverb().roomed(Self.stereo, share: 0.5))
            }
        }
    }
#endif
