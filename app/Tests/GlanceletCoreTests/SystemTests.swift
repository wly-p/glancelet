import Foundation
import Testing
@testable import GlanceletCore

@Suite struct SystemTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func everyLookHandlesEveryValue() {
        for look in SystemLook.allCases {
            #expect(look.draw(SystemStats(), now: start).litPixels > 0)
            for value in [0.0, 0.005, 0.5, 0.996, 1] {
                for count in [1, 2, 64] {
                    var stats = SystemStats()
                    for m in Metric.allCases { stats.history[m] = Array(repeating: value, count: count) }
                    #expect(look.draw(stats, now: start).litPixels > 0)
                }
            }
        }
    }

    @Test func missingGPUIsNotShownAsZero() {
        var stats = SystemStats()
        stats.history = [.cpu: [0.5], .ram: [0.5]]
        var zero = stats
        zero.history[.gpu] = [0]
        for look in SystemLook.allCases {
            #expect(look.draw(stats, metrics: [.gpu], now: start) != look.draw(zero, metrics: [.gpu], now: start))
        }
    }

    @Test func singleMetricLooksTakeTurns() {
        var stats = SystemStats()
        stats.history = [.cpu: [0.1, 0.1], .gpu: [0.5, 0.5], .ram: [0.9, 0.9]]
        let draw = { (metrics: [Metric], t: Double) in SystemLook.graph.draw(stats, metrics: metrics, now: Date(timeIntervalSinceReferenceDate: t)) }
        #expect(draw([.cpu, .ram], 0) != draw([.cpu, .ram], 8))
        #expect(draw([.cpu, .ram], 0) == draw([.cpu, .ram], 16))
        #expect(draw([.gpu], 0) == draw([.gpu], 8))
    }

    @Test func samplerReadsThisMac() {
        let sampler = SystemSampler()
        // CPU use needs two readings, and macOS updates its counters only now and then.
        let end = Date().addingTimeInterval(5)
        repeat { sampler.sample(); Thread.sleep(forTimeInterval: 0.1) } while sampler.stats[.cpu] == nil && Date() < end
        for m in [Metric.cpu, .ram] { #expect((0...1).contains(sampler.stats[m] ?? -1)) }
    }
}
