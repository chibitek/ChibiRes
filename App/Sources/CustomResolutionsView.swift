import ChibiResCore
import SwiftUI

struct CustomResolutionsView: View {
    @Environment(AppModel.self) private var model
    @State private var displayID: CGDirectDisplayID?
    @State private var draft: [ScaledResolution] = []
    @State private var width = 2560
    @State private var height = 1080
    @State private var hiDPI = true
    @State private var working = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Custom Resolutions", subtitle: "Add scaled resolutions macOS does not offer. ChibiRes writes a display override file in /Library/Displays through its privileged helper.")
                helperCard
                if let display = selected {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Picker("Display", selection: Binding(get: { displayID ?? display.id }, set: { displayID = $0; loadDraft() })) {
                                ForEach(model.displays) { Text($0.name).tag($0.id) }
                            }
                            .frame(width: 320)
                            Spacer()
                            if let installed = HelperClient.installedOverride(vendorID: display.identity.vendor, productID: display.identity.model) {
                                Badge(text: "\(installed.resolutions.count) INSTALLED", color: Brand.brightTeal)
                            }
                        }
                        HStack(spacing: 8) {
                            TextField("Width", value: $width, format: .number.grouping(.never)).textFieldStyle(.roundedBorder).frame(width: 90)
                            Text("×")
                            TextField("Height", value: $height, format: .number.grouping(.never)).textFieldStyle(.roundedBorder).frame(width: 90)
                            Toggle("HiDPI (renders at 2×)", isOn: $hiDPI).toggleStyle(.checkbox)
                            Text(DisplayMode.aspectName(width: width, height: height)).foregroundStyle(Brand.tertiaryText)
                            Spacer()
                            Button { addDraft() } label: { Label("Add", systemImage: "plus") }
                                .disabled(width < 640 || height < 360 || width > 8192 || height > 8192)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], spacing: 10) {
                            ForEach(draft) { resolution in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(verbatim: "\(resolution.width) × \(resolution.height)").font(.headline).monospacedDigit().foregroundStyle(Brand.deepTeal)
                                        HStack(spacing: 4) {
                                            Badge(text: DisplayMode.aspectName(width: Int(resolution.width), height: Int(resolution.height)), color: Brand.secondaryText)
                                            if resolution.hiDPI { Badge(text: "HiDPI", color: Brand.brightTeal) }
                                        }
                                    }
                                    Spacer()
                                    Button { draft.removeAll { $0 == resolution } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(Brand.burntOrange) }.buttonStyle(.plain)
                                }
                                .padding(10).card()
                            }
                        }
                        HStack {
                            Button(role: .destructive) { Task { await remove(display) } } label: { Text("Remove Override") }
                                .disabled(working || model.helperStatus != .enabled)
                            Spacer()
                            Button { Task { await install(display) } } label: { Label("Install Override", systemImage: "square.and.arrow.down.on.square") }
                                .buttonStyle(.borderedProminent).tint(Brand.deepTeal)
                                .disabled(working || draft.isEmpty || model.helperStatus != .enabled)
                        }
                        Text("New resolutions show up after the display reconnects or after you log out and back in. Apple Silicon Macs only offer custom scaled modes within the panel's native timing.")
                            .font(.caption).foregroundStyle(Brand.tertiaryText)
                    }
                    .padding(16).card()
                }
            }
            .padding(24)
        }
        .onAppear {
            model.refreshHelperStatus()
            loadDraft()
        }
    }

    private var selected: Display? { model.displays.first { $0.id == displayID } ?? model.displays.first }

    private var helperCard: some View {
        HStack(spacing: 12) {
            Image(systemName: model.helperStatus == .enabled ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                .font(.title2).foregroundStyle(model.helperStatus == .enabled ? Brand.brightTeal : Brand.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text("Privileged helper").font(.headline).foregroundStyle(Brand.deepTeal)
                Text(model.helperStatus.rawValue).font(.callout).foregroundStyle(Brand.secondaryText)
            }
            Spacer()
            if model.helperStatus == .requiresApproval {
                Button("Open Login Items") { HelperClient.shared.openLoginItemsSettings() }
            }
            if model.helperStatus != .enabled {
                Button("Install Helper") { model.installHelper() }.buttonStyle(.borderedProminent).tint(Brand.brightTeal)
            }
            Button { model.refreshHelperStatus() } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.borderless)
        }
        .padding(14).card()
    }

    private func loadDraft() {
        guard let display = selected else { return }
        draft = model.document.customResolutions.first { $0.identity == display.identity }?.resolutions
            ?? HelperClient.installedOverride(vendorID: display.identity.vendor, productID: display.identity.model)?.resolutions
            ?? []
    }

    private func addDraft() {
        let resolution = ScaledResolution(width: UInt32(width), height: UInt32(height), hiDPI: hiDPI)
        if !draft.contains(resolution) { draft.append(resolution) }
    }

    private func install(_ display: Display) async {
        working = true
        await model.installCustomResolutions(CustomResolutionRecord(identity: display.identity, displayName: display.name, resolutions: draft))
        working = false
    }

    private func remove(_ display: Display) async {
        working = true
        await model.removeCustomResolutions(CustomResolutionRecord(identity: display.identity, displayName: display.name, resolutions: []))
        draft = []
        working = false
    }
}
