import ChibiResCore
import SwiftUI

struct MenuContent: View {
    @Environment(AppModel.self) private var model

    private var estimatedHeight: CGFloat {
        let displays = model.displays.filter(\.isActive)
        let rows = displays.reduce(CGFloat(0)) { $0 + 36 + CGFloat(model.menuModes(for: $1).count) * 25.5 }
        let sets = model.document.displaySets.isEmpty ? 0 : 30 + CGFloat((model.document.displaySets.count + 1) / 2) * 38
        return min(rows + sets + 10, 600)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image("Logo").resizable().frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text("ChibiRes").font(.headline).foregroundStyle(Brand.deepTeal)
                Spacer()
                Text("\(model.displays.filter(\.isActive).count) displays").font(.caption).foregroundStyle(Brand.tertiaryText)
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(model.displays.filter(\.isActive)) { display in
                        MenuDisplaySection(display: display)
                    }
                    if !model.document.displaySets.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("DISPLAY SETS").font(.system(size: 10, weight: .semibold)).foregroundStyle(Brand.tertiaryText)
                            FlowChips(sets: model.document.displaySets)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
            .frame(height: estimatedHeight)

            Divider()
            HStack {
                Button {
                    AppDelegate.shared?.showMainWindow()
                } label: { Label("Open ChibiRes…", systemImage: "macwindow") }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 14).padding(.vertical, 9)
        }
        .frame(width: 340)
        .background(Brand.canvas)
    }
}

private struct MenuDisplaySection: View {
    @Environment(AppModel.self) private var model
    var display: Display

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: display.isBuiltin ? "laptopcomputer" : "display").foregroundStyle(Brand.brightTeal)
                Text(display.name).font(.subheadline.weight(.semibold))
                if display.isMain { Badge(text: "MAIN", color: Brand.deepTeal) }
                Spacer()
                if let mode = display.currentMode {
                    Text(mode.refreshLabel).font(.caption).foregroundStyle(Brand.tertiaryText)
                }
            }
            VStack(spacing: 1) {
                ForEach(model.menuModes(for: display)) { mode in
                    let current = display.currentMode?.modeNumber == mode.modeNumber
                    Button {
                        model.setMode(mode, on: display)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: current ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(current ? Brand.brightTeal : Brand.cardBorder)
                            Text(mode.resolutionLabel).monospacedDigit()
                            if mode.isHiDPI { Badge(text: "HiDPI", color: Brand.brightTeal) }
                            if !mode.isPublic { Badge(text: "HIDDEN", color: Brand.burntOrange) }
                            Spacer()
                            Text(mode.aspectLabel).font(.caption).foregroundStyle(Brand.tertiaryText)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(current ? Brand.brightTeal.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .card()
        }
    }
}

private struct FlowChips: View {
    @Environment(AppModel.self) private var model
    var sets: [DisplaySet]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(sets) { set in
                Button { model.apply(set) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: set.symbol).foregroundStyle(Brand.amber)
                        Text(set.name).lineLimit(1)
                        Spacer(minLength: 0)
                        if let hotkey = set.hotkey { Text(hotkey.description).font(.caption2).foregroundStyle(Brand.tertiaryText) }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .card()
                }
                .buttonStyle(.plain)
            }
        }
    }
}
