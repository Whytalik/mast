import MastCore
import SwiftUI

/// First launch: three short steps, and the board on the right shows the day they add up to.
struct OnboardingView: View {
    @ObservedObject var model: AppModel
    @State private var step: Int
    @State private var other = false
    init(model: AppModel, step: Int = 0) { self.model = model; _step = State(initialValue: step) }

    private let titles = ["Who is this Mac for?", "Which sites should close?", "What does the day look like?"]
    private var preview: [BoardEvent] {
        var c = model.draft; c.setupDone = true
        return Array(boardEvents(c, now: Date(), due: Date().addingTimeInterval(Double(c.work) * 60)).prefix(7))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 64) {
            VStack(alignment: .leading, spacing: Space.l) {
                Text(titles[step]).font(Face.text(26, strong: true)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                ScrollView { VStack(alignment: .leading, spacing: Space.m) { content }.padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading) }.scrollIndicators(.never)
                if let e = model.error { Text(e).font(Face.text(strong: true)).foregroundStyle(Ink.stop) }
                HStack {
                    if step > 0 { Button("Back") { step -= 1 }.buttonStyle(PlainButton()) }
                    Spacer()
                    Text("\(step + 1) of 3").font(Face.text()).foregroundStyle(Ink.soft)
                    Button(step < 2 ? "Continue" : model.busy ? "Starting…" : "Start") { next() }
                        .buttonStyle(PlainButton(role: .main)).keyboardShortcut(.defaultAction).disabled(model.busy)
                }
            }
            .foregroundStyle(Ink.text).frame(width: 460)
            VStack(alignment: .leading, spacing: 10) {
                Text("Your next 24 hours").font(Face.text(13)).foregroundStyle(Ink.soft).padding(.bottom, Space.s)
                ForEach(preview) { e in
                    HStack(alignment: .firstTextBaseline) {
                        Text(hhmm(e.date)).font(Face.figure(20)).frame(width: 64, alignment: .leading)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(e.title).font(Face.text(15)).lineLimit(1)
                            Text(e.detail + (e.until.map { " until " + hhmm($0) } ?? "")).font(Face.text(12)).foregroundStyle(Ink.soft)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
                Text("Starts when you press Start. You can change it any time" + (other ? " with the PIN." : "."))
                    .font(Face.text()).foregroundStyle(Ink.soft).frame(height: 34)
            }
            .foregroundStyle(Ink.text).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.init(top: 60, leading: 52, bottom: 40, trailing: 52))
    }

    @ViewBuilder private var content: some View {
        switch step {
        case 0:
            Text("Decide now, while it is easy. Mast keeps to it when it is not.").font(Face.text(13)).foregroundStyle(Ink.soft)
            choice("For me", "I set my own limits. I can add a PIN later.", !other) { other = false }
            choice("For someone else", "I set the limits and keep the PIN. They need a standard account: an administrator can undo everything.", other) { other = true }
        case 1:
            Text("Nothing is closed until you finish here.").font(Face.text(13)).foregroundStyle(Ink.soft)
            ForEach(model.draft.groups.indices, id: \.self) { i in
                Panel {
                    Toggle(isOn: $model.draft.groups[i].enabled) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(model.draft.groups[i].name).font(Face.text(strong: true))
                            Text(model.draft.groups[i].allow.contains("free") ? "Open only in free time" : "Closed all day").foregroundStyle(Ink.soft)
                        }
                    }
                }
            }
            .toggleStyle(InkToggle())
            Panel { Toggle("Adult sites, about 80,000", isOn: $model.draft.adult).toggleStyle(InkToggle()) }
            Text("Your own sites, apps and hours: later, under Blocks.").font(Face.text()).foregroundStyle(Ink.soft)
        default:
            RhythmControls(config: $model.draft)
            Panel { FreeTimeControls(config: $model.draft) }
            Panel {
                Toggle("Put \(model.draft.night.apps.count) apps to sleep from \(model.draft.night.from) to \(model.draft.night.to)", isOn: $model.draft.night.enabled).toggleStyle(InkToggle())
                Text("Browsers, chats, games and work apps. They stay as they are, but cannot be used until morning. Check the list under Night.")
                    .font(Face.text()).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func choice(_ t: String, _ d: String, _ on: Bool, _ pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(Face.text(15, strong: true)); Text(d).font(Face.text()).foregroundStyle(Ink.soft)
            }
            .foregroundStyle(Ink.text).padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.row).strokeBorder(on ? Ink.signal : Ink.line, lineWidth: on ? 1.5 : 1)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func next() {
        guard step == 2 else { step += 1; return }
        model.draft.setupDone = true
        Task {
            await model.save()
            if model.error != nil { model.draft.setupDone = false; return }
            model.pinExpected = other && !model.pinSet
            if model.pinExpected { model.sheet = .create }
        }
    }
}
