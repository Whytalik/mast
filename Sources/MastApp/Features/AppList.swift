import AppKit
import MastCore
import SwiftUI
import UniformTypeIdentifiers

/// Apps with their icons, used by groups and by the night.
struct AppList: View {
    @Binding var apps: [ListedApp]
    var refuse: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 20)], spacing: Space.xs) {
            ForEach(apps, id: \.id) { a in
                HStack(spacing: 10) {
                    if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: a.id) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable().frame(width: 20, height: 20)
                    } else {
                        Image(systemName: "app.dashed").font(.system(size: 16)).foregroundStyle(Ink.soft).frame(width: 20, height: 20)
                    }
                    Text(a.name).font(Face.text()).foregroundStyle(Ink.text).lineLimit(1)
                    Spacer()
                    Button { apps.removeAll { $0.id == a.id } } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Ink.soft).frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Remove \(a.name)")
                }
                .frame(height: 28)
            }
        }
    }

    static func pick(into apps: Binding<[ListedApp]>, refuse: (String) -> Void) {
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications"); p.allowedContentTypes = [.application]
        p.allowsMultipleSelection = true; p.prompt = "Add"
        if p.runModal() == .OK { add(p.urls, into: apps, refuse: refuse) }
    }

    static func add(_ urls: [URL], into apps: Binding<[ListedApp]>, refuse: (String) -> Void) {
        for u in urls {
            guard let id = Bundle(url: u)?.bundleIdentifier else { continue }
            let name = u.deletingPathExtension().lastPathComponent
            if protectedApps.contains(id.lowercased()) { refuse("\(name) cannot be closed by Mast."); continue }
            if !apps.wrappedValue.contains(where: { $0.id == id }) { apps.wrappedValue.append(ListedApp(id: id, name: name)) }
        }
    }
}
