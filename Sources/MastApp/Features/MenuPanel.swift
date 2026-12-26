import AppKit
import SwiftUI

struct MenuPanelView: View {
    @ObservedObject var model: AppModel
    var takeBreak: () -> Void
    var open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.saved.setupDone {
                Countdown(clock: model.clock, size: 58)
                VStack(spacing: 0) {
                    ForEach(model.events.prefix(4)) { e in
                        HStack(spacing: 0) {
                            Image(systemName: e.icon).font(.system(size: 13)).foregroundStyle(e.tint).frame(width: 28, alignment: .leading).accessibilityHidden(true)
                            Text(hhmm(e.date)).font(Face.figure(18)).foregroundStyle(e.tint).frame(width: 52, alignment: .leading)
                            Text(e.title).font(Face.text()).foregroundStyle(Ink.text).lineLimit(1)
                            Spacer(minLength: Space.s)
                            if e.kind == .open || e.kind == .close { Text(e.detail).font(Face.text(12)).foregroundStyle(Ink.soft) }
                        }
                        .frame(height: 34)
                        .overlay(alignment: .top) { Hairline() }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 18)
                if model.offUntil != nil {
                    Button { Task { await model.blockAgain() } } label: { Text("Block again").frame(maxWidth: .infinity) }
                        .buttonStyle(PlainButton()).disabled(model.busy).padding(.top, 12)
                }
                HStack(spacing: Space.s) {
                    Button(action: takeBreak) { Text("Take a break").lineLimit(1).frame(maxWidth: .infinity) }
                    Button(action: open) { Text("Open Mast").lineLimit(1).frame(maxWidth: .infinity) }
                }
                .buttonStyle(PlainButton()).padding(.top, 12)
            } else {
                Text("Mast is not set up yet").font(Face.text(15, strong: true)).foregroundStyle(Ink.text)
                Text("Nothing is limited until you choose what to close.").font(Face.text()).foregroundStyle(Ink.soft)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                Button(action: open) { Text("Set up").frame(maxWidth: .infinity) }.buttonStyle(PlainButton(role: .main)).padding(.top, 14)
            }
        }
        .padding(18).frame(width: 292)
        .background(RoundedRectangle(cornerRadius: Radius.pass).fill(Ink.ground).strokeBorder(Ink.line))
        .preferredColorScheme(.dark)
    }
}

@MainActor final class MenuPanel: NSPanel, NSWindowDelegate {
    private weak var button: NSStatusBarButton?
    private(set) var closedAt = Date.distantPast
    override var canBecomeKey: Bool { true }

    convenience init(_ view: MenuPanelView, under button: NSStatusBarButton) {
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        self.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.button = button
        isReleasedWhenClosed = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false; backgroundColor = .clear; hasShadow = true
        appearance = NSAppearance(named: .darkAqua)
        contentView = host
        delegate = self
        guard let bar = button.window else { return }
        let r = bar.convertToScreen(button.convert(button.bounds, to: nil)), s = (bar.screen ?? NSScreen.main)?.visibleFrame ?? r
        setFrameOrigin(NSPoint(x: min(max(r.minX, s.minX + 8), s.maxX - size.width - 8), y: r.minY - size.height - 6))
    }

    func show() {
        makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { self.button?.highlight(true) }
    }
    override func cancelOperation(_ sender: Any?) { close() }
    override func close() { closedAt = Date(); button?.highlight(false); super.close() }
    func windowDidResignKey(_ n: Notification) { close() }
}
