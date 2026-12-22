import Foundation
import XCTest
@testable import MastCore

final class ScheduleTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func at(_ h: Int, _ m: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: h, minute: m))!
    }

    func testDaytimeRange() {
        XCTAssertFalse(inRange("19:00-21:00", at(18, 59), calendar: calendar))
        XCTAssertTrue(inRange("19:00-21:00", at(19), calendar: calendar))
        XCTAssertFalse(inRange("19:00-21:00", at(21), calendar: calendar))
    }

    func testRangeAcrossMidnight() {
        XCTAssertTrue(inRange("21:00-06:00", at(23), calendar: calendar))
        XCTAssertTrue(inRange("21:00-06:00", at(5, 59), calendar: calendar))
        XCTAssertFalse(inRange("21:00-06:00", at(6), calendar: calendar))
    }

    func testBrokenRangeIsNeverActive() {
        for spec in ["", "19:00", "a-b", "19-21"] { XCTAssertFalse(inRange(spec, at(20), calendar: calendar), spec) }
    }
}
