import Freeverb
import Numeric
import Testing

@Suite
struct `Freeverb Tests` {
    static func impulse(seconds: Double = 2) throws -> Signal<Double> {
        try Signal(rate: try Rate(Integer(48_000)), channels: 1, count: Cardinal(UInt(seconds * 48_000))) { tick, _ in
            tick == 0 ? 1 : 0
        }
    }

    @Test
    func `An impulse is silent until the shortest comb's delay, then rings and dies away`() throws {
        let wet = try Freeverb().reverberation(of: try Self.impulse())
        #expect(wet.channels == 2)
        #expect(wet.count == 96_000)
        let left = try wet.channel(0)
        let first = Freeverb.combs.min()! * 48_000 / 44_100 - Freeverb.passes.reduce(0, +)
        #expect(left.prefix(Swift.max(first, 0)).allSatisfy { $0 == 0 })
        let early = left[4_800..<14_400].map { $0 * $0 }.reduce(0, +)
        let late = left[86_400..<96_000].map { $0 * $0 }.reduce(0, +)
        #expect(early > 0)
        #expect(late < early / 100)
    }

    @Test
    func `The right side differs from the left by its spread, and silence stays silent`() throws {
        let wet = try Freeverb().reverberation(of: try Self.impulse(seconds: 0.5))
        #expect(try wet.channel(0) != wet.channel(1))
        let same = try Freeverb(spread: 0).reverberation(of: try Self.impulse(seconds: 0.5))
        #expect(try same.channel(0) == same.channel(1))
        let silence = try Signal<Double>.silence(rate: try Rate(Integer(48_000)), channels: 2, count: 4_800)
        #expect(try Freeverb().reverberation(of: silence).samples.allSatisfy { $0 == 0 })
    }

    @Test
    func `The first echoes come at the delays of the combs, and the last pass answers the first of them`() throws {
        let rate = try Rate(Integer(44_100))
        let impulse = try Signal<Double>(rate: rate, channels: 1, count: 1_356) { tick, _ in tick == 0 ? 1 : 0 }
        let left = try Freeverb().reverberation(of: impulse).channel(0)
        let echoes = left.enumerated().filter { $0.element != 0 }
        #expect(echoes.map(\.offset) == [1_116, 1_188, 1_277, 1_341])
        #expect(echoes.map(\.element) == [0.015, 0.015, 0.015, -0.015])
    }

    @Test(arguments: [Cardinal(UInt(Int.max)), .max])
    func `A spread longer than the sound leaves the right side silent`(spread: Cardinal) throws {
        let impulse = try Self.impulse(seconds: 0.1)
        let wet = try Freeverb(spread: spread).reverberation(of: impulse)
        #expect(try wet.channel(1).count == 4_800)
        #expect(try wet.channel(1).allSatisfy { $0 == 0 })
        #expect(try wet.channel(0) == Freeverb().reverberation(of: impulse).channel(0))
    }

    @Test
    func `A sound shorter than every delay has no echo, at any rate`() throws {
        let rate = try Rate(Integer(Int.max) * Integer(Int.max))
        let impulse = try Signal<Double>(rate: rate, channels: 1, count: 4_800) { tick, _ in tick == 0 ? 1 : 0 }
        let wet = try Freeverb().reverberation(of: impulse)
        #expect(wet.count == 4_800)
        #expect(wet.samples.allSatisfy { $0 == 0 })
    }

    @Test
    func `A larger room rings longer`() throws {
        func tail(_ room: Double) throws -> Double {
            let left = try Freeverb(room: room).reverberation(of: try Self.impulse()).channel(0)
            return left[72_000..<96_000].map { $0 * $0 }.reduce(0, +)
        }
        #expect(try tail(0.9) > 10 * tail(0.3))
    }

    @Test
    func `A sound roomed has its room's left side at the share of its middle's level added, and needs two channels`() throws {
        let rate = try Rate(Integer(48_000))
        let dry = try Signal<Double>(rate: rate, channels: 2, count: 24_000) { tick, channel in
            Int(bitPattern: tick) % 4_800 == 0 ? (channel == 0 ? 1 : 0.5) : 0
        }
        let roomed = try Freeverb().roomed(dry, share: 0.25)
        let wet = try roomed.zip(dry) { $0 - $1 }
        let middle = try Signal(rate: rate, channels: [zip(dry.channel(0), dry.channel(1)).map { ($0 + $1) / 2 }])
        let left = try Signal(rate: rate, channels: [wet.channel(0)])
        #expect(roomed.channels == 2 && roomed.count == 24_000)
        #expect(Swift.abs(left.rootMeanSquare - 0.25 * middle.rootMeanSquare) < 1e-6)
        #expect(throws: Signal<Double>.Error.channels) { try Freeverb().roomed(middle, share: 0.25) }
    }
}
