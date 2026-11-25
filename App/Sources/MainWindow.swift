import ChibiResCore
import SwiftUI

enum SidebarItem: Hashable {
    case display(CGDirectDisplayID)
    case sets
    case rules
    case custom
    case history
    case settings
}

struct MainWindow: View {
    @Environment(AppModel.self) private var model
    @State private var selection: SidebarItem? = nil

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Displays") {
                    ForEach(model.displays) { display in
                        Label {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(display.name)
                                if let mode = display.currentMode {
                                    Text("\(mode.resolutionLabel) · \(mode.refreshLabel)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } icon: {
                            Image(systemName: display.isBuiltin ? "laptopcomputer" : "display")
                        }
                        .tag(SidebarItem.display(display.id))
                    }
                }
                Section("Automation") {
                    Label("Display Sets", systemImage: "rectangle.3.group").tag(SidebarItem.sets)
                    Label("App Rules", systemImage: "app.badge").tag(SidebarItem.rules)
                    Label("Custom Resolutions", systemImage: "aspectratio").tag(SidebarItem.custom)
                }
                Section("ChibiRes") {
                    Label("History", systemImage: "clock.arrow.circlepath").tag(SidebarItem.history)
                    Label("Settings", systemImage: "gearshape").tag(SidebarItem.settings)
                }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
            .tint(Brand.brightTeal)
        } detail: {
            ZStack {
                Brand.canvas.ignoresSafeArea()
                detail
            }
            .overlay(alignment: .bottom) { errorBanner }
        }
        .tint(Brand.brightTeal)
        .onAppear {
            if selection == nil, let first = model.displays.first { selection = .display(first.id) }
        }
        .onChange(of: selection) { _, newValue in
            if case .display(let id) = newValue { model.selectedDisplayID = id }
        }
        .onChange(of: model.selectedDisplayID) { _, newValue in
            if let newValue, case .display = selection { selection = .display(newValue) }
        }
    }

    @ViewBuilder private var detail: some View {
        switch selection {
        case .sets: DisplaySetsView()
        case .rules: AppRulesView()
        case .custom: CustomResolutionsView()
        case .history: HistoryView()
        case .settings: SettingsView()
        default: DisplaysView()
        }
    }

    @ViewBuilder private var errorBanner: some View {
        if let error = model.lastError {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Brand.burntOrange)
                Text(error).font(.callout).textSelection(.enabled)
                Spacer()
                Button { model.lastError = nil } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
            }
            .padding(12)
            .card()
            .padding(16)
        }
    }
}

struct DisplaysView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    SectionHeader(title: "Arrangement", subtitle: "Drag displays to rearrange them. The display with the menu bar is your main display.")
                    Button { model.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                }
                ArrangementCanvas()
                    .frame(height: 250)
                    .card()
                if let display = model.selectedDisplay {
                    DisplayDetailView(display: display)
                        .id(display.id)
                }
            }
            .padding(24)
        }
    }
}
