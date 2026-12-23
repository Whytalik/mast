import MastCore
import SwiftUI

struct SitesView: View {
    @ObservedObject var model: AppModel
    @State private var open: Set<Int>
    init(model: AppModel, open: Set<Int> = []) { self.model = model; _open = State(initialValue: open) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                LockLine(model: model)
                Group {
                    ForEach(model.draft.groups.indices, id: \.self) { i in
                        GroupRow(group: $model.draft.groups[i], refuse: { model.error = $0 }, free: model.draft.free, allOpen: model.offUntil != nil, expanded: open.contains(i),
                                 toggle: { open.formSymmetricDifference([i]) },
                                 remove: { open = Set(open.filter { $0 != i }.map { $0 > i ? $0 - 1 : $0 }); model.draft.groups.remove(at: i) })
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 0) {
                            Toggle(isOn: $model.draft.adult) { Text("Adult sites, the 540 most visited. Closed at all hours.") }.toggleStyle(InkToggle()).frame(height: 48)
                            if model.draft.adult {
                                VStack(alignment: .leading, spacing: 12) { SiteList(prompt: "Add a site that is missing", sites: $model.draft.adultSites) }.padding(.bottom, 14)
                            }
                        }
                    }
                    Button { model.draft.groups.append(SiteGroup(name: "New group", domains: [])); open.insert(model.draft.groups.count - 1) }
                        label: { Label("Add a group", systemImage: "plus") }.buttonStyle(PlainButton())
                }
                .disabled(model.locked)
            }
            .padding(3).padding(.horizontal, -3)
        }
        .scrollIndicators(.never)
    }
}

struct GroupRow: View {
    @Binding var group: SiteGroup
    var refuse: (String) -> Void
    var free: [String]
    var allOpen = false
    var expanded: Bool
    var toggle: () -> Void, remove: () -> Void

    private var content: String {
        func n(_ c: Int, _ w: String) -> String? { c == 0 ? nil : "\(c) \(w)\(c == 1 ? "" : "s")" }
        return [n(group.domains.count, "site"), n(group.apps.count, "app")].compactMap { $0 }.joined(separator: ", ")
    }
    private var own: String? { group.allow.first { $0 != "free" } }
    private var status: String {
        if !group.enabled { return "Off" }
        return !allOpen && group.blocked(at: Date(), free: free) ? "Closed" : "Open"
    }

    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Button { if still { toggle() } else { withAnimation(.easeInOut(duration: 0.22)) { toggle() } } } label: {
                    HStack(spacing: 0) {
                        Image(systemName: group.symbol).font(.system(size: 15)).foregroundStyle(group.enabled ? Ink.text : Ink.soft).frame(width: 32, alignment: .leading).accessibilityHidden(true)
                        Text(group.name.isEmpty ? "No name" : group.name).font(Face.text(15, strong: true)).foregroundStyle(Ink.text).lineLimit(1)
                        Text(content).font(Face.text(12)).foregroundStyle(Ink.soft).lineLimit(1).padding(.leading, 12)
                        Spacer(minLength: Space.s)
                        if status != "Off" {
                            Image(systemName: status == "Closed" ? "lock" : "lock.open").font(.system(size: 12)).foregroundStyle(status == "Open" ? Ink.signal : Ink.soft)
                                .padding(.trailing, 7).accessibilityHidden(true)
                        }
                        Text(status).font(Face.text(13)).foregroundStyle(status == "Open" ? Ink.signal : Ink.soft)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium)).foregroundStyle(Ink.soft)
                            .rotationEffect(.degrees(expanded ? -180 : 0)).padding(.leading, 14)
                    }
                    .frame(height: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(expanded ? "Hides the details" : "Shows the details")
                if expanded { VStack(alignment: .leading, spacing: 0) { details }.transition(.opacity) }
            }
        }
        .clipped()
    }

    private func block<C: View>(_ icon: String, _ name: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(alignment: .top, spacing: 0) {
            HStack(spacing: 8) { Image(systemName: icon).font(.system(size: 12)).frame(width: 16).accessibilityHidden(true); Text(name).font(Face.text()) }
                .foregroundStyle(Ink.soft).frame(width: 92, height: 30, alignment: .leading)
            VStack(alignment: .leading, spacing: 12) { content() }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Hairline() }
    }

    @ViewBuilder private var details: some View {
        block("tag", "Name") {
            HStack(spacing: Space.l) {
                IconPicker(group: $group).padding(.trailing, -14)
                BoardField(prompt: "Group name", text: $group.name).frame(width: 170)
                Toggle("Close this group", isOn: $group.enabled).toggleStyle(InkToggle())
            }
        }
        block("globe", "Sites") {
            SiteList(prompt: "Add sites, for example youtube.com", sites: $group.domains)
        }
        block("macwindow", "Apps") {
            Button { AppList.pick(into: $group.apps, refuse: refuse) } label: { Label("Add an app", systemImage: "plus") }.buttonStyle(PlainButton())
            if !group.apps.isEmpty { AppList(apps: $group.apps, refuse: refuse) }
            Text(group.apps.isEmpty ? "Apps added here sleep while the group is closed."
                                    : "Hidden and stopped while the group is closed; nothing in them is lost. Mast warns 5 minutes before.")
                .font(Face.text(12)).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        block("clock", "Hours") {
            Text("Closed on these days").font(Face.text()).foregroundStyle(Ink.soft).frame(height: 30)
            DayPicker(label: "Days when the group is closed", days: $group.days)
            Toggle("Open during free time", isOn: Binding(
                get: { group.allow.contains("free") },
                set: { group.allow = ($0 ? ["free"] : []) + group.allow.filter { $0 != "free" } })).toggleStyle(InkToggle())
            Toggle("Also open at its own hours", isOn: Binding(
                get: { own != nil },
                set: { on in group.allow = group.allow.filter { $0 == "free" } + (on ? ["12:00-13:00"] : []) })).toggleStyle(InkToggle())
            if let r = own {
                TimeStrip(label: "Open hours of \(group.name)", range: Binding(get: { r }, set: { v in group.allow = group.allow.map { $0 == r ? v : $0 } }))
            }
        }
        HStack {
            Spacer()
            Button("Remove group", action: remove).buttonStyle(PlainButton(role: .remove))
        }
        .padding(.vertical, 8).overlay(alignment: .top) { Hairline() }
    }
}

struct SiteList: View {
    var prompt: String
    @Binding var sites: [String]
    @State private var typed = ""

    var body: some View {
        HStack {
            BoardField(prompt: prompt, text: $typed, submit: add)
            Button("Add", action: add).buttonStyle(PlainButton()).disabled(hosts(from: typed).isEmpty)
        }
        if !sites.isEmpty {
            Text("Pages that are already open may keep working until you reload them.").font(Face.text(12)).foregroundStyle(Ink.soft)
            Flow { ForEach(sites, id: \.self) { d in chip(d) } }
        }
    }

    private func add() {
        sites += hosts(from: typed).filter { !sites.contains($0) }
        typed = ""
    }
    private func chip(_ d: String) -> some View {
        Button { sites.removeAll { $0 == d } } label: {
            HStack(spacing: 7) { Text(d).font(Face.text(12)); Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Ink.soft) }
                .foregroundStyle(Ink.text).padding(.horizontal, 10).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: Radius.row).fill(Ink.faint))
        }
        .buttonStyle(.plain).accessibilityLabel("Remove \(d)")
    }
}
