import MastCore
import SwiftUI

/// Changes every second, so it is separate: only the views that show the countdown redraw.
@MainActor final class PassClock: ObservableObject {
    @Published var time = "0:00"
    @Published var progress = 0.0      // of the work time or the break
    @Published var caption = "until your break"
    @Published var call: String?       // "On a call in Google Chrome"
    @Published var callWaits = true    // the break will wait for it
}

enum Tab: String, CaseIterable { case overview = "Overview", sites = "Blocks", night = "Night", settings = "Settings"
    var icon: String {
        switch self { case .overview: "list.bullet"; case .sites: "lock"; case .night: "moon"; case .settings: "slider.horizontal.3" }
    }
}

@MainActor final class AppModel: ObservableObject {
    enum PinSheet { case enter, disable, create, remove }

    let clock = PassClock()
    @Published var saved = MastConfig(setupDone: false)
    @Published var draft = MastConfig(setupDone: false)
    @Published var pinSet = false
    @Published var resetAt: Date?
    @Published var guarded = false       // only an administrator resets a forgotten PIN
    @Published var serviceDown = false
    @Published var offUntil: Date?       // blocking is turned off until then
    /// Set up for someone else, but the PIN was not chosen yet.
    @Published var pinExpected = UserDefaults.standard.bool(forKey: "pinExpected") { didSet { UserDefaults.standard.set(pinExpected, forKey: "pinExpected") } }
    @Published var sessionPin: String?
    @Published var sheet: PinSheet?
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

    var locked: Bool { pinSet && sessionPin == nil }
    var changed: Bool { draft != saved }

    /// Picks up what the daemon has published. Unsaved edits are kept.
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
        let g = s["guarded"] as? Bool ?? false
        if g != guarded { guarded = g }
        let r = (s["resetAt"] as? Double).map { Date(timeIntervalSince1970: $0) }
        if r != resetAt { resetAt = r }
    }

    private func run(_ op: String, _ body: [String: Any]) async -> Bool {
        busy = true; defer { busy = false }
        error = await DaemonClient.send(op, body)
        return error == nil
    }

    func save() async {
        let sent = draft   // edits made while the daemon answers stay unsaved
        guard let data = sent.encoded(), let o = try? JSONSerialization.jsonObject(with: data) else { return }
        if await run("apply", ["pin": sessionPin ?? "", "config": o]) { saved = sent; log("settings saved") }
    }
    func unlock(_ pin: String) async -> Bool {
        guard await run("check", ["pin": pin]) else { return false }
        sessionPin = pin; return true
    }
    /// Everything opens for an hour. The PIN given here is not kept: the settings stay locked.
    func disableBlocking(_ pin: String? = nil) async -> Bool {
        guard await run("disable", ["pin": pin ?? sessionPin ?? ""]) else { return false }
        showOff(readObject(Paths.night))   // the daemon publishes it before it answers
        return true
    }
    func showOff(_ night: [String: Any]) {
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

    func windowClosed() { sessionPin = nil; sheet = nil; error = nil; draft = saved }
}
