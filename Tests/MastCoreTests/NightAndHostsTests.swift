import Foundation
import XCTest
@testable import MastCore

final class NightAndHostsTests: XCTestCase {
    func testNaturalNightGivesAMinuteAndTwoPostponements() {
        var n = NightState.begin(id: "x", now: 1000, natural: true, openWork: false)
        XCTAssertFalse(n.enforcing(at: 1059))
        XCTAssertTrue(n.enforcing(at: 1060))
        XCTAssertTrue(n.postpone(at: 1010))
        XCTAssertFalse(n.enforcing(at: 1310))
        XCTAssertTrue(n.postpone(at: 1320))
        XCTAssertFalse(n.postpone(at: 1330))
    }

    func testBlockingOffKeepsTheNightAwayAndThenGivesAMinute() {
        var n = NightState.begin(id: "x", now: 1000, natural: true, openWork: false)
        n.rest(until: 5000)
        XCTAssertFalse(n.enforcing(at: 5059))
        XCTAssertTrue(n.enforcing(at: 5060))
        n.rest(until: 4000)
        XCTAssertEqual(n.pausedUntil, 5000)
        XCTAssertEqual(n.left, 2)
    }

    func testBlockingBackEarlyGivesTheNightAMinute() {
        var n = NightState.begin(id: "x", now: 1000, natural: false, openWork: false)
        n.rest(until: 5000)
        n.resume(at: 2000)
        XCTAssertFalse(n.enforcing(at: 2059))
        XCTAssertTrue(n.enforcing(at: 2060))
    }

    func testBootAtNightClosesAtOnce() {
        var n = NightState.begin(id: "x", now: 1000, natural: false, openWork: false)
        XCTAssertTrue(n.enforcing(at: 1000))
        XCTAssertFalse(n.postpone(at: 1000))
    }

    func testEnabledDuringTheNightGivesAMinuteOnly() {
        var n = NightState.begin(id: "x", now: 1000, natural: false, openWork: true)
        XCTAssertFalse(n.enforcing(at: 1059))
        XCTAssertFalse(n.postpone(at: 1010))
    }

    func testNightKeepsItsIdAcrossMidnight() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        func at(_ d: Int, _ h: Int) -> Date { c.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h))! }
        XCTAssertEqual(nightId(from: "21:00", to: "06:00", now: at(1, 23), calendar: c), "2026-03-01")
        XCTAssertEqual(nightId(from: "21:00", to: "06:00", now: at(2, 3), calendar: c), "2026-03-01")
    }

    func testHostsKeepsWhatFollowsALostEndMarker() {
        let broken = "127.0.0.1 localhost\n" + HostsFile.begin + "\n0.0.0.0 a.example\n:: a.example\n10.0.0.5 printer\n"
        XCTAssertEqual(HostsFile.withoutSection(broken), "127.0.0.1 localhost\n10.0.0.5 printer\n")
    }

    func testHostsSectionComesAndGoesCleanly() {
        let original = "127.0.0.1 localhost\n"
        let blocked = HostsFile.render(original, domains: ["youtube.com"], adult: ["a.example"])
        XCTAssertTrue(blocked.contains("0.0.0.0 youtube.com\n:: youtube.com"))
        XCTAssertTrue(blocked.contains("0.0.0.0 mask.icloud.com"))
        XCTAssertEqual(HostsFile.render(blocked, domains: ["youtube.com"], adult: ["a.example"]), blocked)
        XCTAssertEqual(HostsFile.render(blocked, domains: [], adult: []), original)
    }

    func testNestedApps() {
        XCTAssertEqual(enclosingApps("/T/X.app/Y.app/Contents/MacOS/y"), ["/T/X.app", "/T/X.app/Y.app"])
        XCTAssertEqual(enclosingApps("/usr/bin/true"), [])
    }
}
