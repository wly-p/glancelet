import Testing
@testable import GlanceletCore

@Suite struct FontTests {
    @Test func chineseLandsOnThePixelGrid() throws {
        #expect(Fonts.small(for: "重構") == (try #require(Fonts.pixel)))
        #expect(Fonts.small(for: "glancelet") != Fonts.pixel)
        // The top bar of 正 is one unbroken row, one pixel thick.
        var c = Canvas()
        c.text("正", x: 0, baseline: 20, font: Fonts.small(for: "正"))
        let rows = (0..<64).map { y in (0..<128).filter { c.frame[$0, y] }.count }
        let top = try #require(rows.firstIndex { $0 > 0 })
        #expect(rows[top] >= 9 && rows[top + 1] <= 3)
    }
}
