// `mast --render <folder>`: every screen as a PNG with sample data, for checking the look and for the README.
import AppKit
import MastCore
import SwiftUI

@MainActor func renderScreens(to folder: String) {
    try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    func shot<V: View>(_ name: String, _ size: NSSize, _ view: V) {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.isOpaque = false; w.backgroundColor = .clear
        w.appearance = NSAppearance(named: .darkAqua); w.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder + "/" + name + ".png"))
        w.close()
    }
    let apps = [("Safari", "com.apple.Safari"), ("Google Chrome", "com.google.Chrome"), ("Firefox", "org.mozilla.firefox"), ("Mail", "com.apple.mail"), ("Music", "com.apple.Music")]
    let sample = MastConfig(adult: true, adultSites: ["example.com"], groups: [
        SiteGroup(name: "YouTube", domains: ["youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be"], apps: [ListedApp(id: "com.apple.TV", name: "TV")], allow: ["free", "12:00-13:00"]),
        SiteGroup(name: "Instagram", domains: ["instagram.com", "i.instagram.com"], apps: [ListedApp(id: "com.hnc.Discord", name: "Discord"), ListedApp(id: "ru.keepcoder.Telegram", name: "Telegram")]), SiteGroup(name: CommandLine.arguments.contains("--cyrillic") ? "Серіали й фільми" : "Movies & TV", domains: ["netflix.com"], allow: ["free"])],
        night: NightConfig(enabled: true, apps: apps.map { ListedApp(id: $0.1, name: $0.0) }))
    let noon = Calendar.current.date(bySettingHour: 13, minute: 59, second: 20, of: Date())!
    func model(_ tab: Tab, pin: Bool = false) -> AppModel {
        let m = AppModel()
        m.saved = sample; m.draft = sample; m.tab = tab; m.pinSet = pin; m.doneToday = 3
        m.clock.time = "23:40"; m.clock.progress = 0.53
        m.events = boardEvents(sample, now: noon, due: noon.addingTimeInterval(1420))
        for (i, n) in [4, 6, 5, 3, 7, 2, 3].enumerated() { m.history[dayKey(Date().addingTimeInterval(Double(i + 1 - weekday(Date())) * 86400))] = n }
        return m
    }
    let kept = UserDefaults.standard.string(forKey: "tab")
    let size = NSSize(width: 960, height: 640)
    shot("overview", size, MainView(model: model(.overview, pin: true)))
    let talk = model(.overview); talk.clock.call = "On a call in Google Chrome"
    shot("call", size, MainView(model: talk))
    let off = model(.overview); off.offUntil = noon.addingTimeInterval(3600)
    off.events = boardEvents(sample, now: noon, due: noon.addingTimeInterval(6600), offUntil: off.offUntil)
    off.clock.time = "14:59"; off.clock.caption = "is when limits are back"; off.clock.progress = 0
    shot("off", size, MainView(model: off))
    shot("menu-off", NSSize(width: 332, height: 440), MenuPanelView(model: off, takeBreak: {}, open: {}))
    let spent = model(.overview); spent.unblocksLeft = 0; spent.daysOffLeft = 0; spent.clock.call = "On a call in Google Chrome"
    shot("spent-small", NSSize(width: 860, height: 600), MainView(model: spent))
    let holiday = model(.overview); holiday.sheet = .dayOff
    shot("day-off", size, MainView(model: holiday))
    shot("menu-call", NSSize(width: 332, height: 440), MenuPanelView(model: talk, takeBreak: {}, open: {}))
    shot("sites", NSSize(width: 700, height: 760), HStack { SitesView(model: model(.sites), open: [0]).frame(width: 612) }.padding(.vertical, 24).frame(maxWidth: .infinity).background(Ink.ground))
    shot("night", size, MainView(model: model(.night)))
    shot("settings", size, MainView(model: model(.settings, pin: true)))
    let small = NSSize(width: 860, height: 600)
    shot("overview-small", small, MainView(model: model(.overview)))
    let edited = model(.sites); edited.draft.groups[0].name = "Video"
    shot("blocks", size, MainView(model: model(.sites)))
    shot("sites-unsaved", small, MainView(model: edited))
    for i in 0..<3 {
        let m = model(.overview); m.saved.setupDone = false; m.draft.setupDone = false
        shot("setup-\(i + 1)", size, ZStack { Ink.ground; OnboardingView(model: m, step: i) })
    }
    let p = model(.settings, pin: true); p.sheet = .enter
    shot("pin", size, MainView(model: p))
    let pair = model(.settings, pin: true); pair.sessionPin = "1234"
    shot("settings-pin", NSSize(width: 960, height: 1100), MainView(model: pair))
    shot("settings-no-pin", NSSize(width: 960, height: 1100), MainView(model: model(.settings)))
    pair.sheet = .pair; shot("pair", small, MainView(model: pair))
    let lost = model(.settings, pin: true); lost.phone = true; lost.sheet = .forgot
    shot("forgot", size, MainView(model: lost))
    let q = model(.overview, pin: true); q.sessionPin = "1234"
    shot("overview-unlocked", size, MainView(model: q))
    let c = OverlayClock(); c.time = "10:00"
    shot("break", NSSize(width: 1440, height: 900), BreakScreen(clock: c, exercise: exercises[4], back: "14:33", postponeLeft: 2, postpone: {}))
    let n = OverlayClock(); n.time = "1:00"
    shot("night-ticket", NSSize(width: 360, height: 130), NightTicket(clock: n, to: "06:00", left: 2, postpone: {}))
    shot("support", NSSize(width: 420, height: 160), SupportTicket(breaks: 48, close: {}, never: {}))
    let later = model(.settings); later.nextLimit = 5
    shot("settings-limit", NSSize(width: 960, height: 1100), MainView(model: later))
    shot("settings-end", NSSize(width: 960, height: 1100), MainView(model: model(.settings)))
    shot("eye-rest", NSSize(width: 1440, height: 900), EyeRestBanner().frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.screen))
    let eyes = UserDefaults.standard.object(forKey: "eyeRest")
    UserDefaults.standard.set(true, forKey: "eyeRest")
    shot("settings-eyes", NSSize(width: 960, height: 1500), MainView(model: model(.settings)))
    UserDefaults.standard.set(eyes, forKey: "eyeRest")
    shot("hint", NSSize(width: 420, height: 90), Hint(text: "Break in 5 min"))
    shot("menu", NSSize(width: 332, height: 380), MenuPanelView(model: model(.overview), takeBreak: {}, open: {}))
    shot("icons", NSSize(width: 290, height: 180), IconGrid(chosen: "film") { _ in })
    shot("social-preview", NSSize(width: 640, height: 320), HStack(spacing: 28) {
        AppIcon().scaleEffect(230 / 1024).frame(width: 130, height: 230)
        VStack(alignment: .leading, spacing: 8) {
            Text("Mast").font(.system(size: 60, weight: .semibold)).foregroundStyle(Ink.text)
            Text("Breaks, blocked sites and a quiet night\nthat hold when you do not.").font(.system(size: 19)).foregroundStyle(Ink.soft).lineSpacing(4)
            Rectangle().fill(Ink.signal).frame(width: 64, height: 3).padding(.top, 8)
        }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.ground))
    shot("icon", NSSize(width: 1024, height: 1024), AppIcon())

    let page = NSSize(width: 1120, height: 780)
    func window(_ v: some View) -> some View { v.frame(width: 960, height: 640).modifier(WindowFrame()) }
    func opened(_ t: Tab) -> AppModel { let m = model(t, pin: true); m.sessionPin = "0000"; return m }
    let talking = model(.overview, pin: true); talking.clock.call = "On a call in Google Chrome"
    shot("readme-overview", page, Backdrop { window(MainView(model: talking)) })
    shot("readme-blocks", page, Backdrop { window(MainView(model: opened(.sites))) })
    shot("readme-night", page, Backdrop { window(MainView(model: opened(.night))) })
    shot("readme-break", page, BreakScreen(clock: c, exercise: exercises[4], back: "14:33", postponeLeft: 2, postpone: {}))
    shot("readme-ticket-break", NSSize(width: 1120, height: 520), BreakScreen(clock: c, exercise: exercises[4], back: "14:33", postponeLeft: 2, postpone: {}))
    shot("readme-group", NSSize(width: 860, height: 860), Backdrop {
        HStack(alignment: .top) { SitesView(model: model(.sites), open: [0]).frame(width: 612) }.padding(28).frame(height: 718).background(Ink.ground).modifier(WindowFrame(buttons: false)) })
    shot("readme-setup", page, Backdrop {
        let m = model(.overview); m.saved.setupDone = false; m.draft.setupDone = false
        return window(ZStack { Ink.ground; OnboardingView(model: m, step: 1) }) })
    let tile = NSSize(width: 400, height: 480), locked = model(.settings, pin: true)
    shot("readme-menu", tile, Backdrop { MenuPanelView(model: talking, takeBreak: {}, open: {}).scaleEffect(0.95) })
    shot("readme-ticket", tile, Backdrop { NightTicket(clock: n, to: "06:00", left: 2, postpone: {}).frame(width: 360, height: 130) })
    shot("readme-pin", tile, Backdrop { PinSheet(model: locked, mode: .enter).frame(width: 290, height: 428).clipShape(RoundedRectangle(cornerRadius: Radius.pass)) })
    UserDefaults.standard.set(kept, forKey: "tab")
}

private struct Backdrop<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x33445C), Color(hex: 0x1C2635)], startPoint: .top, endPoint: .bottom)
            content
        }
    }
}

private struct WindowFrame: ViewModifier {
    var buttons = true
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                if buttons { HStack(spacing: 8) { ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { Circle().fill(Color(hex: $0)).frame(width: 12, height: 12) } }.padding(12) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.14)))
            .shadow(color: .black.opacity(0.45), radius: 24, y: 14)
    }
}
