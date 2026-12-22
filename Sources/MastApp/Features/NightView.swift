import MastCore
import SwiftUI

struct NightView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                LockLine(model: model)
                Group {
                    Panel {
                        Toggle("Put apps to sleep at night", isOn: $model.draft.night.enabled).toggleStyle(InkToggle())
                        TimeStrip(label: "Night hours", range: Binding(
                            get: { "\(model.draft.night.from)-\(model.draft.night.to)" },
                            set: { let p = $0.split(separator: "-"); model.draft.night.from = String(p[0]); model.draft.night.to = String(p[1]) }),
                            origin: 12, tint: Ink.night)
                        HStack {
                            Text("Evenings").font(Face.text()).foregroundStyle(Ink.soft)
                            DayPicker(label: "Evenings when night time begins", days: $model.draft.night.days)
                        }
                        Text("Listed apps are hidden and stopped until morning. Nothing in them is closed or lost. Mast warns 5 minutes before, and you can postpone twice by 5 minutes.")
                            .font(Face.text()).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    Panel {
                        HStack { Heading("Apps that sleep"); Spacer(); Button { AppList.pick(into: $model.draft.night.apps) { model.error = $0 } } label: { Label("Add an app", systemImage: "plus") }.buttonStyle(PlainButton()) }
                        if model.draft.night.apps.isEmpty { Text("No apps yet, so nothing will sleep.").font(Face.text()).foregroundStyle(Ink.soft) }
                        AppList(apps: $model.draft.night.apps) { model.error = $0 }
                    }
                }
                .disabled(model.locked)
            }
            .padding(3).padding(.horizontal, -3)
        }
        .scrollIndicators(.never)
    }
}
