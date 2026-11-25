import ChibiResCore
import SwiftUI
import UniformTypeIdentifiers

struct AppRulesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "App Rules", subtitle: "Switch to a display set automatically when an app comes to the front. ChibiRes can put things back when the app quits.")
                HStack {
                    Button(action: addRule) { Label("Add App…", systemImage: "plus.circle.fill") }
                        .buttonStyle(.borderedProminent).tint(Brand.brightTeal)
                        .disabled(model.document.displaySets.isEmpty)
                    if model.document.displaySets.isEmpty {
                        Text("Save a display set first.").foregroundStyle(Brand.secondaryText)
                    }
                }
                ForEach(model.document.appRules) { rule in
                    RuleRow(rule: rule)
                }
            }
            .padding(24)
        }
    }

    private func addRule() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url), let identifier = bundle.bundleIdentifier,
              let set = model.document.displaySets.first else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        model.document.appRules.append(AppRule(bundleIdentifier: identifier, appName: name, displaySetID: set.id))
        model.save()
    }
}

private struct RuleRow: View {
    @Environment(AppModel.self) private var model
    var rule: AppRule

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: icon).resizable().frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.appName).font(.headline).foregroundStyle(Brand.deepTeal)
                Text(rule.bundleIdentifier).font(.caption).foregroundStyle(Brand.tertiaryText)
            }
            Spacer()
            Picker("Display set", selection: binding(\.displaySetID)) {
                ForEach(model.document.displaySets) { Text($0.name).tag($0.id) }
            }
            .frame(width: 220)
            Toggle("Restore on quit", isOn: binding(\.revertOnQuit)).toggleStyle(.switch).controlSize(.small)
            Button(role: .destructive) {
                model.document.appRules.removeAll { $0.id == rule.id }
                model.save()
            } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
        }
        .padding(12)
        .card()
    }

    private var icon: NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: rule.bundleIdentifier) { return NSWorkspace.shared.icon(forFile: url.path) }
        return NSWorkspace.shared.icon(for: .application)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppRule, T>) -> Binding<T> {
        Binding(get: { rule[keyPath: keyPath] }, set: { newValue in
            guard let index = model.document.appRules.firstIndex(where: { $0.id == rule.id }) else { return }
            model.document.appRules[index][keyPath: keyPath] = newValue
            model.save()
        })
    }
}
