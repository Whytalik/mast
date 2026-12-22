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
    let sample = MastConfig(adult: true, groups: [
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
    let c = OverlayClock(); c.time = "10:00"
    shot("break", NSSize(width: 1440, height: 900), BreakScreen(clock: c, exercise: exercises[4], back: "14:33", postponeLeft: 2, postpone: {}))
    let n = OverlayClock(); n.time = "1:00"
    shot("night-ticket", NSSize(width: 360, height: 130), NightTicket(clock: n, to: "06:00", left: 2, postpone: {}))
    shot("hint", NSSize(width: 420, height: 90), Hint(text: "Break in 5 min"))
    shot("menu", NSSize(width: 332, height: 380), MenuPanelView(model: model(.overview), takeBreak: {}, open: {}))
    shot("icons", NSSize(width: 290, height: 180), IconGrid(chosen: "film") { _ in })
    // the picture GitHub shows when the repository is linked; 1280 x 640 on a Retina display
    shot("social-preview", NSSize(width: 640, height: 320), HStack(spacing: 28) {
        AppIcon().scaleEffect(230 / 1024).frame(width: 130, height: 230)
        VStack(alignment: .leading, spacing: 8) {
            Text("Mast").font(.system(size: 60, weight: .semibold)).foregroundStyle(Ink.text)
            Text("Breaks, blocked sites and a quiet night\nthat hold when you do not.").font(.system(size: 19)).foregroundStyle(Ink.soft).lineSpacing(4)
            Rectangle().fill(Ink.signal).frame(width: 64, height: 3).padding(.top, 8)
        }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Ink.ground))
    shot("icon", NSSize(width: 1024, height: 1024), AppIcon())
    UserDefaults.standard.set(kept, forKey: "tab")
}
