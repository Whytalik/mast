import MastCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @AppStorage("pauseVideo") private var pauseVideo = true
    @AppStorage("resumeVideo") private var resumeVideo = true
    @AppStorage("deferCalls") private var deferCalls = true
    @AppStorage("warn") private var warn = true
    @AppStorage("eyeRest") private var eyeRest = false
    @AppStorage("eyeEvery") private var eyeEvery = 20
    @AppStorage("eyeSeconds") private var eyeSeconds = 20
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                LockLine(model: model)
                Group {
                    Panel {
                        Heading("Rhythm")
                        RhythmControls(config: $model.draft)
                        HStack { Text("Breaks on").font(Face.text()).foregroundStyle(Ink.soft); DayPicker(label: "Days with breaks", days: $model.draft.breakDays) }
                    }
                    Panel { FreeTimeControls(config: $model.draft) }
                }
                .disabled(model.locked)
                Panel { LimitControls(model: model) }.disabled(model.locked)
                Panel {
                    Heading("PIN", pinNote)
                    HStack(spacing: Space.s) {
                        if model.resetAt != nil {
                            Button("Cancel the reset") { Task { await model.cancelReset() } }.buttonStyle(PlainButton())
                        }
                        Button(model.pinSet ? "Change PIN" : "Set a PIN") { model.sheet = .create }.buttonStyle(PlainButton()).disabled(model.locked)
                        Button(model.phone ? "Unpair the phone" : "Pair a phone") {
                            if model.phone { Task { await model.unpairPhone() } } else { model.sheet = .pair }
                        }
                        .buttonStyle(PlainButton()).disabled(!model.pinSet || model.locked || model.busy)
                        if !model.pinSet { Text("Set a PIN first.").font(Face.text()).foregroundStyle(Ink.soft) }
                        if model.pinSet && !model.locked {
                            Button("Remove PIN") { model.sheet = .remove }.buttonStyle(PlainButton(role: .remove))
                        }
                    }
                    if model.pinSet && !model.locked && !model.phone {
                        Toggle("Only an administrator can reset it", isOn: Binding(get: { model.guarded }, set: { on in Task { await model.guardPin(on) } })).toggleStyle(InkToggle())
                    }
                }
                Panel {
                    Heading("During breaks", "These are yours alone and need no PIN.")
                    Toggle("Pause video when a break starts", isOn: $pauseVideo)
                    Toggle("Resume it afterwards", isOn: $resumeVideo)
                    Toggle("Wait until a call is over", isOn: $deferCalls)
                    Toggle("Tell me 5 minutes before", isOn: $warn)
                    Button("Try a 15 second break") { model.testBreak() }.buttonStyle(PlainButton())
                }
                .toggleStyle(InkToggle())
                Panel {
                    Heading("Eye rest", "A banner in the middle of the screen now and then, while you work. It goes away by itself, and you can go on typing.")
                    Toggle("Remind me to rest my eyes", isOn: $eyeRest).toggleStyle(InkToggle())
                    if eyeRest {
                        HStack(spacing: Space.xl) {
                            VStack(alignment: .leading, spacing: Space.s) {
                                Text("Every").font(Face.text()).foregroundStyle(Ink.soft)
                                Stepper2(label: "Eye rest every", unit: "minutes", value: $eyeEvery, range: 10...60)
                            }
                            VStack(alignment: .leading, spacing: Space.s) {
                                Text("For").font(Face.text()).foregroundStyle(Ink.soft)
                                Stepper2(label: "Eye rest for", unit: "seconds", value: $eyeSeconds, range: 10...60)
                            }
                        }
                    }
                    Button("Try it") { model.testEyeRest() }.buttonStyle(PlainButton())
                }
                Panel {
                    Heading("Support Mast", "Free and made by one person. A star helps others find it, a donation keeps it going.")
                    HStack(spacing: Space.s) {
                        SupportButtons()
                        Button("Report a problem") { NSWorkspace.shared.open(Support.issues) }.buttonStyle(PlainButton())
                    }
                }
            }
            .padding(3).padding(.horizontal, -3)
        }
        .scrollIndicators(.never)
    }
    private var pinNote: String {
        if let r = model.resetAt { return "The PIN will be removed at \(hhmm(r)) on \(r.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US")))). All limits stay until then." }
        if model.pinSet && model.phone { return "Limits change only with the PIN. A forgotten PIN is reset with a code from the paired phone, or with an administrator password." }
        if model.pinSet && model.guarded { return "Limits change only with the PIN. A forgotten PIN is reset with an administrator password, so the person you limit needs a standard account." }
        return model.pinSet ? "Limits change only with the PIN. A forgotten PIN takes 24 hours to reset. Pair the phone of someone you trust, and only their code resets it."
                            : "Give it to someone you trust, and limits change only when they agree. Their phone can then reset a forgotten PIN."
    }
}

struct LimitControls: View {
    @ObservedObject var model: AppModel
    @State private var picked: Int?
    private var value: Int { picked ?? model.nextLimit ?? model.unblockLimit }
    var body: some View {
        Heading("Unblocks", model.nextLimit.map { "\(model.unblockLimit) until 04:00, then \($0). It can be changed again after that." }
                ?? "How often a day everything may be opened for an hour. A change counts from the next 04:00, and only one a day is possible.")
        HStack(spacing: Space.l) {
            Stepper2(label: "Unblocks", unit: "a day", value: Binding(get: { value }, set: { picked = $0 }), range: Pauses.limits, step: 1)
            if model.nextLimit == nil {
                Button("Change from 04:00") { Task { await model.setLimit(value); picked = nil } }
                    .buttonStyle(PlainButton()).disabled(value == model.unblockLimit || model.busy)
            }
        }
        .disabled(model.nextLimit != nil)
        .onChange(of: model.locked) { picked = nil }
    }
}

struct RhythmControls: View {
    @Binding var config: MastConfig
    var body: some View {
        HStack(spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Work").font(Face.text()).foregroundStyle(Ink.soft)
                Stepper2(label: "Work", unit: "minutes", value: $config.work, range: 10...180)
            }
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Break").font(Face.text()).foregroundStyle(Ink.soft)
                Stepper2(label: "Break", unit: "minutes", value: $config.rest, range: 1...60, step: 1)
            }
        }
    }
}

struct FreeTimeControls: View {
    @Binding var config: MastConfig
    var body: some View {
        Toggle("Free time, every day", isOn: Binding(get: { !config.free.isEmpty }, set: { config.free = $0 ? ["19:00-21:00"] : [] })).toggleStyle(InkToggle())
        if !config.free.isEmpty { TimeStrip(label: "Free time", range: $config.free[0]) }
        Text("No breaks, and groups marked “Open during free time” are open.").font(Face.text()).foregroundStyle(Ink.soft)
    }
}
