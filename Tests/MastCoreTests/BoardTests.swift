import Foundation
import XCTest
@testable import MastCore

final class BoardTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    private func at(_ h: Int, _ m: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: h, minute: m))! }

    func testDayInOrder() {
        let c = MastConfig(groups: [SiteGroup(name: "YouTube", domains: ["youtube.com"], allow: ["free"])],
                           night: NightConfig(enabled: true, apps: [ListedApp(id: "a.b.c", name: "A")]))
        let e = boardEvents(c, now: at(17, 30), due: at(18, 0), calendar: calendar)
        // the second break would fall on 19:00, when free time begins
        XCTAssertEqual(e.map(\.kind.rawValue), ["rest", "free", "open", "warning", "close", "night", "morning"])
        XCTAssertEqual(e[1].until, at(21))
        XCTAssertEqual(e[5].detail, "1 app sleeps")
    }

    func testBlockingOffHidesWhatWillNotHappen() {
        let c = MastConfig(groups: [SiteGroup(name: "YouTube", domains: ["youtube.com"], allow: ["free"])],
                           night: NightConfig(enabled: true, apps: [ListedApp(id: "a.b.c", name: "A")]))
        let e = boardEvents(c, now: at(20, 40), due: nil, offUntil: at(21, 40), calendar: calendar)
        XCTAssertEqual(e.first?.title, "Blocks and breaks")
        XCTAssertEqual(e.first?.date, at(21, 40))
        XCTAssertFalse(e.contains { $0.kind == .night && $0.date < at(21, 40) })
    }

    func testHostsFromPastedText() {
        XCTAssertEqual(hosts(from: "https://www.YouTube.com/watch?v=1, x.com;x.com\nlocalhost bad_host.com"), ["youtube.com", "x.com"])
        XCTAssertEqual(hosts(from: "приклад.укр"), ["xn--80aikifvh.xn--j1amh"])
    }
}
