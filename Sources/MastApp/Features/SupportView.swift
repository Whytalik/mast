import SwiftUI

enum Support {
    static let repository = URL(string: "https://github.com/Whytalik/mast")!
    static let issues = URL(string: "https://github.com/Whytalik/mast/issues/new/choose")!
    /// The page for donations. Without one, Mast asks only for a star.
    static let donate: URL? = nil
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
            Text(Support.donate == nil ? "Mast is free and made by one person. A star on GitHub helps others find it." : "Mast is free and made by one person. A star or a small donation keeps it going.")
                .font(Face.text(12)).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.s) {
                SupportButtons(done: never)
                Spacer()
                Button("Do not ask again", action: never).buttonStyle(.plain).font(Face.text(12)).foregroundStyle(Ink.soft)
            }
        }
        .padding(16).frame(width: Support.donate == nil ? 326 : 390)
        .background(RoundedRectangle(cornerRadius: Radius.pass).fill(Ink.raised).strokeBorder(Ink.line))
        .padding(1).fixedSize().preferredColorScheme(.dark)
    }
}

struct SupportButtons: View {
    var done: () -> Void = {}
    var body: some View {
        Button("Star on GitHub") { NSWorkspace.shared.open(Support.repository); done() }.buttonStyle(PlainButton())
        if let d = Support.donate { Button("Donate") { NSWorkspace.shared.open(d); done() }.buttonStyle(PlainButton()) }
    }
}
