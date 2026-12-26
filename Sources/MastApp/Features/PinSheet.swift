import MastCore
import SwiftUI

struct PinSheet: View {
    @ObservedObject var model: AppModel
    var mode: AppModel.PinSheet
    @State private var digits = ""
    @State private var first: String?
    @State private var note: String?
    @FocusState private var focused: Bool

    private var title: String {
        switch mode { case .enter, .disable: "Enter the PIN"; case .dayOff: asks ? "Enter the PIN" : "Take a day off?"; case .remove: "Remove the PIN?"; case .create: first == nil ? "New PIN" : "Repeat the PIN" }
    }
    private var asks: Bool { mode == .enter || mode == .disable || (mode == .dayOff && model.locked) }
    private var hint: String {
        switch mode {
        case .enter: model.resetAt == nil ? "Settings stay open until you close the window." : "A reset is on its way. The PIN still works."
        case .disable: "Everything opens for an hour, and no breaks come. \(model.unblocksLeft) left today."
        case .dayOff: (Calendar.current.component(.hour, from: Date()) < Pauses.newDay ? "It would end at 04:00 this morning already." : "Everything is open until 04:00, and no breaks come.") + " \(model.daysOffLeft) left this year."
        case .remove: "Anyone at this Mac will be able to change the limits."
        case .create: "4 to 8 digits."
        }
    }

    var body: some View {
        ZStack {
            Ink.ground.opacity(0.86).ignoresSafeArea().onTapGesture { model.sheet = nil }.accessibilityHidden(true)
            VStack(spacing: Space.m) {
                Text(title).font(Face.text(15, strong: true)).accessibilityAddTraits(.isHeader)
                Text(note ?? hint).font(Face.text(strong: note != nil)).foregroundStyle(note == nil ? Ink.soft : Ink.stop)
                    .multilineTextAlignment(.center).frame(minHeight: 40)
                if mode == .remove {
                    Button("Remove PIN") { Task { await model.removePin(); model.sheet = nil } }.buttonStyle(PlainButton(role: .main))
                } else if mode == .dayOff && !asks {
                    Button("Start the day off") { Task { if await model.startDayOff() { model.sheet = nil } else { note = model.error; model.error = nil } } }
                        .buttonStyle(PlainButton(role: .main)).disabled(model.busy)
                } else {
                    HStack(spacing: 10) {
                        ForEach(0..<8, id: \.self) { i in
                            Circle().fill(i < digits.count ? Ink.signal : i < 4 ? Ink.line : Ink.line.opacity(0.5)).frame(width: 9, height: 9)
                        }
                    }
                    .accessibilityElement().accessibilityLabel("\(digits.count) digits entered")
                    Grid(horizontalSpacing: Space.s, verticalSpacing: Space.s) {
                        ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", "OK"]], id: \.self) { row in
                            GridRow { ForEach(row, id: \.self) { key($0) } }
                        }
                    }
                    if asks && model.guarded {
                        Button("Forgot it? Reset as an administrator") { Task { if await model.adminReset() { model.sheet = nil } else { note = model.error; model.error = nil } } }
                            .buttonStyle(.plain).font(Face.text()).underline()
                    } else if asks && model.resetAt == nil {
                        Button("Forgot it? Reset in 24 hours") { Task { await model.forgotPin(); note = model.error ?? "The PIN will be removed in 24 hours. Limits stay until then." } }
                            .buttonStyle(.plain).font(Face.text()).underline()
                    }
                }
                Button("Cancel") { model.sheet = nil }.buttonStyle(PlainButton(role: .quiet)).keyboardShortcut(.cancelAction)
            }
            .foregroundStyle(Ink.text).padding(30).frame(width: 290)
            .background(RoundedRectangle(cornerRadius: 12).fill(Ink.raised).stroke(Ink.line))
            .background(Color.clear.focusable().focused($focused).focusEffectDisabled()
            .onKeyPress(characters: .decimalDigits) { press($0.characters); return .handled }
            .onKeyPress(.delete) { press("⌫"); return .handled }
            .onKeyPress(.return) { press("OK"); return .handled })
        }
        .onAppear { focused = true }
        .accessibilityAddTraits(.isModal)
    }

    private func key(_ k: String) -> some View {
        Button { press(k) } label: {
            Group { if k == "⌫" { Image(systemName: "delete.left").font(.system(size: 14)) } else { Text(k).font(Face.text(15, strong: true)) } }
                .foregroundStyle(k == "OK" ? Ink.ground : Ink.text).frame(width: 64, height: 40)
                .background(RoundedRectangle(cornerRadius: Radius.row).fill(k == "OK" ? Ink.signal : Ink.faint))
        }
        .buttonStyle(.plain).disabled(k == "OK" && (digits.count < 4 || model.busy)).opacity(k == "OK" && digits.count < 4 ? 0.5 : 1)
        .accessibilityLabel(k == "⌫" ? "Delete" : k)
    }

    private func answer(_ pin: String) async -> Bool {
        switch mode {
        case .disable: await model.disableBlocking(pin)
        case .dayOff: await model.startDayOff(pin)
        default: await model.unlock(pin)
        }
    }

    private func press(_ k: String) {
        guard asks || mode == .create, !model.busy else { return }
        if k == "⌫" { if !digits.isEmpty { digits.removeLast() }; return }
        if k != "OK" { if digits.count < 8 { digits += k; note = nil }; return }
        guard digits.count >= 4 else { return }
        let entered = digits; digits = ""
        Task {
            if asks {
                if await answer(entered) { model.sheet = nil } else { note = model.error; model.error = nil }
            } else if first == nil { first = entered }
            else if first != entered { first = nil; note = "The PINs did not match. Start again." }
            else if await model.setPin(entered) { model.sheet = nil } else { first = nil; note = model.error; model.error = nil }
        }
    }
}
