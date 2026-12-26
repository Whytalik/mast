import MastCore
import SwiftUI

struct MainView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ZStack {
            Ink.ground.ignoresSafeArea()
            Group { if model.saved.setupDone {
                HStack(alignment: .top, spacing: 40) {
                    PassView(model: model, clock: model.clock).frame(width: 236)
                    VStack(alignment: .leading, spacing: Space.l) {
                        TabBar(tab: $model.tab)
                        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        if model.changed || model.error != nil { SaveBar(model: model) }
                    }
                }
                .padding(.init(top: 44, leading: 32, bottom: 32, trailing: 40))
            } else {
                OnboardingView(model: model)
            } }
            .disabled(model.sheet != nil).accessibilityHidden(model.sheet != nil)
            if let s = model.sheet { PinSheet(model: model, mode: s) }
        }
        .ignoresSafeArea()
        .frame(minWidth: 860, minHeight: 600)
        .preferredColorScheme(.dark)
    }
    @ViewBuilder private var content: some View {
        switch model.tab {
        case .overview: OverviewView(model: model)
        case .sites: SitesView(model: model)
        case .night: NightView(model: model)
        case .settings: SettingsView(model: model)
        }
    }
}

struct TabBar: View {
    @Binding var tab: Tab
    var body: some View {
        HStack(spacing: Space.l) {
            ForEach(Array(Tab.allCases.enumerated()), id: \.element) { i, t in
                Button { tab = t } label: {
                    HStack(spacing: 7) {
                        Image(systemName: t.icon).font(.system(size: 13)).foregroundStyle(tab == t ? Ink.signal : Ink.soft).accessibilityHidden(true)
                        Text(t.rawValue).font(Face.text(14, strong: tab == t))
                    }
                        .foregroundStyle(tab == t ? Ink.text : Ink.soft).frame(height: 30)
                        .overlay(alignment: .bottom) { Capsule().fill(tab == t ? Ink.signal : .clear).frame(height: 2) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Sections")
    }
}

struct Countdown: View {
    @ObservedObject var clock: PassClock
    var size: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(clock.time).font(Face.figure(clock.time.count > 5 ? size * 0.7 : size)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(Ink.text)
            Text(clock.caption).font(Face.text()).foregroundStyle(Ink.soft)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Ink.line)
                    Capsule().fill(Ink.signal).frame(width: g.size.width * clock.progress)
                }
            }
            .frame(height: 3).padding(.top, Space.m).accessibilityHidden(true)
            if let call = clock.call {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: "phone.fill").font(.system(size: 12)).foregroundStyle(Ink.signal).frame(width: 16).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(call).foregroundStyle(Ink.text)
                        if clock.callWaits { Text("The break will wait").font(Face.text(12)).foregroundStyle(Ink.soft) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .font(Face.text()).padding(.top, Space.m).accessibilityElement(children: .combine)
            }
        }
    }
}

struct PassView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var clock: PassClock
    private let tear: CGFloat = 78
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Countdown(clock: clock, size: 84)
            Spacer()
            VStack(spacing: Space.s) {
                fact("timer", "Work", "\(model.saved.work) min")
                fact("cup.and.saucer", "Break", "\(model.saved.rest) min")
                fact("checkmark", "Breaks today", "\(model.doneToday)")
                fact("lock", "PIN", model.pinSet ? "On" : "Off")
            }
            .padding(.bottom, Space.m)
            // "Block again" lies where "Day off" was, which only asks: a double click never spends an unblock
            VStack(spacing: Space.s) {
                if model.offUntil != nil {
                    Button { Task { await model.blockAgain() } } label: { Text("Block again").frame(maxWidth: .infinity) }.disabled(model.busy)
                } else {
                    Button { if model.locked { model.sheet = .disable } else { Task { _ = await model.disableBlocking() } } } label: {
                        Text(model.unblocksLeft > 0 ? "Unblock 1 h (\(model.unblocksLeft) left)" : "No unblocks left").lineLimit(1).frame(maxWidth: .infinity)
                    }
                    .disabled(model.unblocksLeft == 0 || model.busy)
                    .accessibilityLabel(model.unblocksLeft > 0 ? "Unblock everything for 1 hour, \(model.unblocksLeft) left today" : "No unblocks left today")
                    Button { model.sheet = .dayOff } label: { Text("Day off (\(model.daysOffLeft) left)").lineLimit(1).frame(maxWidth: .infinity) }
                        .disabled(model.daysOffLeft == 0 || model.busy)
                        .accessibilityLabel("Day off, \(model.daysOffLeft) left this year")
                }
            }
            .buttonStyle(PlainButton()).padding(.bottom, Space.m)
            Button { model.takeBreak() } label: { Text("Take a break now").frame(maxWidth: .infinity) }
                .buttonStyle(PlainButton()).frame(height: tear)
        }
        .padding(.horizontal, 20).padding(.top, 14)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(PassShape(tear: tear).fill(Ink.raised))
        .overlay(alignment: .bottom) { TearLine().padding(.horizontal, 14).padding(.bottom, tear) }
    }
    private func fact(_ icon: String, _ name: String, _ value: String) -> some View {
        HStack(spacing: 9) { Image(systemName: icon).font(.system(size: 12)).foregroundStyle(Ink.soft).frame(width: 16).accessibilityHidden(true); Text(name).foregroundStyle(Ink.soft); Spacer(); Text(value).foregroundStyle(Ink.text) }
            .font(Face.text()).accessibilityElement(children: .combine)
    }
}

struct SaveBar: View {
    @ObservedObject var model: AppModel
    var body: some View {
        HStack(spacing: Space.m) {
            Text(model.error ?? "Changes are not saved yet").font(Face.text(strong: true))
                .foregroundStyle(model.error == nil ? Ink.text : Ink.stop)
            Spacer()
            if model.changed {
                Button("Discard") { model.draft = model.saved; model.error = nil }.buttonStyle(PlainButton())
                Button(model.busy ? "Saving…" : "Save") { Task { await model.save() } }
                    .buttonStyle(PlainButton(role: .main)).keyboardShortcut("s", modifiers: .command).disabled(model.busy)
            } else {
                Button("OK") { model.error = nil }.buttonStyle(PlainButton())
            }
        }
    }
}

struct LockLine: View {
    @ObservedObject var model: AppModel
    private func line(_ text: String) -> some View {
        HStack(spacing: Space.m) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(Ink.stop).accessibilityHidden(true)
            Text(text).font(Face.text(strong: true)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
    }
    var body: some View {
        if model.serviceDown { line("The Mast service is not running, so limits may not hold. Install Mast again.").padding(.bottom, Space.s) }
        if model.pinExpected && !model.pinSet {
            HStack {
                line("There is no PIN yet, so anyone can change the limits.")
                Button("Set a PIN") { model.sheet = .create }.buttonStyle(PlainButton())
            }
            .padding(.bottom, Space.s)
        }
        if model.locked {
            HStack(spacing: Space.m) {
                Image(systemName: "lock.fill").foregroundStyle(Ink.signal)
                Text("Changes need the PIN.").font(Face.text(strong: true)).foregroundStyle(Ink.text)
                Spacer()
                Button("Enter PIN") { model.sheet = .enter }.buttonStyle(PlainButton())
            }
            .padding(.bottom, Space.s)
        }
    }
}

struct Card<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        content.padding(.horizontal, 18).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.pass).fill(Ink.raised))
    }
}

struct Panel<C: View>: View {
    @ViewBuilder var content: C
    var body: some View { Card { VStack(alignment: .leading, spacing: Space.m) { content }.padding(.vertical, 16) } }
}

struct Heading: View {
    var text: String, note: String?
    init(_ t: String, _ n: String? = nil) { text = t; note = n }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text).font(Face.text(15, strong: true)).foregroundStyle(Ink.text).accessibilityAddTraits(.isHeader)
            if let note { Text(note).font(Face.text()).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
