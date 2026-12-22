import MastCore
import XCTest

final class SupportAskTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func days(_ n: Int, _ each: Int) -> [String: Int] { Dictionary(uniqueKeysWithValues: (0..<n).map { ("d\($0)", each) }) }

    func testNotBeforeMastWasOfUse() {
        XCTAssertFalse(maySupportBeAsked(history: [:], last: nil, now: now))
        XCTAssertFalse(maySupportBeAsked(history: days(3, 12), last: nil, now: now))
        XCTAssertFalse(maySupportBeAsked(history: days(12, 1), last: nil, now: now))
        XCTAssertTrue(maySupportBeAsked(history: days(10, 2), last: nil, now: now))
    }
    func testRarely() {
        XCTAssertFalse(maySupportBeAsked(history: days(20, 5), last: now.addingTimeInterval(-89 * 86400), now: now))
        XCTAssertTrue(maySupportBeAsked(history: days(20, 5), last: now.addingTimeInterval(-90 * 86400), now: now))
    }
}
