import MastCore
import SwiftUI

/// Changes every second, so it is separate: only the views that show the countdown redraw.
@MainActor final class PassClock: ObservableObject {
    @Published var time = "0:00"
    @Published var progress = 0.0
    @Published var caption = "until your break"
    @Published var call: String?
    @Published var callWaits = true
}

enum Tab: String, CaseIterable { case overview = "Overview", sites = "Blocks", night = "Night", settings = "Settings"
    var icon: String {
        switch self { case .overview: "list.bullet"; case .sites: "lock"; case .night: "moon"; case .settings: "slider.horizontal.3" }
    }
}

@MainActor final class AppModel: ObservableObject {
    enum PinSheet { case enter, dayOff, create, remove, pair, forgot }

    let clock = PassClock()
    @Published var saved = MastConfig(setupDone: false)
    @Published var draft = MastConfig(setupDone: false)
    @Published var pinSet = false
    @Published var resetAt: Date?
    @Published var phone = false
    var touched = Date()
    @Published var guarded = false
    @Published var serviceDown = false
    @Published var offUntil: Date?
    @Published var unblocksLeft = 3
    @Published var unblockLimit = 3
    @Published var nextLimit: Int?
    @Published var daysOffLeft = Pauses.daysOffAYear
    @Published var pinExpected = UserDefaults.standard.bool(forKey: "pinExpected") { didSet { UserDefaults.standard.set(pinExpected, forKey: "pinExpected") } }
    @Published var sessionPin: String?
    @Published var sheet: PinSheet? {
        didSet { if offered && sheet != .pair { offered = false; sessionPin = nil } }
    }
    private(set) var offered = false
    @Published var busy = false
    @Published var error: String?
    @Published var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .overview {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "tab") }
    }
    @Published var events: [BoardEvent] = []
    @Published var history: [String: Int] = [:]
    @Published var doneToday = 0
    var takeBreak: () -> Void = {}
    var testBreak: () -> Void = {}
    var testEyeRest: () -> Void = {}

    var locked: Bool { pinSet && sessionPin == nil }
    var changed: Bool { draft != saved }

    func refresh() {
        let c = MastConfig.read(FileManager.default.contents(atPath: Paths.config)) ?? MastConfig(setupDone: false)
        if c != saved {
            let edited = changed
            saved = c
            if !edited { draft = c }
        }
        let s = readObject(Paths.status)
        let set = s["pinSet"] as? Bool ?? false
        if set != pinSet { pinSet = set }
        if !set, sessionPin != nil { sessionPin = nil }
        let g = s["guarded"] as? Bool ?? false
        if g != guarded { guarded = g }
        let paired = s["phone"] as? Bool ?? false
        if paired != phone { phone = paired }
        let r = (s["resetAt"] as? Double).map { Date(timeIntervalSince1970: $0) }
        if r != resetAt { resetAt = r }
    }

    private func run(_ op: String, _ body: [String: Any]) async -> Bool {
        busy = true; defer { busy = false }
        error = await DaemonClient.send(op, body)
        return error == nil
    }

    func save() async {
        let sent = draft
        guard let data = sent.encoded(), let o = try? JSONSerialization.jsonObject(with: data) else { return }
        if await run("apply", ["pin": sessionPin ?? "", "config": o]) { saved = sent; log("settings saved") }
    }
    func unlock(_ pin: String) async -> Bool {
        guard await run("check", ["pin": pin]) else { return false }
        sessionPin = pin; touched = Date(); return true
    }
    private func pause(_ op: String, _ body: [String: Any] = [:]) async -> Bool {
        guard await run(op, body) else { return false }
        showOff(readObject(Paths.night))
        return true
    }
    func disableBlocking() async { _ = await pause("disable", ["pin": sessionPin ?? ""]) }
    func startDayOff() async -> Bool { await pause("dayOff", ["pin": sessionPin ?? ""]) }
    func blockAgain() async { _ = await pause("enable") }
    func setLimit(_ n: Int) async { _ = await pause("setLimit", ["pin": sessionPin ?? "", "value": n]) }
    func showOff(_ night: [String: Any]) {
        // right after sleep the published state is old for a second: a break must not start in an unblock
        if night.isEmpty, let off = offUntil, Date() < off { return }
        if let left = night["unblocksLeft"] as? Int, let limit = night["unblockLimit"] as? Int, let days = night["daysOffLeft"] as? Int {
            if unblocksLeft != left { unblocksLeft = left }
            if unblockLimit != limit { unblockLimit = limit }
            if daysOffLeft != days { daysOffLeft = days }
            if nextLimit != night["nextLimit"] as? Int { nextLimit = night["nextLimit"] as? Int }
        }
        let off = (night["offUntil"] as? Double).map { Date(timeIntervalSince1970: $0) }
        guard offUntil != off else { return }
        log(off.map { "blocking off until " + hhmm($0) } ?? "blocking is back")
        offUntil = off
    }
    func setPin(_ new: String) async -> Bool {
        var body: [String: Any] = ["pin": sessionPin ?? "", "new": new]
        if pinExpected { body["guarded"] = true }
        guard await run("setPin", body) else { return false }
        pinExpected = false; pinSet = true; sessionPin = nil; return true
    }
    func removePin() async {
        if await run("removePin", ["pin": sessionPin ?? ""]) { pinSet = false; sessionPin = nil }
    }
    func guardPin(_ on: Bool) async { if await run("guardPin", ["pin": sessionPin ?? "", "value": on]) { guarded = on } }
    func adminReset() async -> Bool {
        error = await DaemonClient.resetAsAdministrator()
        if error == nil { pinSet = false; sessionPin = nil; pinExpected = guarded }
        return error == nil
    }
    func forgotPin() async { _ = await run("forgot", [:]) }
    func cancelReset() async { _ = await run("cancelReset", [:]) }

    func pairPhone(_ secret: Data, _ code: String) async -> Bool {
        guard await run("pairPhone", ["pin": sessionPin ?? "", "secret": PhoneCode.text(secret), "code": code]) else { return false }
        phone = true; return true
    }
    /// Right after the first PIN, so that it need not be typed again. The settings lock when the sheet closes.
    func offerPairing(_ pin: String) { sessionPin = pin; touched = Date(); sheet = .pair; offered = true }
    func unpairPhone() async { if await run("unpairPhone", ["pin": sessionPin ?? ""]) { phone = false } }
    func checkPhone(_ code: String) async -> Bool { await run("phoneCode", ["code": code]) }
    func resetPin(_ code: String, _ new: String) async -> Bool { await run("phoneReset", ["code": code, "new": new]) }

    func lock() { sessionPin = nil; sheet = nil; error = nil; draft = saved }
    /// Pairing gets longer: the other person has to find their phone.
    func lockIfIdle(_ now: Date) {
        guard sessionPin != nil, !busy, now.timeIntervalSince(touched) >= (sheet == .pair ? 600 : 120) else { return }
        log("locked: nothing done in the window"); lock()
    }
}
