import CoreImage.CIFilterBuiltins
import MastCore
import SwiftUI

struct PinSheet: View {
    @ObservedObject var model: AppModel
    var mode: AppModel.PinSheet
    @State private var digits = ""
    @State private var first: String?
    @State private var code: String?   // from the paired phone, already accepted
    @State private var secret = Data((0..<PhoneCode.length).map { _ in UInt8.random(in: 0...255) })
    @State private var note: String?
    @FocusState private var focused: Bool

    private var asksCode: Bool { mode == .pair || (mode == .forgot && code == nil) }
    private var types: Bool { mode != .dayOff && mode != .remove }
    private var enough: Bool { digits.count >= (asksCode ? 6 : 4) }

    private var title: String {
        switch mode {
        case .enter: "Enter the PIN"
        case .dayOff: "Take a day off?"
        case .remove: "Remove the PIN?"
        case .pair: "Pair a phone"
        case .forgot where asksCode: "Enter the code"
        case .create, .forgot: first == nil ? "New PIN" : "Repeat the PIN"
        }
    }
    private var hint: String {
        switch mode {
        case .enter: model.resetAt == nil ? "Settings lock again after 2 minutes without a click." : "A reset is on its way. The PIN still works."
        case .dayOff: (Calendar.current.component(.hour, from: Date()) < Pauses.newDay ? "It would end at 04:00 this morning already." : "Everything is open until 04:00, and no breaks come.") + " \(model.daysOffLeft) left this year."
        case .remove: "Anyone at this Mac will be able to change the limits."
        case .pair: "Someone you trust scans this with an authenticator app, such as Google Authenticator. Then type the 6 digits their phone shows."
        case .forgot where asksCode: "Ask for the 6 digits the paired phone shows for Mast."
        case .create, .forgot: "4 to 8 digits."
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
                } else if mode == .dayOff {
                    Button("Start the day off") { Task { if await model.startDayOff() { model.sheet = nil } else { fail() } } }
                        .buttonStyle(PlainButton(role: .main)).disabled(model.busy)
                } else if mode == .pair {
                    HStack(spacing: Space.xl) { QRCode(secret: secret); pad }
                } else {
                    pad
                    if mode == .enter && model.phone {
                        link("Forgot it? Reset with the paired phone") { model.sheet = .forgot }
                    } else if (mode == .enter && model.guarded) || (mode == .forgot && asksCode) {
                        link(mode == .forgot ? "Phone lost? Reset as an administrator" : "Forgot it? Reset as an administrator") {
                            Task { if await model.adminReset() { model.sheet = nil } else { fail() } }
                        }
                    } else if mode == .enter && model.resetAt == nil {
                        link("Forgot it? Reset in 24 hours") {
                            Task { await model.forgotPin(); note = model.error ?? "The PIN will be removed in 24 hours. Limits stay until then."; model.error = nil }
                        }
                    }
                }
                Button(mode == .pair && model.offered ? "Not now" : "Cancel") { model.sheet = nil }.buttonStyle(PlainButton(role: .quiet)).keyboardShortcut(.cancelAction)
            }
            .foregroundStyle(Ink.text).padding(30).frame(width: mode == .pair ? 510 : 290)
            .background(RoundedRectangle(cornerRadius: 12).fill(Ink.raised).stroke(Ink.line))
            .background(Color.clear.focusable().focused($focused).focusEffectDisabled()
            .onKeyPress(characters: .decimalDigits) { press($0.characters); return .handled }
            .onKeyPress(.delete) { press("⌫"); return .handled }
            .onKeyPress(.return) { press("OK"); return .handled })
        }
        .onAppear { focused = true }
        .accessibilityAddTraits(.isModal)
    }

    private var pad: some View {
        VStack(spacing: Space.m) {
            HStack(spacing: 10) {
                ForEach(0..<(asksCode ? 6 : 8), id: \.self) { i in
                    Circle().fill(i < digits.count ? Ink.signal : i < (asksCode ? 6 : 4) ? Ink.line : Ink.line.opacity(0.5)).frame(width: 9, height: 9)
                }
            }
            .accessibilityElement().accessibilityLabel("\(digits.count) digits entered")
            Grid(horizontalSpacing: Space.s, verticalSpacing: Space.s) {
                ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", "OK"]], id: \.self) { row in
                    GridRow { ForEach(row, id: \.self) { key($0) } }
                }
            }
        }
    }

    private func link(_ text: String, _ act: @escaping () -> Void) -> some View {
        Button(text, action: act).buttonStyle(.plain).font(Face.text()).underline().multilineTextAlignment(.center)
    }

    private func key(_ k: String) -> some View {
        Button { press(k) } label: {
            Group { if k == "⌫" { Image(systemName: "delete.left").font(.system(size: 14)) } else { Text(k).font(Face.text(15, strong: true)) } }
                .foregroundStyle(k == "OK" ? Ink.ground : Ink.text).frame(width: 64, height: 40)
                .background(RoundedRectangle(cornerRadius: Radius.row).fill(k == "OK" ? Ink.signal : Ink.faint))
        }
        .buttonStyle(.plain).disabled(k == "OK" && (!enough || model.busy)).opacity(k == "OK" && !enough ? 0.5 : 1)
        .accessibilityLabel(k == "⌫" ? "Delete" : k)
    }

    private func fail() { note = model.error; model.error = nil }

    private func press(_ k: String) {
        guard types, !model.busy else { return }
        if k == "⌫" { if !digits.isEmpty { digits.removeLast() }; return }
        if k != "OK" { if digits.count < (asksCode ? 6 : 8) { digits += k; note = nil }; return }
        guard enough else { return }
        let entered = digits, isNew = !model.pinSet; digits = ""
        Task {
            if mode == .enter { if await model.unlock(entered) { model.sheet = nil } else { fail() } }
            else if mode == .pair { if await model.pairPhone(secret, entered) { model.sheet = nil } else { fail() } }
            else if asksCode { if await model.checkPhone(entered) { code = entered } else { fail() } }
            else if first == nil { first = entered }
            else if first != entered { first = nil; note = "The PINs did not match. Start again." }
            else if await (code == nil ? model.setPin(entered) : model.resetPin(code!, entered)) {
                if isNew { model.offerPairing(entered) } else { model.sheet = nil }
            }
            else { first = nil; code = nil; fail() }
        }
    }
}

/// The key for an authenticator app, to scan or to type. Dark on light, because not every app reads the reverse.
private struct QRCode: View {
    var secret: Data
    private var picture: CGImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(PhoneCode.link(secret).utf8); f.correctionLevel = "M"
        let c = CIFilter.falseColor(); c.inputImage = f.outputImage
        c.color0 = CIColor(color: NSColor(Ink.ground)) ?? .black; c.color1 = CIColor(color: NSColor(Ink.text)) ?? .white
        return c.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
    var body: some View {
        VStack(spacing: Space.m) {
            if let picture {
                Image(decorative: picture, scale: 1).interpolation(.none).resizable().frame(width: 144, height: 144)
                    .padding(10).background(RoundedRectangle(cornerRadius: Radius.row).fill(Ink.text))
                    .accessibilityElement().accessibilityLabel("QR code with the key below")
            }
            Text(stride(from: 0, to: 32, by: 4).map { String(PhoneCode.text(secret).dropFirst($0).prefix(4)) }.joined(separator: " "))
                .font(Face.text(12)).foregroundStyle(Ink.soft).multilineTextAlignment(.center).textSelection(.enabled).frame(width: 164)
        }
    }
}
