import Foundation
import XCTest
@testable import MastCore

final class ConfigTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    // 2 March 2026 is a Monday
    private func at(_ day: Int, _ h: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: h))! }

    func testWeekdays() {
        XCTAssertEqual(weekday(at(2, 12), calendar: calendar), 1)
        XCTAssertEqual(weekday(at(8, 12), calendar: calendar), 7)
    }

    func testOldFileKeepsWorking() {
        let old = #"{"free":["19:00-21:00"],"groups":[{"name":"Y","domains":["y.com"],"allow":["free"]}],"night":{"enabled":true,"from":"21:00","to":"06:00","apps":[]}}"#
        let c = MastConfig.read(Data(old.utf8))!
        XCTAssertTrue(c.setupDone && c.adult && c.night.enabled)
        XCTAssertEqual([c.work, c.rest], [50, 10])
        XCTAssertEqual(c.blockedDomains(at: at(2, 12), calendar: calendar), ["app.y.com", "m.y.com", "mobile.y.com", "new.y.com", "old.y.com", "web.y.com", "www.y.com", "y.com"])
        XCTAssertEqual(c.blockedDomains(at: at(2, 20), calendar: calendar), [])
    }

    func testNothingIsBlockedBeforeSetup() {
        let c = MastConfig(setupDone: false, groups: [SiteGroup(name: "Y", domains: ["y.com"])])
        XCTAssertEqual(c.blockedDomains(at: at(2, 12), calendar: calendar), [])
        XCTAssertFalse(c.breaksRun(at: at(2, 12), calendar: calendar))
    }

    func testOwnAdultSitesFollowTheSwitch() {
        var c = MastConfig(adult: true, adultSites: [" Bad.Example ", "no/host"]).sanitized()
        XCTAssertEqual(c.adultSites, ["bad.example"])
        XCTAssertTrue(c.blockedDomains(at: at(2, 20), calendar: calendar).contains("www.bad.example"))
        XCTAssertEqual(c.alwaysBlockedSites, ["bad.example"])
        c.adult = false
        XCTAssertEqual(c.blockedDomains(at: at(2, 20), calendar: calendar) + c.alwaysBlockedSites, [])
    }

    func testGroupDays() {
        let g = SiteGroup(name: "Y", domains: ["y.com"], days: [1, 2, 3, 4, 5])
        XCTAssertTrue(g.blocked(at: at(6, 12), free: [], calendar: calendar))
        XCTAssertFalse(g.blocked(at: at(7, 12), free: [], calendar: calendar))
    }

    func testNightBelongsToTheEveningItBegan() {
        let n = NightConfig(enabled: true, days: [5])
        XCTAssertTrue(n.active(at: at(6, 23), calendar: calendar))
        XCTAssertTrue(n.active(at: at(7, 3), calendar: calendar))
        XCTAssertFalse(n.active(at: at(7, 23), calendar: calendar))
        XCTAssertFalse(n.active(at: at(6, 3), calendar: calendar))
        XCTAssertTrue(NightConfig(enabled: true, days: [7]).active(at: at(9, 3), calendar: calendar))
    }

    func testSanitizing() {
        var c = MastConfig(work: 0, rest: 999, breakDays: [0, 3, 3, 9], free: ["19:00-21:00", "x", "19:00-99:00"],
                           groups: [SiteGroup(name: "A", icon: "../x", domains: ["OK.com", "bad host\n0.0.0.0 x"], allow: ["free", "junk"])])
        c.night = NightConfig(enabled: true, from: "9:00", to: "zz", apps: [ListedApp(id: "app.mast.Mast", name: "M"), ListedApp(id: "com.apple.Safari", name: "S")])
        let s = c.sanitized()
        XCTAssertEqual([s.work, s.rest], [10, 60])
        XCTAssertEqual(s.breakDays, [3])
        XCTAssertEqual(s.free, ["19:00-21:00"])
        XCTAssertEqual(s.groups[0].domains, ["ok.com"])
        XCTAssertEqual(s.groups[0].allow, ["free"])
        XCTAssertNil(s.groups[0].icon)
        XCTAssertEqual([s.night.from, s.night.to], ["09:00", "06:00"])
        XCTAssertEqual(s.night.apps.map(\.name), ["S"])
    }

    func testAppsFollowTheirGroup() {
        let c = MastConfig(groups: [SiteGroup(name: "Chat", domains: [], apps: [ListedApp(id: "com.x.Chat", name: "Chat"), ListedApp(id: "com.apple.finder", name: "F")], allow: ["free"])])
        XCTAssertEqual(c.blockedApps(at: at(2, 12), calendar: calendar).map(\.name), ["Chat"])
        XCTAssertEqual(c.blockedApps(at: at(2, 20), calendar: calendar).count, 0)
        XCTAssertEqual(c.sanitized().groups[0].apps.map(\.name), ["Chat"])
        XCTAssertEqual(boardEvents(c, now: at(2, 12), due: nil, calendar: calendar).map(\.kind.rawValue), ["free", "open", "close"])
    }

    func testGraceOnlyWhenAGroupCloses() {
        var g = AppGate()
        XCTAssertEqual(g.due(["a"], now: 0, grace: 60), ["a"])
        XCTAssertEqual(g.due(["a", "b"], now: 1, grace: 60), ["a"])
        XCTAssertEqual(g.due(["a", "b"], now: 61, grace: 60), ["a", "b"])
        XCTAssertEqual(g.due([], now: 62, grace: 60), [])
        XCTAssertEqual(g.due(["b"], now: 63, grace: 60), [])
    }

    func testNightThatBeginsAfterMidnightBelongsToTheEveningBefore() {
        let n = NightConfig(enabled: true, from: "00:30", to: "06:00", days: [5])
        XCTAssertTrue(n.active(at: at(7, 3), calendar: calendar))
        XCTAssertFalse(n.active(at: at(6, 3), calendar: calendar))
    }

    func testAsleepUntilBothGroupAndNightAllowIt() {
        let a = ListedApp(id: "com.x.Chat", name: "Chat")
        let c = MastConfig(groups: [SiteGroup(name: "Chat", domains: [], apps: [a], allow: ["05:00-07:00"])], night: NightConfig(enabled: true, apps: [a]))
        XCTAssertEqual(c.asleepUntil("com.x.chat", now: at(2, 22), calendar: calendar), at(3, 6))
    }

    func testPoliciesHoldOnlyWhatNeverOpens() {
        var c = MastConfig(groups: [SiteGroup(name: "a", domains: ["www.a.com"]), SiteGroup(name: "b", domains: ["b.com"], allow: ["free"]),
                                    SiteGroup(name: "c", domains: ["c.com"], days: [1, 2]), SiteGroup(name: "d", domains: ["d.com"], enabled: false)])
        c.setupDone = true
        XCTAssertEqual(c.alwaysBlockedSites, ["a.com"])
    }
}
