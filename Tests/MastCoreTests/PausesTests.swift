import XCTest
@testable import MastCore

final class PausesTests: XCTestCase {
    var c: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    func at(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 3, year: Int = 2026) -> Date {
        c.date(from: DateComponents(year: year, month: month, day: d, hour: h, minute: m))!
    }

    func testThreeADayAndNewOnesAtFour() {
        var p = Pauses()
        for h in [10, 12, 14] { XCTAssertNil(p.start(at: at(1, h), calendar: c)) }
        XCTAssertNotNil(p.start(at: at(1, 16), calendar: c))
        XCTAssertNotNil(p.start(at: at(2, 3, 59), calendar: c))
        XCTAssertNil(p.start(at: at(2, 4), calendar: c))
        XCTAssertEqual(p.left, 2)
    }

    func testCannotBeMadeLongerButCanEndEarly() {
        var p = Pauses()
        XCTAssertNil(p.start(at: at(1, 10), calendar: c))
        XCTAssertNotNil(p.start(at: at(1, 10, 30), calendar: c))
        XCTAssertEqual(p.left, 2)
        XCTAssertNil(p.end(at: at(1, 10, 30)))
        XCTAssertFalse(p.active(at: at(1, 10, 31)))
        XCTAssertNotNil(p.end(at: at(1, 10, 31)))
        XCTAssertEqual(p.left, 2)
    }

    func testLimitChangesOnceADayAndOnlyForTomorrow() {
        var p = Pauses()
        XCTAssertNil(p.change(limit: 5, at: at(1, 10), calendar: c))
        XCTAssertEqual(p.limit, 3)
        XCTAssertNotNil(p.change(limit: 1, at: at(1, 11), calendar: c))
        p.roll(to: at(2, 4), calendar: c)
        XCTAssertEqual(p.limit, 5)
        XCTAssertNil(p.change(limit: 0, at: at(2, 5), calendar: c))
        XCTAssertNotNil(p.change(limit: 6, at: at(3, 5), calendar: c))
        XCTAssertNotNil(p.start(at: at(3, 5), calendar: c))
    }

    func testDayOffLastsUntilFourAndFiveFitInAYear() {
        var p = Pauses()
        XCTAssertNil(p.start(at: at(1, 10), calendar: c))
        XCTAssertNil(p.startDayOff(at: at(1, 10, 30), calendar: c))
        XCTAssertNotNil(p.startDayOff(at: at(1, 11), calendar: c))
        XCTAssertTrue(p.active(at: at(2, 3, 59)))
        XCTAssertFalse(p.active(at: at(2, 4)))
        for d in 2...5 { XCTAssertNil(p.startDayOff(at: at(d, 10), calendar: c)) }
        XCTAssertNotNil(p.startDayOff(at: at(6, 10), calendar: c))
        XCTAssertNotNil(p.startDayOff(at: at(1, 3, month: 1, year: 2027), calendar: c))
        XCTAssertNil(p.startDayOff(at: at(1, 4, month: 1, year: 2027), calendar: c))
    }

    func testClockGamesGainNothing() {
        var p = Pauses()
        XCTAssertNil(p.start(at: at(2, 10), calendar: c))
        XCTAssertFalse(p.active(at: at(2, 9)))
        p.roll(to: at(1, 23), calendar: c); p.roll(to: at(2, 12), calendar: c)
        XCTAssertEqual(p.left, 2)
        XCTAssertNil(p.startDayOff(at: at(2, 13), calendar: c))
        p.roll(to: at(1, 12, year: 2001), calendar: c); p.roll(to: at(2, 14), calendar: c)
        XCTAssertEqual([p.left, p.daysOffLeft], [2, 4])
        p.day = "2030-01-01"
        p.roll(to: at(2, 12), calendar: c)
        XCTAssertEqual(p.left, 2)
        p.roll(to: at(3, 12), calendar: c)
        XCTAssertEqual(p.left, 3)
    }

    func testReadsTheFileOfOlderVersions() throws {
        let t = at(1, 10).timeIntervalSince1970
        let p = try JSONDecoder().decode(Pauses.self, from: Data(#"{"until": \#(t + 600)}"#.utf8))
        XCTAssertTrue(p.active(at: at(1, 10)))
        XCTAssertEqual(p.limit, 3)
    }
}
