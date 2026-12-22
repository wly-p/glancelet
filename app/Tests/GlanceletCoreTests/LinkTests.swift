import Foundation
import Testing
@testable import GlanceletCore

private func eventually(_ timeout: Double = 3, _ condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end { if condition() { return true }; Thread.sleep(forTimeInterval: 0.005) }
    return condition()
}

private func pattern(_ seed: Int) -> Frame {
    var f = Frame()
    for y in 0..<64 { for x in 0..<128 where (x * 7 + y * 13 + seed) % 5 == 0 { f[x, y] = true } }
    return f
}

/// A desk where boards can be swapped while the link runs.
private final class Bench: @unchecked Sendable {
    private let lock = NSLock()
    private var boards: [String: FakeNano]
    private var _opened = 0
    private var _error: LinkError?
    var link: DeviceLink!

    init(_ boards: [String: FakeNano], bootTimeout: Double = 0.2) {
        self.boards = boards
        link = DeviceLink(findPorts: { [unowned self] in lock.withLock { self.boards.keys.sorted() } },
                          openPort: { [unowned self] path in
                              try lock.withLock {
                                  _opened += 1
                                  if let e = _error { throw e }
                                  guard let b = self.boards[path] else { throw LinkError.disconnected("gone") }
                                  return b
                              }
                          }, bootTimeout: bootTimeout, retryDelay: 0.05, heartbeat: 0.1)
    }
    var opened: Int { lock.withLock { _opened } }
    func set(_ new: [String: FakeNano]) { lock.withLock { boards = new } }
    func fail(_ e: LinkError?) { lock.withLock { _error = e } }
    var connected: Bool { if case .connected = link.status { true } else { false } }
}

@Suite struct WireTests {
    @Test func matchesPythonReference() {
        let hex = { (p: [UInt8]) in p.map { String(format: "%02x", $0) }.joined() }
        #expect(hex(Wire.packet("D", 2, 5, 1, Array(0..<8))) == "a55a44020501000102030405060706")
        #expect(hex(Wire.packet("F", 7)) == "a55a46070000f9")
    }

    @Test func sendsOnlyChangedTiles() {
        var f = Frame()
        f[17, 9] = true
        f[40, 9] = true
        #expect(Wire.runs(from: Frame(), to: f, unknown: []) == [.init(page: 1, first: 2, count: 4)])
        #expect(Wire.runs(from: f, to: f, unknown: []).isEmpty)
        #expect(Wire.runs(from: f, to: f, unknown: [3]) == [.init(page: 3, first: 0, count: 16)])
    }

    @Test func readsDeviceInfo() {
        let info = DeviceInfo(boot: "\u{0}x" + FakeNano.boot)
        #expect(info.firmware == 1 && info.width == 128 && info.height == 64)
        #expect(info.capabilities == ["power", "contrast"] && info.displayFound)
        #expect(DeviceInfo(boot: "BUS sda=1 scl=1 oled=FAIL\nREADY\n").displayFound == false)
    }
}

@Suite(.serialized) struct LinkTests {
    @Test func showsFramesAndSurvivesCorruption() {
        let nano = FakeNano(), bench = Bench(["a": nano])
        bench.link.start()
        bench.link.show(pattern(1))
        #expect(eventually { nano.screen == pattern(1) })
        nano.corruptNext(3)
        bench.link.show(pattern(2))
        #expect(eventually { nano.screen == pattern(2) })
        #expect(bench.link.stats.resends > 0)
        #expect(!nano.overrun)
        bench.link.stop()
        #expect(nano.closed)
    }

    @Test func staticFrameSendsNoData() {
        let nano = FakeNano(), bench = Bench(["a": nano])
        bench.link.start()
        bench.link.show(pattern(1))
        #expect(eventually { nano.screen == pattern(1) })
        let before = nano.dataPackets
        Thread.sleep(forTimeInterval: 0.5)
        #expect(nano.dataPackets == before)
        #expect(bench.connected)
        bench.link.stop()
    }

    @Test func recoversAfterReplug() {
        let first = FakeNano(), second = FakeNano(), bench = Bench(["a": first])
        bench.link.start()
        bench.link.show(pattern(1))
        #expect(eventually { first.screen == pattern(1) })
        first.unplug()
        bench.set([:])
        #expect(eventually { bench.link.status == .searching })
        bench.set(["a": second])
        #expect(eventually { second.screen == pattern(1) })
        bench.link.stop()
    }

    @Test func redrawsWhenTheBoardRestarts() {
        let nano = FakeNano(), bench = Bench(["a": nano])
        bench.link.start()
        bench.link.show(pattern(1))
        #expect(eventually { nano.screen == pattern(1) })
        nano.restart()
        #expect(eventually { nano.screen == pattern(1) })
        bench.link.stop()
    }

    @Test func powerOffAndQuit() {
        let nano = FakeNano(), bench = Bench(["a": nano])
        bench.link.start()
        bench.link.show(pattern(1))
        #expect(eventually { nano.screen == pattern(1) })
        bench.link.setPowered(false, wait: 1)
        #expect(!nano.powered)
        bench.link.stop()  // must leave the display on for the idle animation
        #expect(nano.powered && nano.closed)
    }

    @Test func oldFirmwareGoesBlankInsteadOfOff() {
        let nano = FakeNano(boot: "BUS sda=1 scl=1 oled=OK\nREADY\n"), bench = Bench(["a": nano])
        bench.link.start()
        bench.link.show(pattern(1))
        #expect(eventually { nano.screen == pattern(1) })
        bench.link.setPowered(false, wait: 1)
        #expect(nano.screen == Frame())
        bench.link.stop()
    }

    @Test func releasesPortWhenDisabled() {
        let nano = FakeNano(), bench = Bench(["a": nano])
        bench.link.start()
        #expect(eventually { bench.connected })
        bench.link.setEnabled(false)
        #expect(eventually { nano.closed && bench.link.status == .off })
        bench.link.stop()
    }

    @Test func leavesOtherBoardsAlone() {
        let bench = Bench(["a": FakeNano(boot: "hello")], bootTimeout: 0.05)
        bench.link.start()
        #expect(eventually { bench.opened == 2 })
        Thread.sleep(forTimeInterval: 0.4)
        #expect(bench.opened == 2)
        #expect(bench.link.status == .failed(.noReply))
        bench.link.stop()
    }

    @Test func asksWhenSeveralPortsExist() {
        let b = FakeNano(), bench = Bench(["a": FakeNano(), "b": b])
        bench.link.start()
        #expect(eventually { bench.link.status == .choosePort(["a", "b"]) })
        #expect(bench.opened == 0)
        bench.link.usePort("b")
        bench.link.show(pattern(3))
        #expect(eventually { b.screen == pattern(3) })
        bench.link.stop()
    }

    @Test func reportsStuckPortThenRecovers() {
        let nano = FakeNano(), bench = Bench(["a": nano])
        bench.fail(.stuck)
        bench.link.start()
        #expect(eventually { bench.link.status == .failed(.stuck) })
        bench.fail(nil)
        #expect(eventually { bench.connected })
        bench.link.stop()
    }
}
