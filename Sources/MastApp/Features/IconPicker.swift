import MastCore
import SwiftUI

extension SiteGroup {
    static let icons = ["square.grid.2x2", "play.rectangle", "film", "tv", "music.note", "headphones", "gamecontroller",
                        "bubble.left", "person.2", "heart", "camera", "photo", "newspaper", "book",
                        "briefcase", "envelope", "cart", "bag", "creditcard", "chart.line.uptrend.xyaxis", "globe",
                        "airplane", "fork.knife", "sportscourt", "star", "flame", "bolt", "eye.slash"]

    /// The chosen icon, or a guess from the sites until one is chosen.
    var symbol: String {
        if let icon, Self.icons.contains(icon) { return icon }
        let guesses = [("youtu", "play.rectangle"), ("instagram", "camera"), ("tiktok", "music.note"), ("netflix", "film"), ("twitch", "gamecontroller"),
                       ("facebook", "person.2"), ("reddit", "bubble.left"), ("x.com", "bubble.left")]
        return guesses.first { g in domains.contains { $0.contains(g.0) } }?.1 ?? Self.icons[0]
    }
}

/// The group's icon as a button; a click shows the others.
struct IconPicker: View {
    @Binding var group: SiteGroup
    @State private var shown = false
    var body: some View {
        Button { shown = true } label: {
            HStack(spacing: 6) {
                Image(systemName: group.symbol).font(.system(size: 14)).foregroundStyle(Ink.signal)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(Ink.soft)
            }
        }
        .buttonStyle(PlainButton()).accessibilityLabel("Icon")
        .popover(isPresented: $shown, arrowEdge: .bottom) { IconGrid(chosen: group.symbol) { group.icon = $0; shown = false } }
    }
}

struct IconGrid: View {
    var chosen: String
    var pick: (String) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: 4), count: 7), spacing: 4) {
            ForEach(SiteGroup.icons, id: \.self) { i in
                Button { pick(i) } label: {
                    Image(systemName: i).font(.system(size: 15)).foregroundStyle(i == chosen ? Ink.signal : Ink.text).frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: Radius.row).fill(i == chosen ? Ink.faint : .clear)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(i == chosen ? .isSelected : [])
            }
        }
        .padding(12).background(Ink.raised).preferredColorScheme(.dark)
    }
}
