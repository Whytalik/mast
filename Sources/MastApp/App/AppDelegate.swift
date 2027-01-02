// Menu bar icon, the work and break timer, break and night screens.
import AppKit
import MastCore
import SwiftUI

let openRequest = Notification.Name("app.mast.open")

@MainActor final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let prefs = UserDefaults.standard
    let shared = Shared()
    let model = AppModel()
    var config: MastConfig { model.saved }
    var work: TimeInterval { Double(config.work) * 60 }
    var rest: TimeInterval { Double(config.rest) * 60 }
    var awayLimit: TimeInterval { max(rest, 300) }

    var item: NSStatusItem!
    var window: NSWindow?
    var active = false
    var due = Date()
    var breakEnd: Date?
    var lastTick = Date()
    var demo = false
    var wasPlaying = false
    var warned = false
    var wasFree: Bool?
    var postponed = 0
    var waitingCall = false
    var boardMinute = -1
    var boardKey = ""
    var overlay = OverlayClock()
    var windows: [NSWindow] = []
    var nightTicket: NSPanel?
    var supportTicket: NSPanel?
    var eyes = EyeRest()
    var eyeBanners: [NSPanel] = []
    var eyesQuiet = false
    var breakView: BreakScreen?
    var calls = CallTracker()
    var inCall = false
    var ticks = 0
    let startedAt = Date()
    var asleep: Set<String> = []
    var lastSleepHint = Date.distantPast
    var lastRefusal = 0.0
    var closeAsked = false
    var nightClock = OverlayClock()
    var nightWarned = false
    var nightToastId = ""
    var shownIcon = ""
    var closedApps: Set<String>?
    var warnedApps: Set<String> = []
    var toasts: [NSPanel] = []
    var panel: MenuPanel?
    var testSignal: DispatchSourceSignal?
    var today: String { dayKey(Date()) }
    var doneToday: Int { shared.string(forKey: "day") == today ? shared.integer(forKey: "done") : 0 }

    func applicationDidFinishLaunching(_ n: Notification) {
        prefs.register(defaults: ["pauseVideo": true, "resumeVideo": true, "deferCalls": true, "warn": true, "eyeEvery": 20, "eyeSeconds": 20])
        model.takeBreak = { [weak self] in self?.breakNow() }
        model.testBreak = { [weak self] in self?.tryBreak() }
        model.testEyeRest = { [weak self] in self?.showEyeRest() }
        model.refresh()
        due = Date().addingTimeInterval(work)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.sendAction(on: .leftMouseDown)
        NSApp.mainMenu = mainMenu()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        tick()
        if !CommandLine.arguments.contains("--background") || (!config.setupDone && onConsole()) { openWindow() }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(openWindow), name: openRequest, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appLaunched), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(appActivated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(leaving), name: NSWorkspace.willPowerOffNotification, object: nil)
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown, .scrollWheel]) { [weak self] e in self?.model.touched = Date(); return e }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        signal(SIGUSR1, SIG_IGN)
        testSignal = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        testSignal?.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tryBreak() } }
        testSignal?.resume()
    }

    // MARK: window

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { openWindow(); return false }

    @objc func openWindow() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Mast"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = false
            w.backgroundColor = NSColor(Ink.ground)
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView: MainView(model: model))
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        // macOS may refuse to activate a background app, and the window would stay behind the others
        window?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ w: NSWindow) -> Bool {
        guard model.changed, config.setupDone, !closeAsked else { return true }
        closeAsked = true
        model.error = "Not saved yet. Close again to drop the changes."
        return false
    }

    func windowWillClose(_ n: Notification) {
        closeAsked = false
        window?.contentView = nil; window = nil
        model.lock()
        NSApp.setActivationPolicy(.accessory)
    }

    func mainMenu() -> NSMenu {
        let bar = NSMenu()
        func sub(_ title: String, _ items: [(String, Selector, String)]) {
            let m = NSMenu(title: title)
            for (t, a, k) in items { m.addItem(NSMenuItem(title: t, action: a, keyEquivalent: k)) }
            let i = NSMenuItem(); i.submenu = m; bar.addItem(i)
        }
        sub("Mast", [("About Mast", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), ("Settings…", #selector(openSettings), ","), ("Hide Mast", #selector(NSApplication.hide(_:)), "h")])
        sub("Edit", [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
        sub("Window", [("Close", #selector(NSWindow.performClose(_:)), "w"), ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")])
        return bar
    }

    // MARK: menu bar panel

    @objc func togglePanel() {
        if let p = panel, p.isVisible { p.close(); return }
        if let p = panel, Date().timeIntervalSince(p.closedAt) < 0.3 { return }
        guard let b = item.button else { return }
        panel = MenuPanel(MenuPanelView(model: model, takeBreak: { [weak self] in self?.panel?.close(); self?.breakNow() },
                                        open: { [weak self] in self?.panel?.close(); self?.openWindow() }), under: b)
        panel?.show()
    }

    @objc func openSettings() { if config.setupDone { model.tab = .settings }; openWindow() }
    @objc func breakNow() { if breakEnd == nil { start(rest) } }
    func tryBreak() { if breakEnd == nil { demo = true; start(15) } }

    // MARK: countdown

    // User switching: the countdown stops in a background session, the state is shared.
    // "seen" is when any session last ran the countdown. While nobody was here it stands still,
    // and if nobody was here for longer than a break, the break has been taken: start the work time again.
    func reload() {
        let now = Date()
        let away = (shared.object(forKey: "seen") as? Date).map { now.timeIntervalSince($0) } ?? .infinity
        if let end = shared.object(forKey: "breakEnd") as? Date, end > now {
            postponed = shared.integer(forKey: "postponed")
            start(end.timeIntervalSince(now))
        } else if away < awayLimit, let saved = (shared.object(forKey: "due") as? Date)?.addingTimeInterval(away),
                  now.timeIntervalSince(saved) < awayLimit {
            postponed = shared.integer(forKey: "postponed")
            due = max(saved, now.addingTimeInterval(5))
            log("countdown restored: \(clock(due.timeIntervalSince(now)))")
        } else {
            if away >= awayLimit && away < .infinity { log("reset: nobody here for \(Int(away / 60)) min") }
            due = now.addingTimeInterval(work)
            postponed = 0
        }
    }

    func tick() {
        let now = Date()
        if NSApp.modalWindow == nil { model.lockIfIdle(now) } else { model.touched = now }   // clicks in the app chooser do not reach us
        guard onConsole() else {
            if active {
                active = false
                windows.forEach { $0.close() }; windows = []
                closeNight(); closeSupport(); closeEyeRest()
                eyes = EyeRest()
                breakEnd = nil; demo = false
                closeToasts()
                log("session in background, countdown stopped")
            }
            lastTick = now
            return
        }
        model.refresh()
        if !model.changed { closeAsked = false }
        if ticks % 3 == 0 {
            inCall = calls.update(microphone: audioApps(input: true), sound: audioApps(input: false), camera: cameraOn(), now: now.timeIntervalSince1970)
            let call = inCall ? "On a call" + (calls.source.flatMap(appName(ofFamily:)).map { " in " + $0 } ?? "") : nil
            if model.clock.call != call { model.clock.call = call; log(call ?? "call over") }
        }
        ticks += 1
        if !active { active = true; reload() }
        let passed = now.timeIntervalSince(lastTick), slept = passed >= awayLimit
        lastTick = now
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        if waitingCall && !inCall && breakEnd == nil && now >= due { due = now.addingTimeInterval(60); warned = true; showToast("Break in 1 min") }
        waitingCall = false
        let ns = nightStatus()
        let down = config.setupDone && ns.isEmpty && now.timeIntervalSince(startedAt) > 20
        if model.serviceDown != down { model.serviceDown = down }
        model.showOff(ns)
        let night = ns["active"] as? Bool ?? false
        let free = config.setupDone && config.isFree(now)
        let planned = config.breaksRun(at: now) && !night, runs = planned && model.offUntil == nil
        if let end = breakEnd {
            if now >= end {
                let real = !demo
                if real { postponed = 0; countBreak() }
                finish(next: demo ? nil : work)
                if real { askForSupport(now) }
            }
        } else {
            if !planned {
                due = now.addingTimeInterval(work)
                postponed = 0
                if warned { closeToasts() }
            } else if slept || (idle >= awayLimit && !screenHeldAwake() && !inCall) {
                if due.timeIntervalSince(now) < work - 2 { log(slept ? "reset: sleep" : "reset: idle") }
                due = now.addingTimeInterval(work)
                postponed = 0
                eyes = EyeRest()
            } else if !runs {   // unblocked: the countdown stands still, or an unblock would put off every break
                due = max(due.addingTimeInterval(passed), now.addingTimeInterval(60))
                if warned { closeToasts(); warned = false }
            } else {
                due = min(due, now.addingTimeInterval(work))
                let callWaits = prefs.bool(forKey: "deferCalls") && inCall
                if now >= due {
                    if callWaits { waitingCall = true } else { start(rest) }
                } else if !warned, prefs.bool(forKey: "warn"), work > 600, let hint = breakHint(left: due.timeIntervalSince(now), waitsForCall: callWaits) {
                    warned = true
                    showToast(hint)
                }
            }
            if due.timeIntervalSince(now) > 300 { warned = false }
        }
        let quiet = !runs || inCall
        if quiet && !eyesQuiet { closeEyeRest() }   // only when it begins, so that "Try it" works at any time
        eyesQuiet = quiet
        if eyes.due(now: now.timeIntervalSince1970, every: prefs.double(forKey: "eyeEvery") * 60, runs: prefs.bool(forKey: "eyeRest") && runs && breakEnd == nil,
                    waits: inCall, breakIn: due.timeIntervalSince(now)) { showEyeRest() }
        showState(now, night: night, free: free, runs: runs, nightEnd: ns["to"] as? String ?? config.night.to)
        if let was = wasFree, free, !was, breakEnd == nil, let end = freeEnd(now) { showToast("Free time until " + hhmm(end)) }
        wasFree = free
        handleNight(ns, now)
        handleGroups(now)
        handleSleep(Set(ns["asleep"] as? [String] ?? []))
        if let id = ns["refused"] as? String, let at = ns["refusedAt"] as? Double, at != lastRefusal { lastRefusal = at; if now.timeIntervalSince1970 - at < 5 { sayAsleep(id, nil) } }
        shared.set(due, forKey: "due")
        shared.set(postponed, forKey: "postponed")
        shared.set(now, forKey: "seen")
        if let end = breakEnd, !demo { shared.set(end, forKey: "breakEnd") } else { shared.removeObject(forKey: "breakEnd") }
    }

    /// The title is never wider than "50 min": beside the notch macOS hides an item that does not fit, icon and all.
    func showState(_ now: Date, night: Bool, free: Bool, runs: Bool, nightEnd: String) {
        let left = clock(due.timeIntervalSince(now))
        let (time, caption, title): (String, String, String)
        if !config.setupDone { (time, caption, title) = ("–", "not set up yet", "set up") }
        else if let end = breakEnd {
            let t = clock(end.timeIntervalSince(now))
            if overlay.time != t { overlay.time = t }
            (time, caption, title) = (t, "of your break left", t)
        } else if let off = model.offUntil { (time, caption, title) = (hhmm(off), "is when limits are back", "open") }
        else if night { (time, caption, title) = (nightEnd, "is when the night ends", "night") }
        else if free {
            let t = freeEnd(now).map(hhmm) ?? ""
            (time, caption, title) = (t, "is when free time ends", "free")
        } else if !runs { (time, caption, title) = ("Off", "no breaks today", "off") }
        else if waitingCall { (time, caption, title) = ("0:00", "waiting for your call to end", "call") }
        else { (time, caption, title) = (left, "until your break", "\(Int((due.timeIntervalSince(now) / 60).rounded(.up))) min") }
        let calling = config.setupDone && breakEnd == nil && model.clock.call != nil && prefs.bool(forKey: "deferCalls")
        item?.button?.title = calling ? " call" : " " + title
        let icon = calling ? "call" : night && model.offUntil == nil ? "night" : "day"
        if shownIcon != icon {
            shownIcon = icon
            item?.button?.image = calling ? NSImage(systemSymbolName: "phone.fill", accessibilityDescription: "Mast") : menuBarIcon(night: icon == "night")
        }
        if model.clock.time != time { model.clock.time = time }
        let part = !config.setupDone || night || free || !(runs || breakEnd != nil) ? 0
            : breakEnd.map { 1 - $0.timeIntervalSince(now) / rest } ?? 1 - due.timeIntervalSince(now) / work
        let progress = min(max((part * 200).rounded() / 200, 0), 1)
        if model.clock.progress != progress { model.clock.progress = progress }
        if model.clock.caption != caption { model.clock.caption = caption }
        let waits = runs && !free && breakEnd == nil && prefs.bool(forKey: "deferCalls")
        if model.clock.callWaits != waits { model.clock.callWaits = waits }

        let minute = Int(now.timeIntervalSince1970 / 60), key = "\(minute) \(runs) \(Int(due.timeIntervalSince1970 / 60)) \(config.hashKey) \(model.offUntil?.timeIntervalSince1970 ?? 0)"
        if key != boardKey {
            boardKey = key
            let e = boardEvents(config, now: now, due: breakEnd != nil ? nil : model.offUntil?.addingTimeInterval(due.timeIntervalSince(now)) ?? (runs ? due : nil), offUntil: model.offUntil)
            if e != model.events { model.events = e }
            let h = (shared.object(forKey: "history") as? [String: Int]) ?? [:]
            if h != model.history { model.history = h }
        }
        if model.doneToday != doneToday { model.doneToday = doneToday }
    }

    func freeEnd(_ now: Date) -> Date? {
        (1...1440).lazy.map { Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 60).rounded(.down) * 60 + Double($0) * 60) }.first { !self.config.isFree($0) }
    }

    func countBreak() {
        let n = doneToday + 1
        shared.set(today, forKey: "day")
        shared.set(n, forKey: "done")
        var h = (shared.object(forKey: "history") as? [String: Int]) ?? [:]
        h[today] = n
        shared.set(Dictionary(uniqueKeysWithValues: h.sorted { $0.key > $1.key }.prefix(60).map { ($0.key, $0.value) }), forKey: "history")
        log("break finished, today: \(n)")
    }

    func askForSupport(_ now: Date) {
        let h = (shared.object(forKey: "history") as? [String: Int]) ?? [:]
        guard !prefs.bool(forKey: "supportOff"), !model.guarded, !model.pinExpected, !inCall, nightTicket == nil, supportTicket == nil,
              maySupportBeAsked(history: h, last: prefs.object(forKey: "supportAsked") as? Date, now: now) else { return }
        prefs.set(now, forKey: "supportAsked")
        supportTicket = cornerPanel(SupportTicket(breaks: h.values.reduce(0, +), close: { [weak self] in self?.closeSupport() }, never: { [weak self] in
            self?.prefs.set(true, forKey: "supportOff"); self?.closeSupport()
        }), below: nil, clicks: true)
        log("asked for support")
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in self?.closeSupport() }
    }

    func closeSupport() { supportTicket?.close(); supportTicket = nil }

    // MARK: break

    func start(_ length: TimeInterval) {
        closeSupport(); closeEyeRest()
        let end = Date().addingTimeInterval(length)
        breakEnd = end
        log(demo ? "test break" : "break started")
        closeToasts()
        wasPlaying = false
        if prefs.bool(forKey: "pauseVideo") {
            wasPlaying = !audioApps(input: false).isEmpty
            pauseMedia()
        }
        overlay.time = clock(length)
        let view = BreakScreen(clock: overlay, exercise: exercises[shared.integer(forKey: "exercise") % exercises.count],
                                                  back: hhmm(end), postponeLeft: demo ? 0 : 2 - postponed, postpone: { [weak self] in self?.postpone() })
        breakView = view
        windows = OverlayWindow.cover(view, fade: true)
        NSApp.activate(ignoringOtherApps: true)
    }

    func postpone() {
        guard breakEnd != nil, !demo, postponed < 2 else { return }
        postponed += 1
        log("postponed \(postponed)/2")
        finish(next: 5 * 60)
        tick()
    }

    func finish(next: TimeInterval?) {
        windows.forEach { $0.close() }; windows = []
        breakEnd = nil
        if wasPlaying && prefs.bool(forKey: "resumeVideo") { playMedia() }
        wasPlaying = false
        if !demo { shared.set(shared.integer(forKey: "exercise") + 1, forKey: "exercise") }
        demo = false
        if let n = next { due = Date().addingTimeInterval(n) }
        if window == nil { NSApp.hide(nil) }
    }

    // MARK: apps of closed groups
    // The daemon stops them; here are the warnings, and their windows are hidden first.

    func running(_ apps: [ListedApp]) -> [ListedApp] { apps.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.id).isEmpty } }

    func names(_ apps: [ListedApp]) -> String {
        apps.count > 2 ? "\(apps[0].name) and \(apps.count - 1) more" : apps.map(\.name).joined(separator: " and ")
    }

    func isOff(_ t: Date) -> Bool { model.offUntil.map { t < $0 } ?? false }

    func handleGroups(_ now: Date) {
        let later = now.addingTimeInterval(300)
        let closed = isOff(now) ? [] : config.blockedApps(at: now), ids = Set(closed.map(\.id))
        let soon = (isOff(later) ? [] : config.blockedApps(at: later)).filter { !ids.contains($0.id) }
        let fresh = soon.filter { !warnedApps.contains($0.id) }
        if !fresh.isEmpty {
            let r = running(fresh)
            if !r.isEmpty { showToast("\(names(r)): asleep in 5 min.") }
        }
        warnedApps = Set(soon.map(\.id))
        if let was = closedApps {
            let r = running(closed.filter { !was.contains($0.id) })
            if !r.isEmpty {
                showToast("\(names(r)): asleep in 1 min. Nothing is lost.")
            }
        }
        closedApps = ids
    }

    func handleSleep(_ ids: Set<String>) {
        let fresh = ids.subtracting(asleep)
        if !fresh.isEmpty, audioApps(input: false).contains(where: { a in fresh.contains { a.lowercased().hasPrefix($0) } }) { pauseMedia() }
        asleep = ids
        guard !ids.isEmpty else { return }
        for a in NSWorkspace.shared.runningApplications where !a.isHidden && ids.contains(a.bundleIdentifier?.lowercased() ?? "") { a.hide() }
    }

    func sayAsleep(_ id: String, _ given: String?) {
        guard Date().timeIntervalSince(lastSleepHint) > 3 else { return }
        lastSleepHint = Date()
        let name = (config.groups.flatMap(\.apps) + config.night.apps).first { $0.id.lowercased() == id.lowercased() }?.name ?? given ?? "This app"
        showToast("\(name) is asleep" + (config.asleepUntil(id, now: Date()).map { " until " + hhmm($0) } ?? "") + ".")
    }

    private func sleeping(_ n: Notification) -> NSRunningApplication? {
        guard active, let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, asleep.contains(a.bundleIdentifier?.lowercased() ?? "") else { return nil }
        return a
    }

    @objc func appLaunched(_ n: Notification) { if let a = sleeping(n), let id = a.bundleIdentifier { sayAsleep(id, a.localizedName) } }

    @objc func appActivated(_ n: Notification) {
        guard let a = sleeping(n), let id = a.bundleIdentifier else { return }
        sayAsleep(id, a.localizedName)
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
    }

    /// Shutdown and logout wait for every app, and a sleeping one cannot answer.
    @objc func leaving(_ n: Notification) { if !asleep.isEmpty { DaemonClient.tell("leaving") } }

    // MARK: night time

    func nightStatus() -> [String: Any] {
        let o = readObject(Paths.night)
        guard let ts = o["ts"] as? Double, Date().timeIntervalSince1970 - ts < 15 else { return [:] }
        return o
    }

    func handleNight(_ ns: [String: Any], _ now: Date) {
        let n = config.night
        let later = now.addingTimeInterval(300)
        let soon = n.active(at: later) && !isOff(later) && (!n.active(at: now) || isOff(now))
        if soon && !nightWarned { showToast("Night in 5 min.") }
        nightWarned = soon

        let g = Date(timeIntervalSince1970: ns["graceEnd"] as? Double ?? 0)
        let p = Date(timeIntervalSince1970: ns["pausedUntil"] as? Double ?? 0)
        let isNight = ns["active"] as? Bool ?? false
        if isNight && !(ns["enforcing"] as? Bool ?? false) && now >= p && now < g {
            nightClock.time = clock(g.timeIntervalSince(now))
            if nightTicket == nil {
                let left = ns["natural"] as? Bool == true ? ns["left"] as? Int ?? 0 : 0
                closeToasts(); closeSupport()
                nightTicket = cornerPanel(NightTicket(clock: nightClock, to: n.to, left: left, postpone: { [weak self] in self?.nightExtend() }), below: nil, clicks: true)
                log("night ticket")
            }
        } else if nightTicket != nil { closeNight() }
        let id = ns["id"] as? String ?? ""
        if isNight, ns["natural"] as? Bool == false, id != nightToastId, now >= g {
            nightToastId = id
            showToast("Night until " + n.to + ". Apps are asleep.")
        }
    }

    func closeNight() { nightTicket?.close(); nightTicket = nil }

    func nightExtend() {
        Task {
            if let e = await DaemonClient.send("nightExtend") { showToast(e) } else { closeNight() }
        }
    }

    @objc func screensChanged() {
        if !windows.isEmpty, let v = breakView { let old = windows; windows = OverlayWindow.cover(v, fade: false); old.forEach { $0.close() } }
        closeNight(); closeEyeRest()
    }

    // MARK: eye rest, a banner that leaves everything usable

    func showEyeRest() {
        guard breakEnd == nil else { return }
        closeEyeRest()
        let shown = bannerPanels(EyeRestBanner())
        eyeBanners = shown
        log("eye rest")
        announce(EyeRestBanner.title + ". " + EyeRestBanner.advice)
        DispatchQueue.main.asyncAfter(deadline: .now() + prefs.double(forKey: "eyeSeconds")) { [weak self] in
            shown.forEach { $0.close() }
            self?.eyeBanners.removeAll { shown.contains($0) }
        }
    }

    func closeEyeRest() { eyeBanners.forEach { $0.close() }; eyeBanners = [] }

    func announce(_ message: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    // MARK: hint in the top right corner, does not take focus

    func closeToasts() { toasts.forEach { $0.close() }; toasts = [] }

    func showToast(_ message: String) {
        guard let p = cornerPanel(Hint(text: message), below: (toasts.last ?? nightTicket)?.frame.minY, clicks: false) else { return }
        toasts.append(p)
        log("hint: \(message)")
        announce(message)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in p.close(); self?.toasts.removeAll { $0 === p } }
    }
}

private extension MastConfig { var hashKey: Int { encoded()?.hashValue ?? 0 } }
