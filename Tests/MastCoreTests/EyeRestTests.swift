import XCTest
@testable import MastCore

final class EyeRestTests: XCTestCase {
    /// Minutes at which the reminder comes, when asked every minute.
    private func reminders(_ minutes: ClosedRange<Int>, every: Double = 20, breakAt: Int = 50, runs: (Int) -> Bool = { _ in true }, waits: (Int) -> Bool = { _ in false }) -> [Int] {
        var e = EyeRest()
        return minutes.filter { e.due(now: Double($0) * 60, every: every * 60, runs: runs($0), waits: waits($0), breakIn: Double(breakAt - $0) * 60) }
    }

    func testTwiceBeforeABreak() { XCTAssertEqual(reminders(0...50), [20, 40]) }
    func testQuietCloseToABreak() {
        XCTAssertEqual(reminders(0...50, every: 45), [45])
        XCTAssertEqual(reminders(0...50, every: 46), [])
    }
    func testALateTickFiveMinutesBeforeABreakStillReminds() {
        var e = EyeRest(since: 0)
        XCTAssertTrue(e.due(now: 1200.9, every: 1200, runs: true, waits: false, breakIn: 299.1))
    }
    func testWaitsForTheEndOfACall() { XCTAssertEqual(reminders(0...45, waits: { (15...30).contains($0) }), [31]) }
    func testStartsAgainAfterAPause() { XCTAssertEqual(reminders(0...45, runs: { $0 != 10 }), [31]) }
    func testAClockSetBackStartsAgain() {
        var e = EyeRest(since: 5000)
        XCTAssertFalse(e.due(now: 100, every: 600, runs: true, waits: false, breakIn: 3000))
        XCTAssertFalse(e.due(now: 699, every: 600, runs: true, waits: false, breakIn: 3000))
        XCTAssertTrue(e.due(now: 700, every: 600, runs: true, waits: false, breakIn: 3000))
    }
}
