import XCTest
@testable import MastCore

final class AppSleepTests: XCTestCase {
    private let open = Proc(pid: 10, start: 100), helper = Proc(pid: 11, start: 1004)

    func testOpenAppIsStoppedAfterItsWindowsWereHiddenAndWokenLater() {
        var s = AppSleep()
        XCTAssertEqual(s.orders(["a": [open]], now: 1000), .init())
        XCTAssertEqual(s.orders(["a": [open]], now: 1003), .init(stop: [open]))
        XCTAssertEqual(s.orders(["a": [open]], now: 1004), .init(stop: [open]))
        XCTAssertEqual(s.orders([:], now: 1005), .init(wake: [open]))
        XCTAssertEqual(s.orders([:], now: 1006), .init())
    }

    func testAppOpenedLaterIsRefused() {
        var s = AppSleep()
        XCTAssertEqual(s.orders(["a": []], now: 1000), .init())
        XCTAssertEqual(s.orders(["a": [Proc(pid: 12, start: 1050)]], now: 1051).refuse.count, 1)
    }

    func testNewHelperOfAnOpenAppIsNeverRefused() {
        var s = AppSleep()
        _ = s.orders(["a": [open]], now: 1000)
        XCTAssertEqual(s.orders(["a": [open, helper]], now: 1005).refuse, [])
    }

    func testWhateverMayHoldWorkIsNotRefused() {
        var s = AppSleep()
        XCTAssertEqual(s.orders(["a": [Proc(pid: 13, start: 995)]], now: 1000).refuse, [])
        XCTAssertEqual(s.orders(["b": []], now: 1010).refuse, [])
        XCTAssertEqual(s.orders(["b": [Proc(pid: 14, start: 1011)]], now: 1030).refuse, [])
    }

    func testNextRunOfTheDaemonWakesWhatTheLastOneStopped() {
        var s = AppSleep(asleep: [open])
        XCTAssertEqual(s.orders([:], now: 1000), .init(wake: [open]))
    }
}

final class CallTrackerTests: XCTestCase {
    func testCalls() {
        var t = CallTracker()
        XCTAssertFalse(t.update(microphone: [], sound: ["com.google.Chrome.helper"], camera: false, now: 0))
        XCTAssertFalse(t.update(microphone: ["com.apple.VoiceMemos"], sound: [], camera: false, now: 1))
        XCTAssertFalse(t.update(microphone: ["com.apple.VoiceMemos"], sound: ["com.spotify.client"], camera: false, now: 2))
        XCTAssertTrue(t.update(microphone: ["com.google.Chrome.helper"], sound: ["com.google.Chrome"], camera: false, now: 3))
        XCTAssertEqual(t.source, "com.google.chrome")
        XCTAssertTrue(t.update(microphone: [], sound: ["com.google.Chrome"], camera: false, now: 600))
        XCTAssertFalse(t.update(microphone: [], sound: ["com.google.Chrome"], camera: false, now: 1000))
        XCTAssertNil(t.source)
        XCTAssertTrue(t.update(microphone: [], sound: [], camera: true, now: 1001))
    }

    func testCallAppsWithoutMicrophone() {
        var t = CallTracker()
        for app in ["us.zoom.xos", "com.microsoft.teams2", "com.microsoft.teams2.helper", "com.cisco.webexmeetingsapp"] {
            XCTAssertTrue(t.update(microphone: [], sound: [app], camera: false, now: 0), app)
            XCTAssertEqual(t.source, CallTracker.family(app))
        }
        XCTAssertFalse(t.update(microphone: [], sound: ["com.hnc.Discord"], camera: false, now: 100))
        XCTAssertTrue(t.update(microphone: ["com.hnc.Discord.helper"], sound: [], camera: false, now: 101))
        XCTAssertTrue(t.update(microphone: [], sound: ["com.hnc.Discord"], camera: false, now: 9000))
    }

    func testShortGapDoesNotEndTheCall() {
        var t = CallTracker()
        XCTAssertTrue(t.update(microphone: ["com.hnc.Discord"], sound: ["com.hnc.Discord"], camera: false, now: 0))
        XCTAssertTrue(t.update(microphone: [], sound: [], camera: false, now: 3))
        XCTAssertEqual(t.source, "com.hnc.discord")
        XCTAssertTrue(t.update(microphone: [], sound: ["com.hnc.Discord"], camera: false, now: 6))
        XCTAssertTrue(t.update(microphone: [], sound: [], camera: false, now: 35))
        XCTAssertFalse(t.update(microphone: [], sound: [], camera: false, now: 36))
        XCTAssertNil(t.source)
    }

    func testNoHintBeforeABreakThatWaits() {
        XCTAssertNil(breakHint(left: 301, waitsForCall: false))
        XCTAssertEqual(breakHint(left: 300, waitsForCall: false), "Break in 5 min")
        XCTAssertNil(breakHint(left: 300, waitsForCall: true))
        XCTAssertEqual(breakHint(left: 130, waitsForCall: false), "Break in 3 min")
    }
}
