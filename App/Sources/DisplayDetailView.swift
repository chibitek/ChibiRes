import ChibiResCore
import SwiftUI
import UniformTypeIdentifiers

struct DisplayDetailView: View {
    @Environment(AppModel.self) private var model
    var display: Display
    @State private var tab = Tab.modes

    enum Tab: String, CaseIterable, Identifiable {
        case modes = "Resolutions"
        case controls = "Controls"
        case color = "Color"
        case edid = "EDID"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 460)
            switch tab {
            case .modes: ModesGrid(display: display)
            case .controls: ControlsPanel(display: display)
            case .color: ColorPanel(display: display)
            case .edid: EDIDPanel(display: display)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.accentGradient)
                Image(systemName: display.isBuiltin ? "laptopcomputer" : "display").font(.system(size: 26, weight: .medium)).foregroundStyle(.white)
            }
            .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(display.name).font(.title.weight(.semibold)).foregroundStyle(Brand.deepTeal)
                    if display.isMain { Badge(text: "MAIN", color: Brand.deepTeal) }
                    if display.isBuiltin { Badge(text: "BUILT-IN", color: Brand.amber) }
                    if display.isMirrored { Badge(text: "MIRROR", color: Brand.burntOrange) }
                }
                HStack(spacing: 10) {
                    if let mode = display.currentMode {
                        Text(verbatim: "\(mode.resolutionLabel) · \(mode.pixelWidth) × \(mode.pixelHeight) px · \(mode.refreshLabel)").monospacedDigit()
                    }
                    if display.diagonalInches > 1 { Text(String(format: "%.0f″", display.diagonalInches)) }
                    Text(display.identity.description).font(.caption.monospaced())
                }
                .font(.callout).foregroundStyle(Brand.secondaryText)
            }
            Spacer()
        }
    }
}

struct ModesGrid: View {
    @Environment(AppModel.self) private var model
    var display: Display
    @State private var hiDPIOnly = false
    @State private var refresh: Double? = nil

    var body: some View {
        let all = model.modes[display.id] ?? []
        let rates = Array(Set(all.map { $0.refreshRate.rounded() })).sorted(by: >)
        let list = model.modes(for: display, hiDPIOnly: hiDPIOnly, refresh: refresh)
        let largest = CGFloat(all.map(\.width).max() ?? 1)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Toggle("HiDPI only", isOn: $hiDPIOnly).toggleStyle(.switch).controlSize(.small)
                Toggle("Show hidden modes", isOn: Binding(get: { model.document.showHiddenModes }, set: { model.document.showHiddenModes = $0; model.save(); model.refresh() }))
                    .toggleStyle(.switch).controlSize(.small)
                Picker("Refresh", selection: $refresh) {
                    Text("All rates").tag(Double?.none)
                    ForEach(rates, id: \.self) { Text(String(format: "%.0f Hz", $0)).tag(Double?.some($0)) }
                }
                .frame(width: 170)
                Spacer()
                Text("\(list.count) of \(all.count) modes").font(.caption).foregroundStyle(Brand.tertiaryText)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 168, maximum: 220), spacing: 12)], spacing: 12) {
                ForEach(list) { mode in
                    ModeCard(mode: mode, largestWidth: largest, current: display.currentMode?.modeNumber == mode.modeNumber)
                        .onTapGesture { model.setMode(mode, on: display) }
                }
            }
        }
    }
}

struct ModeCard: View {
    var mode: DisplayMode
    var largestWidth: CGFloat
    var current: Bool
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ResolutionPreview(mode: mode, largestWidth: largestWidth, highlighted: current || hovering)
                .frame(height: 78)
            HStack(alignment: .firstTextBaseline) {
                Text(mode.resolutionLabel).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(Brand.deepTeal)
                Spacer()
                if current { Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.brightTeal) }
            }
            HStack(spacing: 4) {
                Badge(text: mode.aspectLabel, color: Brand.secondaryText)
                Badge(text: mode.refreshLabel, color: Brand.secondaryText)
                if mode.isHiDPI { Badge(text: "HiDPI", color: Brand.brightTeal) }
                if !mode.isPublic { Badge(text: "HIDDEN", color: Brand.burntOrange) }
            }
        }
        .padding(10)
        .card(selected: current)
        .scaleEffect(hovering ? 1.02 : 1)
        .animation(.spring(duration: 0.25), value: hovering)
        .onHover { hovering = $0 }
        .contentShape(Rectangle())
        .help(mode.isHiDPI ? "Looks like \(mode.resolutionLabel), rendered at \(mode.pixelWidth) × \(mode.pixelHeight)" : "\(mode.resolutionLabel) at \(mode.refreshLabel)")
    }
}

struct ResolutionPreview: View {
    var mode: DisplayMode
    var largestWidth: CGFloat
    var highlighted: Bool

    var body: some View {
        GeometryReader { proxy in
            let maxWidth = proxy.size.width
            let maxHeight = proxy.size.height
            let relative = max(0.35, CGFloat(mode.width) / largestWidth)
            let fitted = min(maxWidth * relative, maxHeight * CGFloat(mode.aspectRatio))
            let width = fitted
            let height = width / CGFloat(mode.aspectRatio)
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(highlighted ? AnyShapeStyle(Brand.accentGradient) : AnyShapeStyle(Brand.deepTeal.opacity(0.10)))
                VStack(spacing: 0) {
                    Rectangle().fill(highlighted ? Color.white.opacity(0.8) : Brand.deepTeal.opacity(0.25)).frame(height: max(2, height * 0.07))
                    Spacer(minLength: 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                HStack(alignment: .top, spacing: width * 0.05) {
                    RoundedRectangle(cornerRadius: 2).fill(highlighted ? Color.white.opacity(0.55) : Brand.deepTeal.opacity(0.18))
                        .frame(width: width * 0.42, height: height * 0.48)
                    RoundedRectangle(cornerRadius: 2).fill(highlighted ? Color.white.opacity(0.35) : Brand.amber.opacity(0.35))
                        .frame(width: width * 0.3, height: height * 0.36)
                }
                .offset(y: height * 0.06)
            }
            .frame(width: width, height: height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ControlsPanel: View {
    @Environment(AppModel.self) private var model
    var display: Display
    @State private var values: [VCPCode: VCPValue] = [:]
    @State private var builtinBrightness: Float?
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Picture").font(.headline).foregroundStyle(Brand.deepTeal)
                if display.isBuiltin {
                    if let brightness = builtinBrightness {
                        sliderRow("Brightness", symbol: "sun.max", value: Double(brightness), maximum: 1) { newValue in
                            builtinBrightness = Float(newValue)
                            HardwareService.setBuiltinBrightness(Float(newValue), display: display.id)
                        }
                    } else {
                        Text("Brightness control is not available for this display.").foregroundStyle(Brand.secondaryText)
                    }
                } else if loading {
                    ProgressView("Reading DDC/CI values…").controlSize(.small)
                } else if values.isEmpty {
                    Text("This display did not answer DDC/CI requests. Many TVs, docks and some USB-C hubs block DDC.").foregroundStyle(Brand.secondaryText)
                } else {
                    ForEach([VCPCode.brightness, .contrast, .volume], id: \.self) { code in
                        if let value = values[code] {
                            sliderRow(code.name, symbol: symbol(code), value: Double(value.current), maximum: Double(max(value.maximum, 1))) { newValue in
                                values[code]?.current = Int(newValue)
                                HardwareService.writeVCP(code, value: Int(newValue), display: display.id)
                            }
                        }
                    }
                }
            }
            .padding(16).card()

            VStack(alignment: .leading, spacing: 12) {
                Text("Layout").font(.headline).foregroundStyle(Brand.deepTeal)
                LabeledContent("Rotation") {
                    let currentRotation = Int(display.rotation.rounded())
                    Picker("", selection: Binding(
                        get: { currentRotation },
                        set: { newValue in
                            guard newValue != currentRotation else { return }
                            model.setRotation(newValue, display: display)
                        }
                    )) {
                        ForEach([0, 90, 180, 270], id: \.self) { Text("\($0)°").tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 240)
                    .disabled(!RotationService.isAvailable || !RotationService.canRotate(display.id))
                }
                LabeledContent("Mirroring") {
                    let currentMirror = display.mirrorOf ?? 0
                    Picker("", selection: Binding(
                        get: { currentMirror },
                        set: { id in
                            guard id != currentMirror else { return }
                            model.setMirroring(display, master: model.displays.first { $0.id == id })
                        }
                    )) {
                        Text("Off").tag(CGDirectDisplayID(0))
                        ForEach(model.displays.filter { $0.id != display.id && !$0.isMirrored }) { Text("Mirror \($0.name)").tag($0.id) }
                    }
                    .labelsHidden().frame(width: 240)
                }
                LabeledContent("Main display") {
                    Button("Make Main Display") { model.setMain(display) }.disabled(display.isMain)
                }
                LabeledContent("Enabled") {
                    Button(role: .destructive) { model.setEnabled(false, display: display) } label: { Text("Disable Display") }
                        .disabled(model.displays.filter { $0.isActive && !$0.isMirrored }.count < 2)
                        .help("Turns this display off until you enable it again from the ChibiRes menu. The last active display can never be disabled.")
                }
            }
            .padding(16).card()

            let disabled = model.displays.filter { !$0.isActive }
            if !disabled.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Disabled displays").font(.headline).foregroundStyle(Brand.deepTeal)
                    ForEach(disabled) { off in
                        HStack { Text(off.name); Spacer(); Button("Enable") { model.setEnabled(true, display: off) } }
                    }
                }
                .padding(16).card()
            }
        }
        .task(id: display.id) {
            loading = true
            if display.isBuiltin {
                builtinBrightness = HardwareService.builtinBrightness(display.id)
            } else {
                var read: [VCPCode: VCPValue] = [:]
                for code in [VCPCode.brightness, .contrast, .volume] {
                    if let value = await HardwareService.readVCP(code, display: display.id) { read[code] = value }
                }
                values = read
            }
            loading = false
        }
    }

    private func symbol(_ code: VCPCode) -> String {
        switch code {
        case .brightness: "sun.max"
        case .contrast: "circle.lefthalf.filled"
        case .volume: "speaker.wave.2"
        default: "slider.horizontal.3"
        }
    }

    private func sliderRow(_ title: String, symbol: String, value: Double, maximum: Double, onChange: @escaping @MainActor @Sendable (Double) -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(Brand.brightTeal)
            Text(title).frame(width: 90, alignment: .leading)
            Slider(value: Binding(get: { value }, set: onChange), in: 0...maximum).tint(Brand.brightTeal)
            Text(maximum <= 1 ? "\(Int(value * 100))%" : "\(Int(value))").monospacedDigit().frame(width: 44, alignment: .trailing).foregroundStyle(Brand.secondaryText)
        }
    }
}

struct ColorPanel: View {
    @Environment(AppModel.self) private var model
    var display: Display
    @State private var profiles: [ColorProfile] = []
    @State private var current: URL?
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ColorSync profile").font(.headline).foregroundStyle(Brand.deepTeal)
                Spacer()
                TextField("Search profiles", text: $search).textFieldStyle(.roundedBorder).frame(width: 220)
            }
            if let current {
                Label(current.lastPathComponent, systemImage: "paintpalette.fill").foregroundStyle(Brand.brightTeal)
            }
            List(profiles.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { profile in
                HStack {
                    Image(systemName: profile.url.standardizedFileURL == current?.standardizedFileURL ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(profile.url.standardizedFileURL == current?.standardizedFileURL ? Brand.brightTeal : Brand.cardBorder)
                    Text(profile.name)
                    Spacer()
                    Text(profile.url.deletingLastPathComponent().path).font(.caption).foregroundStyle(Brand.tertiaryText).lineLimit(1)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if ColorProfileService.setProfile(profile.url, for: display.id) {
                        current = profile.url
                        model.log("\(display.name): color profile set to \(profile.name)")
                    } else {
                        model.lastError = "macOS rejected the color profile change."
                    }
                }
            }
            .frame(minHeight: 320)
            .scrollContentBackground(.hidden)
            .card()
        }
        .task(id: display.id) {
            profiles = ColorProfileService.availableProfiles()
            current = ColorProfileService.currentProfileURL(for: display.id)
        }
    }
}

struct EDIDPanel: View {
    @Environment(AppModel.self) private var model
    var display: Display
    @State private var edid: EDID?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let edid {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Identity").font(.headline).foregroundStyle(Brand.deepTeal)
                        row("Name", edid.displayName ?? "—")
                        row("Manufacturer", "\(edid.manufacturerID) (0x\(String(format: "%04X", edid.vendorID)))")
                        row("Product", String(format: "0x%04X", edid.productCode))
                        row("Serial", edid.serialString ?? String(edid.serialNumber))
                        row("Made", "Week \(edid.manufactureWeek), \(edid.manufactureYear)")
                        row("EDID version", edid.version)
                        row("Input", edid.isDigital ? "Digital" : "Analog")
                        row("Size", "\(edid.widthCM) × \(edid.heightCM) cm")
                        if let limits = edid.rangeLimits {
                            row("Vertical range", "\(limits.minVerticalHz)–\(limits.maxVerticalHz) Hz")
                            row("Max pixel clock", "\(limits.maxPixelClockMHz) MHz")
                        }
                        row("Extensions", "\(edid.extensionCount)")
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).card()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Detailed timings").font(.headline).foregroundStyle(Brand.deepTeal)
                        ForEach(Array(edid.detailedTimings.enumerated()), id: \.offset) { index, timing in
                            HStack {
                                Text(verbatim: "\(timing.horizontalActive) × \(timing.verticalActive)").monospacedDigit()
                                if index == 0 { Badge(text: "PREFERRED", color: Brand.brightTeal) }
                                Spacer()
                                Text(String(format: "%.2f Hz · %.2f MHz", timing.refreshRate, Double(timing.pixelClockKHz) / 1000)).monospacedDigit().foregroundStyle(Brand.secondaryText)
                            }
                            .font(.callout)
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).card()
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Raw EDID (\(edid.raw.count) bytes)").font(.headline).foregroundStyle(Brand.deepTeal)
                        Spacer()
                        Button { export(edid) } label: { Label("Export…", systemImage: "square.and.arrow.up") }
                        Menu {
                            Button("Apply EDID File as Virtual EDID…") { applyVirtual() }
                            Button("Remove Virtual EDID") { removeVirtual() }
                        } label: { Label("Virtual EDID", systemImage: "cpu") }
                        .fixedSize()
                    }
                    ScrollView(.horizontal) {
                        Text(edid.hexDump).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).foregroundStyle(Brand.secondaryText)
                    }
                }
                .padding(16).card()
            } else {
                ContentUnavailableView("No EDID", systemImage: "questionmark.square.dashed", description: Text("macOS did not expose an EDID for this display."))
            }
        }
        .task(id: display.id) { edid = HardwareService.edid(for: display.id) }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(Brand.secondaryText).frame(width: 120, alignment: .leading)
            Text(value).textSelection(.enabled)
        }
        .font(.callout)
    }

    private func export(_ edid: EDID) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(edid.displayName ?? display.name) EDID.bin"
        panel.allowedContentTypes = [UTType(filenameExtension: "bin") ?? .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try edid.raw.write(to: url)
            model.log("Exported EDID of \(display.name) to \(url.path)")
        } catch { model.lastError = error.localizedDescription }
    }

    private func applyVirtual() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bin") ?? .data, .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try HardwareService.setVirtualEDID(try Data(contentsOf: url), display: display.id)
            model.log("Applied virtual EDID \(url.lastPathComponent) to \(display.name)")
        } catch { model.lastError = error.localizedDescription }
    }

    private func removeVirtual() {
        do {
            try HardwareService.setVirtualEDID(nil, display: display.id)
            model.log("Removed virtual EDID from \(display.name)")
        } catch { model.lastError = error.localizedDescription }
    }
}
