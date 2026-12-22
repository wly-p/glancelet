import Foundation
import Testing
@testable import GlanceletCore

@Suite struct ClockTests {
    private func date(_ h: Int, _ m: Int, _ s: Int = 30) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: h, minute: m, second: s))!
    }

    private func litNearEdge(_ f: Frame) -> Bool { (0..<64).contains { f[0, $0] || f[127, $0] } }

    @Test func everyMinuteIsDistinctAndFits() {
        for look in [ClockLook.numbers, .flip, .eyes] {  // the sky's hills reach the edges on purpose
            var previous = Frame()
            for m in 0..<(24 * 60) where m % 7 == 0 {
                let f = look.draw(date(m / 60, m % 60))
                #expect(f != previous)
                previous = f
            }
            if look != .numbers { #expect(!litNearEdge(look.draw(date(20, 48)))) }
        }
    }

    @Test func pictureDriftsToSpareTheDisplay() {
        let now = Date(timeIntervalSinceReferenceDate: 720 * 1_000_000 + 30)
        var frame = Frame()
        frame[5, 5] = true
        #expect(frame.shifted(1)[6, 5] && frame.shifted(-1)[4, 5])
        #expect(ClockLook.sky.draw(now) != ClockLook.sky.draw(now.addingTimeInterval(180)))
    }

    @Test func flipAnimatesOnlyWhenTheMinuteChanges() {
        let turn = date(10, 59, 0)
        #expect(ClockLook.flip.draw(turn.addingTimeInterval(0.2)) != ClockLook.flip.draw(turn.addingTimeInterval(5)))
        #expect(ClockLook.flip.draw(turn.addingTimeInterval(1)) == ClockLook.flip.draw(turn.addingTimeInterval(5)))
        #expect(ClockLook.flip.interval(at: turn.addingTimeInterval(0.1)) < 0.1)
        // Wakes just after the next minute starts.
        #expect(abs(ClockLook.flip.interval(at: turn.addingTimeInterval(59.9)) - 0.11) < 0.001)
    }
}
