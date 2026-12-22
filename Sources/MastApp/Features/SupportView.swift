import SwiftUI

enum Support {
    static let repository = URL(string: "https://github.com/Whytalik/mast")!
    static let issues = URL(string: "https://github.com/Whytalik/mast/issues/new/choose")!
    static let donate = URL(string: "https://send.monobank.ua/jar/AM9t199bJ1")!
}

/// A small ticket after a break, a few times a year at most.
struct SupportTicket: View {
    var breaks: Int
    var close: () -> Void
    var never: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "heart").font(.system(size: 12)).foregroundStyle(Ink.signal).accessibilityHidden(true)
                Text("\(breaks) breaks with Mast").font(Face.text(strong: true)).foregroundStyle(Ink.text)
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 11)).foregroundStyle(Ink.soft).frame(width: 22, height: 22).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }
            Text("Mast is free and made by one person. A star or a small donation keeps it going.")
                .font(Face.text(12)).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.s) {
                SupportButtons(done: never)
                Spacer()
                Button("Do not ask again", action: never).buttonStyle(.plain).font(Face.text(12)).foregroundStyle(Ink.soft)
            }
        }
        .padding(16).frame(width: 390)
        .background(RoundedRectangle(cornerRadius: Radius.pass).fill(Ink.raised).strokeBorder(Ink.line))
        .padding(1).fixedSize().preferredColorScheme(.dark)
    }
}

struct SupportButtons: View {
    var done: () -> Void = {}
    var body: some View {
        Button("Star on GitHub") { NSWorkspace.shared.open(Support.repository); done() }.buttonStyle(PlainButton())
        Button("Donate") { NSWorkspace.shared.open(Support.donate); done() }.buttonStyle(PlainButton())
    }
}
