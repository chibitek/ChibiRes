import ChibiResCore
import SwiftUI

struct DisplaySetsView: View {
    @Environment(AppModel.self) private var model
    @State private var newName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Display Sets", subtitle: "Save the resolution, refresh rate, rotation and arrangement of every display, then bring it back with one click, a shortcut, an app rule or Shortcuts.")
                HStack(spacing: 10) {
                    TextField("Name, e.g. Presentation", text: $newName).textFieldStyle(.roundedBorder).frame(maxWidth: 300)
                        .onSubmit(save)
                    Button(action: save) { Label("Save Current Layout", systemImage: "plus.circle.fill") }
                        .buttonStyle(.borderedProminent).tint(Brand.brightTeal)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if model.document.displaySets.isEmpty {
                    ContentUnavailableView("No display sets yet", systemImage: "rectangle.3.group", description: Text("Set your displays up the way you like, name the layout above and save it."))
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 280, maximum: 360), spacing: 14)], spacing: 14) {
                        ForEach(model.document.displaySets) { set in
                            DisplaySetCard(set: set)
                        }
                    }
                }
                if !model.failedHotkeys.isEmpty {
                    Label("These shortcuts are taken by another app: \(model.failedHotkeys.map(\.description).joined(separator: ", "))", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Brand.burntOrange)
                }
            }
            .padding(24)
        }
    }

    private func save() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        model.captureSet(named: name)
        newName = ""
    }
}

struct DisplaySetCard: View {
    @Environment(AppModel.self) private var model
    var set: DisplaySet
    @State private var renaming = false
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(Brand.accentGradient)
                    Image(systemName: set.symbol).foregroundStyle(.white).font(.system(size: 15, weight: .semibold))
                }
                .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(set.name).font(.headline).foregroundStyle(Brand.deepTeal)
                    Text("\(set.entries.count) display\(set.entries.count == 1 ? "" : "s")").font(.caption).foregroundStyle(Brand.tertiaryText)
                }
                Spacer()
                Menu {
                    Button("Rename…") { name = set.name; renaming = true }
                    Button("Update from Current Layout") {
                        var updated = DisplaySetEngine.capture(name: set.name)
                        updated.id = set.id
                        updated.symbol = set.symbol
                        updated.hotkey = set.hotkey
                        model.updateSet(updated)
                    }
                    Menu("Icon") {
                        ForEach(["display", "rectangle.on.rectangle", "tv", "film", "doc.richtext", "gamecontroller", "paintpalette", "person.3", "moon"], id: \.self) { symbol in
                            Button { var updated = set; updated.symbol = symbol; model.updateSet(updated) } label: { Label(symbol, systemImage: symbol) }
                        }
                    }
                    Divider()
                    Button("Delete", role: .destructive) { model.deleteSet(set) }
                } label: { Image(systemName: "ellipsis.circle").font(.title3) }
                .menuStyle(.borderlessButton).fixedSize()
            }
            SetThumbnail(set: set).frame(height: 84)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(set.entries) { entry in
                    HStack {
                        Text(entry.displayName).lineLimit(1)
                        Spacer()
                        Text(entry.summary).monospacedDigit().foregroundStyle(Brand.secondaryText)
                    }
                    .font(.caption)
                }
            }
            HStack {
                HotkeyRecorder(hotkey: Binding(get: { set.hotkey }, set: { var updated = set; updated.hotkey = $0; model.updateSet(updated) }))
                Spacer()
                Button("Apply") { model.apply(set) }.buttonStyle(.borderedProminent).tint(Brand.deepTeal)
            }
        }
        .padding(14)
        .card()
        .sheet(isPresented: $renaming) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Rename Display Set").font(.headline)
                TextField("Name", text: $name).textFieldStyle(.roundedBorder).frame(width: 280)
                HStack {
                    Spacer()
                    Button("Cancel") { renaming = false }.keyboardShortcut(.cancelAction)
                    Button("Rename") { var updated = set; updated.name = name; model.updateSet(updated); renaming = false }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
    }
}

struct SetThumbnail: View {
    var set: DisplaySet

    var body: some View {
        GeometryReader { proxy in
            let rects = set.entries.map { entry -> CGRect in
                let origin = entry.origin ?? .zero
                let rotated = entry.rotation == 90 || entry.rotation == 270
                return CGRect(x: origin.x, y: origin.y, width: CGFloat(rotated ? entry.height : entry.width), height: CGFloat(rotated ? entry.width : entry.height))
            }
            let union = rects.reduce(CGRect.null) { $0.union($1) }
            let scale = union.isNull ? 1 : min(proxy.size.width / union.width, proxy.size.height / union.height) * 0.9
            let offset = union.isNull ? .zero : CGPoint(x: (proxy.size.width - union.width * scale) / 2, y: (proxy.size.height - union.height * scale) / 2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Brand.cream.opacity(0.45))
                ForEach(Array(rects.enumerated()), id: \.offset) { index, rect in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(index == 0 ? AnyShapeStyle(Brand.accentGradient) : AnyShapeStyle(Brand.deepTeal.opacity(0.35)))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.6), lineWidth: 1))
                        .frame(width: rect.width * scale - 2, height: rect.height * scale - 2)
                        .offset(x: offset.x + (rect.minX - union.minX) * scale + 1, y: offset.y + (rect.minY - union.minY) * scale + 1)
                }
            }
        }
    }
}

struct HotkeyRecorder: View {
    @Binding var hotkey: Hotkey?
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 4) {
            Button {
                recording ? stop() : start()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "keyboard")
                    Text(recording ? "Type a shortcut…" : (hotkey?.description ?? "Add Shortcut")).monospacedDigit()
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(recording ? Brand.amber.opacity(0.2) : Brand.deepTeal.opacity(0.07), in: Capsule())
            }
            .buttonStyle(.plain)
            if hotkey != nil && !recording {
                Button { hotkey = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Brand.tertiaryText) }.buttonStyle(.plain)
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags
            MainActor.assumeIsolated { handle(keyCode: keyCode, flags: flags) }
            return nil
        }
    }

    private func handle(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        if keyCode == 53 { stop(); return }
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= Hotkey.command }
        if flags.contains(.shift) { modifiers |= Hotkey.shift }
        if flags.contains(.option) { modifiers |= Hotkey.option }
        if flags.contains(.control) { modifiers |= Hotkey.control }
        let candidate = Hotkey(keyCode: UInt32(keyCode), modifiers: modifiers)
        guard candidate.hasModifier else { NSSound.beep(); return }
        hotkey = candidate
        stop()
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
