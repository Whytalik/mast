// The mark: a mast with its sail, and the rope that ties you to it.
import AppKit
import SwiftUI

struct MastMark: Shape {
    var part: Part
    enum Part { case wood, rope }
    func path(in r: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var p = Path()
        if part == .wood {
            p.addRoundedRect(in: CGRect(origin: at(0.30, 0), size: CGSize(width: 0.13 * r.width, height: r.height)),
                             cornerSize: CGSize(width: r.width * 0.03, height: r.width * 0.03))
            // the sail, full of wind
            p.move(to: at(0.50, 0.03))
            p.addQuadCurve(to: at(1.0, 0.55), control: at(0.98, 0.22))
            p.addLine(to: at(0.50, 0.55))
            p.closeSubpath()
        } else {
            for y in [0.67, 0.80, 0.93] as [CGFloat] { p.move(to: at(0.15, y + 0.035)); p.addLine(to: at(0.58, y - 0.035)) }
            p = p.strokedPath(StrokeStyle(lineWidth: r.width * 0.085, lineCap: .round))
        }
        return p
    }
}

struct AppIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous).fill(Ink.ground).frame(width: 824, height: 824)
            MastMark(part: .wood).fill(Ink.text).frame(width: 400, height: 480)
            MastMark(part: .rope).fill(Ink.signal).stroke(Ink.ground, lineWidth: 16).frame(width: 400, height: 480)
        }
        .frame(width: 1024, height: 1024)
    }
}

@MainActor func menuBarIcon(night: Bool) -> NSImage {
    let i = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { r in
        guard let c = NSGraphicsContext.current?.cgContext else { return false }
        let box = r.insetBy(dx: 1, dy: 0.5)
        c.addPath(MastMark(part: .wood).path(in: box).cgPath); c.fillPath()
        c.setBlendMode(.clear); c.addPath(MastMark(part: .rope).path(in: box).strokedPath(StrokeStyle(lineWidth: 1.6)).cgPath); c.fillPath()
        c.setBlendMode(.normal); c.addPath(MastMark(part: .rope).path(in: box).cgPath); c.fillPath()
        if night { c.addEllipse(in: CGRect(x: 11.5, y: 0, width: 4, height: 4)); c.fillPath() }
        return true
    }
    i.isTemplate = true
    i.accessibilityDescription = "Mast"
    return i
}
