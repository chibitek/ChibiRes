import ChibiResCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Settings", subtitle: nil)
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Launch ChibiRes at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                    Toggle("Show hidden modes", isOn: Binding(get: { model.document.showHiddenModes }, set: { model.document.showHiddenModes = $0; model.save(); model.refresh() }))
                    Picker("Resolution changes", selection: Binding(get: { model.document.persistence }, set: { model.document.persistence = $0; model.save() })) {
                        Text("Keep after restart").tag("permanent")
                        Text("Until logout only").tag("session")
                    }
                    .frame(maxWidth: 360)
                }
                .toggleStyle(.switch)
                .padding(16).card()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Automation").font(.headline).foregroundStyle(Brand.deepTeal)
                    Text("Display sets are available in Shortcuts as “Apply Display Set” and “Set Resolution”, and in AppleScript:")
                        .foregroundStyle(Brand.secondaryText)
                    Text("tell application \"ChibiRes\" to apply display set \"Presentation\"")
                        .font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Brand.cream.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                }
                .padding(16).card()

                VStack(alignment: .leading, spacing: 6) {
                    Text("System capabilities").font(.headline).foregroundStyle(Brand.deepTeal)
                    ForEach(PrivateAPIReport.availability.sorted { $0.key < $1.key }, id: \.key) { name, available in
                        HStack {
                            Image(systemName: available ? "checkmark.circle.fill" : "xmark.circle").foregroundStyle(available ? Brand.brightTeal : Brand.burntOrange)
                            Text(name).font(.system(.callout, design: .monospaced))
                        }
                    }
                    HStack {
                        Image(systemName: RotationService.isAvailable ? "checkmark.circle.fill" : "xmark.circle").foregroundStyle(RotationService.isAvailable ? Brand.brightTeal : Brand.burntOrange)
                        Text("MonitorPanel rotation").font(.system(.callout, design: .monospaced))
                    }
                }
                .padding(16).card()

                Text("ChibiRes \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") by Chibitek").font(.caption).foregroundStyle(Brand.tertiaryText)
            }
            .padding(24)
        }
    }
}
