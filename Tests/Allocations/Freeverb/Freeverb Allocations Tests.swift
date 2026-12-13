#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Freeverb
    import Testing

    extension Allocations {
        static func impulse(channels: Cardinal) -> Signal<Double> {
            let rate: Rate
            do throws(Rate.Error) {
                rate = try Rate(48_000)
            } catch {
                preconditionFailure("\(error)")
            }
            do throws(Signal<Double>.Error) {
                return try Signal(rate: rate, channels: channels, count: 4_800) { tick, _ in
                    tick == 0 ? 1 : 0
                }
            } catch {
                preconditionFailure("\(error)")
            }
        }

        // SAFETY: made once and never mutated; the suite runs serialized.
        nonisolated(unsafe) static let mono: Signal<Double> = Self.impulse(channels: 1)

        // SAFETY: made once and never mutated; the suite runs serialized.
        nonisolated(unsafe) static let stereo: Signal<Double> = Self.impulse(channels: 2)

        @Test
        func `Freeverb.reverberation(of:) makes at most six allocations`() {
            Self.record("Freeverb.reverberation(of:)", expected: 6) {
                do throws(Signal<Double>.Error) {
                    Benchmark.consume(try Freeverb().reverberation(of: Self.mono))
                } catch {}
            }
        }

        @Test
        func `Freeverb.roomed(_:share:) makes at most twelve allocations`() {
            Self.record("Freeverb.roomed(_:share:)", expected: 12) {
                do throws(Signal<Double>.Error) {
                    Benchmark.consume(try Freeverb().roomed(Self.stereo, share: 0.5))
                } catch {}
            }
        }
    }
#endif
