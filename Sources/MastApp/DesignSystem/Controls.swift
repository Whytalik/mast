// Own controls. Buttons and switches are styles over the system ones, so keyboard and VoiceOver keep working.
import MastCore
import SwiftUI

struct PlainButton: ButtonStyle {
    enum Role { case main, quiet, remove }
    var role: Role = .quiet
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused

    func makeBody(configuration c: Configuration) -> some View {
        c.label
            .font(Face.text(strong: true))
            .foregroundStyle(role == .main ? Ink.ground : role == .remove ? Ink.stop : Ink.text)
            .padding(.horizontal, 14).frame(minHeight: 30)
            .background(RoundedRectangle(cornerRadius: Radius.row).fill(role == .main ? Ink.signal : role == .quiet ? Ink.faint : .clear))
            .overlay(RoundedRectangle(cornerRadius: Radius.row + 3).strokeBorder(focused ? Ink.signal : .clear, lineWidth: 2).padding(-3))
            .opacity(!enabled ? 0.4 : c.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

/// Filled with the signal color when on, an outline when off.
struct InkToggle: ToggleStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle() } label: {
            HStack(spacing: 12) {
                Capsule().fill(c.isOn ? Ink.signal : .clear).overlay(Capsule().strokeBorder(c.isOn ? .clear : Ink.soft, lineWidth: 1.5))
                    .overlay(alignment: c.isOn ? .trailing : .leading) { Circle().fill(c.isOn ? Ink.ground : Ink.soft).frame(width: 12, height: 12).padding(3) }
                    .frame(width: 32, height: 18)
                c.label.font(Face.text()).foregroundStyle(Ink.text)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(still ? nil : .easeOut(duration: 0.15), value: c.isOn)
        .opacity(enabled ? 1 : 0.9)
    }
}

struct DayPicker: View {
    var label: String
    @Binding var days: [Int]
    private static let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    var body: some View {
        HStack(spacing: Space.xs) {
            ForEach(allDays, id: \.self) { d in
                let on = days.contains(d)
                Button { days = (on ? days.filter { $0 != d } : days + [d]).sorted() } label: {
                    Text(Self.names[d - 1].prefix(3)).font(Face.text(13, strong: on))
                        .foregroundStyle(on ? Ink.text : Ink.soft)
                        .frame(width: 40, height: 28)
                        .background(RoundedRectangle(cornerRadius: Radius.row).fill(on ? Ink.faint : .clear)).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.names[d - 1]).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

struct Stepper2: View {
    var label: String, unit: String
    @Binding var value: Int
    var range: ClosedRange<Int>, step = 5
    private func move(_ d: Int) {
        // from an odd value go to the next multiple of the step first
        let next = d > 0 ? (value / step + 1) * step : ((value + step - 1) / step - 1) * step
        value = min(max(next, range.lowerBound), range.upperBound)
    }
    var body: some View {
        HStack(spacing: Space.s) {
            Button { move(-1) } label: { Image(systemName: "minus") }.disabled(value <= range.lowerBound)
            VStack(spacing: 0) {
                Text("\(value)").font(Face.figure(32)).foregroundStyle(Ink.text).contentTransition(.numericText())
                Text(unit).font(Face.text(11)).foregroundStyle(Ink.soft)
            }
            .frame(width: 64)
            Button { move(1) } label: { Image(systemName: "plus") }.disabled(value >= range.upperBound)
        }
        .buttonStyle(PlainButton())
        .accessibilityRepresentation { Stepper("\(label), \(value) \(unit)", onIncrement: { move(1) }, onDecrement: { move(-1) }) }
    }
}

/// A day as a strip with two handles. `origin` is the hour at its left end, so that a night is one piece.
struct TimeStrip: View {
    var label: String
    @Binding var range: String
    var origin = 0
    var tint = Ink.signal
    @Environment(\.isEnabled) private var enabled
    private let step = 15

    private var ends: (Int, Int) {
        let p = range.split(separator: "-").compactMap { minutes($0.trimmingCharacters(in: .whitespaces)) }
        return p.count == 2 ? (p[0], p[1]) : (0, 0)
    }
    private func text(_ m: Int) -> String { String(format: "%02d:%02d", m / 60 % 24, m % 60) }
    private func offset(_ m: Int) -> Int { (m - origin * 60 + 1440) % 1440 }
    private func set(_ start: Bool, _ off: Int) {
        let (a, b) = ends
        let sa = offset(a), sb = offset(b) == 0 ? 1440 : offset(b)
        // the two ends never meet: equal times would mean nothing at all
        let lowest = start ? (sb == 1440 ? step : 0) : sa + step, highest = start ? sb - step : (sa == 0 ? 1440 - step : 1440)
        let v = min(max(off, lowest), highest) / step * step
        let m = (v + origin * 60) % 1440
        range = start ? "\(text(m))-\(text(b))" : "\(text(a))-\(text(m))"
    }

    var body: some View {
        let (a, b) = ends
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(text(a)).font(Face.figure(24)); Text("to").font(Face.text()).foregroundStyle(Ink.soft)
                Text(text(b)).font(Face.figure(24))
            }
            .foregroundStyle(Ink.text).accessibilityHidden(true)
            GeometryReader { g in
                let w = g.size.width, x0 = CGFloat(offset(a)) / 1440 * w
                let x1 = CGFloat(offset(b) == 0 ? 1440 : offset(b)) / 1440 * w
                ZStack(alignment: .topLeading) {
                    Capsule().fill(Ink.line).frame(height: 4).offset(y: 8)
                    Capsule().fill(tint).frame(width: max(0, x1 - x0), height: 4).offset(x: x0, y: 8)
                    ForEach(0..<9) { i in
                        Text(String(format: "%02d", (origin + i * 3) % 24)).font(Face.text(10)).foregroundStyle(Ink.soft)
                            .frame(width: 24).offset(x: min(max(CGFloat(i) / 8 * w - 12, 0), w - 24), y: 24)
                    }.accessibilityHidden(true)
                    handle(true, x0, w); handle(false, x1, w)
                }
                .coordinateSpace(name: "strip")
            }
            .frame(height: 40)
        }
        .opacity(enabled ? 1 : 0.6)
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }

    private func handle(_ start: Bool, _ x: CGFloat, _ w: CGFloat) -> some View {
        StripHandle(name: start ? "Start" : "End", value: text(start ? ends.0 : ends.1)) { d in
            let cur = offset(start ? ends.0 : ends.1)
            set(start, (!start && cur == 0 ? 1440 : cur) + d * step)
        }
        .offset(x: x - 13, y: -3)
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("strip")).onChanged { v in
            if enabled { set(start, Int((v.location.x / w * 1440 / CGFloat(step)).rounded()) * step) }
        })
    }
}

private struct StripHandle: View {
    var name: String, value: String
    var move: (Int) -> Void
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Circle().fill(Ink.ground).overlay(Circle().strokeBorder(Ink.text, lineWidth: 2)).frame(width: 14, height: 16)
            .overlay(Circle().strokeBorder(focused ? Ink.signal : .clear, lineWidth: 2).padding(-4))
            .frame(width: 26, height: 26).contentShape(Rectangle())
            .focusable(enabled).focused($focused).focusEffectDisabled()
            .onKeyPress(.leftArrow) { move(-1); return .handled }
            .onKeyPress(.rightArrow) { move(1); return .handled }
            .accessibilityElement().accessibilityLabel(name).accessibilityValue(value)
            .accessibilityAdjustableAction { move($0 == .increment ? 1 : -1) }
    }
}

struct BoardField: View {
    var prompt: String
    @Binding var text: String
    var submit: () -> Void = {}
    @FocusState private var focused: Bool
    var body: some View {
        TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Ink.soft))
            .textFieldStyle(.plain).font(Face.text()).foregroundStyle(Ink.text).tint(Ink.text)
            .focused($focused).onSubmit(submit)
            .accessibilityLabel(prompt)
            .padding(.horizontal, 10).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: Radius.row).fill(Ink.faint))
            .overlay(RoundedRectangle(cornerRadius: Radius.row).strokeBorder(focused ? Ink.signal : .clear))
    }
}

/// Lays chips out in lines.
struct Flow: Layout {
    var gap: CGFloat = 6
    private func place(_ s: Subviews, _ width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, out: [CGPoint] = []
        for v in s {
            let z = v.sizeThatFits(.unspecified)
            if x > 0, x + z.width > width { x = 0; y += line + gap; line = 0 }
            out.append(CGPoint(x: x, y: y)); x += z.width + gap; line = max(line, z.height)
        }
        return (out, CGSize(width: width, height: y + line))
    }
    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(subviews, p.width ?? 600).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(subviews, b.width).points) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(Ink.line).frame(height: 1).accessibilityHidden(true) }
}

/// The pass: a slip with a notch on both edges where it tears off. `tear` is the distance from the bottom, or from the right if `vertical`.
struct PassShape: Shape {
    var tear: CGFloat
    var vertical = false
    var notch: CGFloat = 7, corner = Radius.pass
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: r, cornerRadius: corner)
        let spots = vertical ? [CGPoint(x: r.maxX - tear, y: r.minY), CGPoint(x: r.maxX - tear, y: r.maxY)]
                             : [CGPoint(x: r.minX, y: r.maxY - tear), CGPoint(x: r.maxX, y: r.maxY - tear)]
        for s in spots { p = p.subtracting(Path(ellipseIn: CGRect(x: s.x - notch, y: s.y - notch, width: 2 * notch, height: 2 * notch))) }
        return p
    }
}

struct TearLine: View {
    var vertical = false
    var body: some View {
        GeometryReader { g in
            Path { p in p.move(to: .zero); p.addLine(to: vertical ? CGPoint(x: 0, y: g.size.height) : CGPoint(x: g.size.width, y: 0)) }
                .stroke(Ink.line, style: StrokeStyle(lineWidth: vertical ? 1.5 : 1, dash: vertical ? [6, 6] : [4, 4]))
        }
        .frame(width: vertical ? 1.5 : nil, height: vertical ? nil : 1).accessibilityHidden(true)
    }
}
