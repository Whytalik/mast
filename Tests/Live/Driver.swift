// Drives the real app with real events. scripts/test-app.sh compiles it into a copy; it is never part of Mast.
// Clicks go to fixed points of the 960 x 640 window: after a layout change update the points here.
import AppKit
import MastCore
import SwiftUI

@MainActor func drive(_ app: App, _ scenario: String) {
    let out = Paths.sandbox! + "/shots"
    try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    func check(_ name: String, _ ok: Bool) { print(ok ? "ok   " : "FAIL ", "\(scenario): \(name)"); fflush(stdout) }
    func nap(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    func until(_ s: Double, _ f: () -> Bool) async -> Bool { for _ in 0..<Int(s * 10) { if f() { return true }; await nap(0.1) }; return f() }
    func click(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat) async {
        for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            w.sendEvent(NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: w.contentView!.bounds.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            await nap(0.05)
        }
        await nap(0.45)
    }
    func shot(_ w: NSWindow, _ name: String) {
        let v = w.contentView!
        guard let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: r)
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    }
    func stub(_ w: NSWindow) async { let b = w.contentView!.bounds; await click(w, b.midX + 270, b.midY + 135) }
    func front(_ w: NSWindow) async { for _ in 0..<10 where !(NSApp.isActive && w.isKeyWindow) { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); await nap(0.3) } }
    func times(_ s: String) -> Int { ((try? String(contentsOfFile: Paths.log, encoding: .utf8)) ?? "").components(separatedBy: s).count - 1 }
    func said(_ s: String) -> Bool { times(s) > 0 }

    // The person at the Mac may click while this runs. Their clicks must not get in: an app picked by them would really be closed.
    let shield = Timer(timeInterval: 0.02, repeats: true) { _ in MainActor.assumeIsolated { NSApp.windows.forEach { $0.ignoresMouseEvents = true } } }
    RunLoop.main.add(shield, forMode: .common)

    func window() async {
        let m = app.model
        guard await until(5, { app.window != nil }), let w = app.window else { return check("window opens", false) }
        await nap(0.5)
        await click(w, 445, 60); check("Blocks tab opens", m.tab == .sites)
        await click(w, 600, 123); shot(w, "group")
        let was = m.draft.groups[0].enabled
        await click(w, 696, 176); check("switch in the open group", m.draft.groups[0].enabled != was)
        var pop: NSWindow?
        for _ in 0..<4 where pop == nil {
            await front(w); await click(w, 420, 183)
            pop = NSApp.windows.first { $0 !== w && $0.isVisible && String(describing: type(of: $0)).contains("Popover") }
        }
        if pop == nil { print("no popover; front:", NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-", "active:", NSApp.isActive, "key:", w.isKeyWindow, "open windows:", NSApp.windows.filter(\.isVisible).map { String(describing: type(of: $0)) }) }
        if let pop { let b = pop.contentView!.bounds; await click(pop, b.midX, b.midY - 19) }
        check("icon chosen", m.draft.groups[0].icon != nil); shot(w, "unsaved")
        await click(w, 889, 592)
        check("Save button writes through the daemon", await until(5) { !m.changed && m.error == nil && m.saved.groups[0].icon != nil })

        var chooser = false
        let t = Timer(timeInterval: 1, repeats: false) { _ in MainActor.assumeIsolated { chooser = NSApp.modalWindow != nil; NSApp.abortModal() } }
        RunLoop.main.add(t, forMode: .common)
        AppList.pick(into: Binding(get: { m.draft.groups[0].apps }, set: { m.draft.groups[0].apps = $0 })) { _ in }
        check("app chooser opens and closes", chooser && m.draft.groups[0].apps.isEmpty)
        NSApp.windows.filter { $0 is NSOpenPanel }.forEach { $0.close() }
        w.close(); await nap(0.4)

        app.togglePanel(); await nap(0.5)
        guard let p = app.panel else { return check("menu bar panel opens", false) }
        check("menu bar panel opens", p.isVisible); shot(p, "panel")
        p.cancelOperation(nil); check("Escape closes the panel", !p.isVisible); await nap(0.5)
        for _ in 0..<4 where app.window == nil {
            if app.panel?.isVisible != true { app.togglePanel(); await nap(0.5) }
            if let q = app.panel, q.isVisible { await click(q, 215, q.contentView!.bounds.height - 33) } else { await nap(0.5) }
        }
        check("Open Mast on the panel opens the window", app.window != nil)
        app.window?.close()

        let kept = app.due, front = NSWorkspace.shared.frontmostApplication
        app.prefs.set(true, forKey: "eyeRest"); app.prefs.set(5, forKey: "eyeSeconds")
        app.due = Date().addingTimeInterval(1500); app.eyes = EyeRest(since: Date().timeIntervalSince1970 - 1200)
        let came = await until(4) { app.eyeBanners.count == NSScreen.screens.count }
        if let b = app.eyeBanners.first { shot(b, "eye-rest") }
        check("eye rest on every screen, without taking the focus", came && app.eyeBanners.allSatisfy { $0.isVisible && !$0.isKeyWindow } && NSWorkspace.shared.frontmostApplication == front)
        check("and it goes away by itself", await until(8) { app.eyeBanners.isEmpty })
        func call() { _ = app.calls.update(microphone: ["us.zoom.xos"], sound: [], camera: false, now: Date().timeIntervalSince1970) }
        app.prefs.set(30, forKey: "eyeSeconds"); app.prefs.set(false, forKey: "deferCalls")
        call(); _ = await until(5) { app.inCall }
        app.eyes = EyeRest(since: Date().timeIntervalSince1970 - 1200); await nap(2.5)
        check("no eye rest during a call, also when breaks do not wait", app.inCall && app.eyeBanners.isEmpty)
        app.calls = CallTracker(); check("it comes after the call", await until(6) { !app.inCall && !app.eyeBanners.isEmpty })
        call(); check("and goes when a call begins", await until(5) { app.inCall && app.eyeBanners.isEmpty })
        app.calls = CallTracker(); _ = await until(5) { !app.inCall }
        for k in ["eyeRest", "eyeSeconds", "deferCalls"] { app.prefs.removeObject(forKey: k) }
        app.due = kept

        app.start(600); await nap(0.8)
        check("break on every screen", app.windows.count == NSScreen.screens.count)
        NSApp.hide(nil)
        for b in app.windows {
            b.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: b.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!)
            b.cancelOperation(nil); b.performClose(nil)
        }
        await nap(0.4); check("hiding Mast or Escape does not end the break", app.windows.allSatisfy(\.isVisible))
        let before = app.windows
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp); await nap(0.3)
        check("displays changed: covered again", app.windows.count == NSScreen.screens.count && app.windows.allSatisfy(\.isVisible) && before.allSatisfy { !$0.isVisible })
        if let b = app.windows.first { shot(b, "break"); await stub(b) }
        check("first postponement", app.breakEnd == nil && abs(app.due.timeIntervalSinceNow - 300) < 3)
        app.start(600); await nap(0.8); if let b = app.windows.first { await stub(b) }
        check("second postponement", app.breakEnd == nil)
        app.start(600); await nap(0.8); if let b = app.windows.first { await stub(b) }
        check("no third postponement", app.breakEnd != nil)
        app.breakEnd = Date()
        check("finished break is counted", await until(4) { app.doneToday == 1 && app.breakEnd == nil })

        app.openWindow(); await nap(0.8)
        guard let o = app.window else { return check("window opens again", false) }
        app.showEyeRest(); let shown = !app.eyeBanners.isEmpty
        await click(o, 150, 463); check("unblocking works without a PIN", await until(5) { m.offUntil != nil && !m.busy && m.unblocksLeft == 2 })
        check("unblocking ends eye rest", await until(4) { shown && app.eyeBanners.isEmpty })
        await nap(1.2); shot(o, "off"); let end = m.offUntil
        await click(o, 150, 463); await nap(1.5); check("a second click changes nothing", m.offUntil == end && m.error == nil && m.unblocksLeft == 2)
        m.showOff([:]); check("the unblock lasts while the service is silent, as after sleep", m.offUntil == end)
        app.due = Date(); await nap(2.2)
        check("no break in the open hour", app.breakEnd == nil && app.due > Date())
        app.due = Date().addingTimeInterval(600); await nap(3.2)
        check("the countdown stands still meanwhile", abs(app.due.timeIntervalSinceNow - 600) < 2)
        await click(o, 150, 501); check("Block again closes everything", await until(5) { m.offUntil == nil && !m.busy && m.unblocksLeft == 2 })
        await nap(1.2); check("and the countdown goes on", app.due.timeIntervalSinceNow < 601 && app.due.timeIntervalSinceNow > 590)
        await click(o, 150, 501); check("a day off asks first", m.sheet == .dayOff && m.offUntil == nil)
        await click(o, 480, 341); check("day off until 04:00", await until(5) { m.sheet == nil && m.daysOffLeft == 4 && m.offUntil.map(hhmm) == "04:00" })
        await click(o, 150, 501); _ = await until(5) { m.offUntil == nil && !m.busy }
        m.tab = .settings; await nap(0.6); await click(o, 469, 482); await click(o, 590, 482)
        check("a new limit waits for the next day", await until(5) { m.nextLimit == 4 && m.unblockLimit == 3 }); shot(o, "limit")
        func enter(_ s: String) async {
            for k in s + "K" {
                let i = "123456789<0K".firstIndex(of: k)!.utf16Offset(in: "123456789<0K")
                await click(o, 408 + 72 * CGFloat(i % 3), top + 48 * CGFloat(i / 3))
            }
        }
        var top: CGFloat = 0
        m.tab = .overview; m.sheet = .create; await nap(0.8); top = 280
        await enter("1234"); await nap(0.3); await enter("1234")
        let set = await until(5) { m.sheet == .pair && !m.busy }; await nap(0.5); shot(o, "offer")
        check("the first PIN offers to pair a phone, without asking for it again", set && m.pinSet && !m.locked)
        await click(o, 480, 474); check("Not now locks the settings", m.sheet == nil && m.locked); shot(o, "locked")
        await click(o, 150, 463); await click(o, 150, 501)
        check("no way to unblock while the PIN locks", set && m.locked && m.sheet == nil && m.offUntil == nil && m.error == nil)

        _ = await m.unlock("1234"); m.draft.work = 77
        m.touched = Date().addingTimeInterval(-118); await nap(0.3); let still = !m.locked
        let shut = await until(5) { m.locked && !m.changed }; check("two minutes without a click lock it again", still && shut)
        _ = await m.unlock("1234"); m.sheet = .pair; m.touched = Date().addingTimeInterval(-300); await nap(1.5)
        check("pairing has more time", !m.locked && m.sheet == .pair); m.sheet = nil

        let secret = Data("12345678901234567890".utf8)
        let paired = await m.pairPhone(secret, PhoneCode.code(secret, step: PhoneCode.step(at: Date()))); check("a phone is paired", paired && m.phone); m.lock()
        m.sheet = .forgot; await nap(0.8); shot(o, "forgot"); top = 257
        await enter(PhoneCode.code(secret, step: PhoneCode.step(at: Date()) + 1)); _ = await until(5) { !m.busy }; await nap(0.5); shot(o, "new-pin"); top = 280
        await enter("5678"); await nap(0.3); await enter("5678")
        let done = await until(5) { m.sheet == nil && !m.busy }; check("a forgotten PIN is set anew with the phone's code", done && m.locked)
        check("the new PIN works", await m.unlock("5678"))
    }

    // Mast's own window is open: then macOS keeps its ordinary windows out of another app's full screen
    func full() async {
        guard await until(5, { app.window != nil }) else { return check("window opens", false) }
        func onScreen() -> [[String: Any]] { (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? [] }
        let c = NSWorkspace.OpenConfiguration(); c.arguments = [Paths.sandbox! + "/demo-state", "full"]
        let demo = try? await NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: ProcessInfo.processInfo.environment["DEMO"]!), configuration: c)
        func inFront() -> Bool { onScreen().contains { $0["kCGWindowOwnerPID"] as? Int32 == demo?.processIdentifier && ($0["kCGWindowBounds"] as? [String: Double])?["Width"] == NSScreen.main.map { Double($0.frame.width) } } }
        check("another app is in full screen", await until(8, inFront)); await nap(1)
        app.start(600); await nap(1)
        let covers = Set(app.windows.map(\.windowNumber))
        check("a break covers an app in full screen", inFront() && covers.isSubset(of: Set(onScreen().compactMap { $0["kCGWindowNumber"] as? Int })) && app.windows.contains(where: \.isKeyWindow))
        app.finish(next: nil); demo?.forceTerminate()
    }

    func access() async {
        let m = app.model
        guard await until(5, { app.window != nil }), let w = app.window else { return check("window opens", false) }
        struct Item: Sendable { var role: String, name: String, value: String, subrole = "" }
        @Sendable func get(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
        @Sendable func item(_ e: AXUIElement) -> Item {
            let name = ["AXDescription", "AXTitle"].compactMap { get(e, $0) as? String }.first { !$0.isEmpty } ?? ""
            return Item(role: get(e, "AXRole") as? String ?? "", name: name, value: get(e, "AXValue").map { "\($0)" } ?? "", subrole: get(e, "AXSubrole") as? String ?? "")
        }
        @Sendable func tree(_ e: AXUIElement, _ depth: Int = 0) -> [Item] {
            guard depth < 40 else { return [] }
            return [item(e)] + ((get(e, "AXChildren") as? [AXUIElement]) ?? []).flatMap { tree($0, depth + 1) }
        }
        let me = AXUIElementCreateApplication(getpid())
        func everything() async -> [Item] { await Task.detached { ((get(me, "AXWindows") as? [AXUIElement]) ?? []).flatMap { tree($0) } }.value }
        func focus() async -> String { await Task.detached {
            guard let v = get(me, "AXFocusedUIElement") else { return "" }
            let e = v as! AXUIElement, i = item(e); var p = CGPoint.zero
            if let a = get(e, "AXPosition") { AXValueGetValue(a as! AXValue, .cgPoint, &p) }
            return "\(i.role) \(i.name) \(Int(p.x)),\(Int(p.y))"
        }.value }
        let controls: Set<String> = ["AXButton", "AXCheckBox", "AXRadioButton", "AXIncrementor", "AXSlider", "AXPopUpButton", "AXSwitch", "AXTextField"]
        for t in Tab.allCases {
            m.tab = t; await nap(0.5)
            if t == .sites { await click(w, 600, 123) }
            let found = await everything()
            let c = found.filter { controls.contains($0.role) && !["AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton"].contains($0.subrole) }, bad = c.filter(\.name.isEmpty)
            print(c.map { "\($0.role.dropFirst(2)): \($0.name) [\($0.value.prefix(30))]" }.joined(separator: " | "))
            print("\(t.rawValue): \(found.count) elements, \(c.count) controls, without a name: \(bad.map(\.role))")
            check("\(t.rawValue): every control has a name", c.count >= 5 && bad.isEmpty)
        }
        await front(w)
        m.draft.night.enabled = true; m.tab = .night; await nap(0.5)
        func press(_ code: UInt16, _ c: String) async {
            for t in [NSEvent.EventType.keyDown, .keyUp] {
                NSApp.postEvent(NSEvent.keyEvent(with: t, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code)!, atStart: false)
            }
            await nap(0.15)
        }
        await press(48, "\t"); let first = await focus(), before = m.draft.night
        await press(124, String(UnicodeScalar(NSRightArrowFunctionKey)!))
        await press(48, "\t"); let second = await focus()
        shot(w, "tab-key"); print("focus:", first, "then", second)
        check("Tab goes through the handles", first.contains("Start") && second.contains("End"))
        check("arrow keys move a handle", m.draft.night != before)
    }

    func apps() async {
        let m = app.model, demo = URL(fileURLWithPath: ProcessInfo.processInfo.environment["DEMO"]!), id = "test.mast.Live"
        let note = Paths.sandbox! + "/demo-state"
        func it() -> NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: id).first }
        func stopped() -> Bool {
            var i = proc_bsdinfo(); let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard let p = it()?.processIdentifier, proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &i, size) == size else { return false }
            return i.pbi_status == UInt32(SSTOP)
        }
        func onScreen() -> Int {
            guard let p = it()?.processIdentifier else { return 0 }
            return ((CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []).filter { $0["kCGWindowOwnerPID"] as? Int32 == p }.count
        }
        func open(_ front: Bool) { let c = NSWorkspace.OpenConfiguration(); c.activates = front; c.arguments = [note]; NSWorkspace.shared.openApplication(at: demo, configuration: c) }
        func close(_ on: Bool) async { m.draft.groups[0].enabled = on; await m.save() }
        app.window?.close()
        open(false); check("stand-in app runs", await until(8) { onScreen() == 1 })
        AppList.add([demo, URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")],
                    into: Binding(get: { m.draft.groups[0].apps }, set: { m.draft.groups[0].apps = $0 })) { m.error = $0 }
        guard m.draft.groups[0].apps.map(\.id) == [id] else { return check("only the stand-in is listed", false) }
        check("Finder refused", m.error?.contains("Finder") == true)
        m.error = nil; m.draft.groups[0].allow = []
        let start = Date().addingTimeInterval(95)
        m.draft.night = NightConfig(enabled: true, from: hhmm(start), to: hhmm(start.addingTimeInterval(3600)), apps: [ListedApp(id: id, name: "Demo")])
        await close(true); check("saved", m.error == nil && !m.changed)
        check("warning first", await until(4) { said("Demo: asleep in 1 min") }); check("still usable for a while", !stopped() && onScreen() == 1)
        let pid = it()?.processIdentifier
        check("then asleep", await until(18, stopped)); check("not closed", it()?.processIdentifier == pid); check("its window is hidden", onScreen() == 0)
        open(true); await nap(1); print("front after opening:", NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-", "asleep:", app.asleep, "active:", app.active)
        check("opened from outside: says until when", await until(5) { said("Demo is asleep") })
        await nap(0.8); check("opened from outside: does not stay in front", NSWorkspace.shared.frontmostApplication?.bundleIdentifier != id && onScreen() == 0)
        await close(false); check("group opens: awake", await until(6) { !stopped() })
        let text = { (try? String(contentsOfFile: note, encoding: .utf8)) ?? "" }, was = text()
        check("unsaved text is still there", await until(4) { text() != was && text().contains("unsaved text") })
        check("night announced", said("Night in"))
        it()?.forceTerminate(); await close(true); await nap(11)
        let told = times("Demo is asleep")
        open(false); let answered = await until(10) { times("Demo is asleep") > told }
        check("opened while closed: refused with a hint", await until(4) { it() == nil } && answered)
        check("night ticket", await until(100) { app.nightTicket != nil }); await nap(0.8)
        if let w = app.nightTicket {
            shot(w, "night"); let b = w.contentView!.bounds
            check("night ticket leaves the screen free", b.width < 400 && b.height < 200 && w.frame.maxX <= w.screen!.frame.maxX)
            await click(w, b.maxX - 80, b.maxY - 32)
        }
        check("night postponed", await until(6) { app.nightTicket == nil })
        check("one postponement left", app.nightStatus()["left"] as? Int == 1)
    }

    Task {
        await nap(1)
        switch scenario { case "window": await window(); case "access": await access(); case "full": await full(); default: await apps() }
        exit(0)
    }
}
