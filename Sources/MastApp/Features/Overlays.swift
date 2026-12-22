// The full-screen break, the night ticket and the hints in the corner.
import AppKit
import SwiftUI

@MainActor final class OverlayClock: ObservableObject { @Published var time = "" }

/// The ticket of a full screen: what is going on at the left, the stub with the way out at the right.
/// Dark on almost black, so that a break at night does not light up the room.
private struct Ticket<Stub: View>: View {
    var icon: String, title: String, time: String, timeLabel: String, message: String
    var tint = Ink.text, accent = Ink.signal
    @ViewBuilder var stub: Stub
    private let stubWidth: CGFloat = 250
    var body: some View {
        ZStack {
            Ink.screen
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Image(systemName: icon).font(.system(size: 18)).foregroundStyle(accent).accessibilityHidden(true)
                        Text(title).font(Face.text(18, strong: true)).foregroundStyle(tint)
                    }
                    Spacer()
                    Text(time).font(Face.figure(190)).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(tint).frame(height: 170)
                        .accessibilityLabel(timeLabel).accessibilityValue(time)
                    Spacer()
                    Text(message).font(Face.text(19)).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
                }
                .padding(40).frame(width: 540, alignment: .leading)
                VStack(alignment: .leading, spacing: Space.l) { stub }
                    .padding(.vertical, 40).padding(.horizontal, 30).frame(width: stubWidth, alignment: .leading)
            }
            .frame(height: 380)
            .background(PassShape(tear: stubWidth, vertical: true, notch: 12, corner: 18).fill(Ink.ground))
            .overlay(alignment: .trailing) { TearLine(vertical: true).padding(.vertical, 22).padding(.trailing, stubWidth) }
            .opacity(isEvening() ? 0.6 : 1)
        }
        .preferredColorScheme(.dark)
    }
}

private struct StubFact: View {
    var name: String, value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(Face.text()).foregroundStyle(Ink.soft)
            Text(value).font(Face.figure(36)).foregroundStyle(Ink.text)
        }
        .accessibilityElement(children: .combine)
    }
}

struct BreakScreen: View {
    @ObservedObject var clock: OverlayClock
    var exercise: String, back: String
    var postponeLeft: Int
    var postpone: () -> Void
    var body: some View {
        Ticket(icon: "cup.and.saucer", title: "Break", time: clock.time, timeLabel: "Time left", message: exercise) {
            StubFact(name: "Back at", value: back)
            StubFact(name: "Phone", value: "Leave it")
            Spacer()
            if postponeLeft > 0 {
                Text(postponeLeft == 2 ? "Can wait twice" : "Can wait once more").font(Face.text()).foregroundStyle(Ink.soft).padding(.bottom, -10)
                Button(action: postpone) { Text("Postpone 5 min").frame(maxWidth: .infinity) }.buttonStyle(PlainButton())
            }
        }
    }
}

/// The last minute before the night: a small ticket in the corner, so the apps stay within reach.
struct NightTicket: View {
    @ObservedObject var clock: OverlayClock
    var to: String
    var left: Int
    var postpone: () -> Void
    private let stub: CGFloat = 176
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Image(systemName: "moon").font(.system(size: 12)).accessibilityHidden(true)
                    Text("Night in").font(Face.text(strong: true))
                }
                Text(clock.time).font(Face.figure(52)).frame(height: 48).accessibilityLabel("Night in").accessibilityValue(clock.time)
            }
            .foregroundStyle(Ink.night).padding(.leading, 20).frame(width: 150, alignment: .leading)
            VStack(alignment: .leading, spacing: 9) {
                Text("Apps sleep until \(to). Nothing is lost.").font(Face.text(12)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                if left > 0 { Button(action: postpone) { Text("5 more minutes").lineLimit(1).fixedSize() }.buttonStyle(PlainButton()) }
            }
            .padding(.horizontal, 16).frame(width: stub, alignment: .leading)
        }
        .frame(height: 104)
        .background(PassShape(tear: stub, vertical: true).fill(Ink.raised).stroke(Ink.line))
        .overlay(alignment: .trailing) { TearLine(vertical: true).padding(.vertical, 12).padding(.trailing, stub) }
        .padding(1).fixedSize().preferredColorScheme(.dark)
    }
}

struct Hint: View {
    var text: String
    var body: some View {
        Text(text).font(Face.text(strong: true)).foregroundStyle(Ink.text).lineLimit(1)
            .padding(.horizontal, 16).frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 10).fill(Ink.raised).stroke(Ink.line))
            .padding(1).fixedSize()
    }
}

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }

    @MainActor static func cover<V: View>(_ view: V, fade: Bool) -> [NSWindow] {
        NSScreen.screens.map { s in
            let w = OverlayWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.canHide = false   // Cmd-H and "Hide Others" must not end a break
            w.appearance = NSAppearance(named: .darkAqua)
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.contentView = NSHostingView(rootView: view)
            w.setFrame(s.frame, display: true)
            let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if fade && !still { w.alphaValue = 0 }
            w.makeKeyAndOrderFront(nil)
            if fade && !still {
                NSAnimationContext.runAnimationGroup { $0.duration = isEvening() ? 2 : 0.4; w.animator().alphaValue = 1 }
            }
            return w
        }
    }
}

/// Something small in the top right corner that does not take the focus.
@MainActor func cornerPanel<V: View>(_ view: V, below: CGFloat?, clicks: Bool) -> NSPanel? {
    guard let screen = NSScreen.main else { return nil }
    let host = NSHostingView(rootView: view)
    let size = host.fittingSize, f = screen.visibleFrame
    let p = NSPanel(contentRect: NSRect(x: f.maxX - size.width - 16, y: (below ?? f.maxY - 4) - size.height - 8, width: size.width, height: size.height),
                    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isReleasedWhenClosed = false
    p.level = .screenSaver
    p.canHide = false
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    p.ignoresMouseEvents = !clicks
    p.isOpaque = false
    p.backgroundColor = .clear
    p.contentView = host
    p.orderFrontRegardless()
    return p
}
