import AppKit
import ChibiResCore
import Observation
import ServiceManagement
import SwiftUI

extension Notification.Name {
    static let chibiResDisplaysChanged = Notification.Name("ChibiResDisplaysChanged")
}

private func displayReconfigurationCallback(_ display: CGDirectDisplayID, _ flags: CGDisplayChangeSummaryFlags, _ userInfo: UnsafeMutableRawPointer?) {
    guard !flags.contains(.beginConfigurationFlag) else { return }
    NotificationCenter.default.post(name: .chibiResDisplaysChanged, object: nil)
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var displays: [Display] = []
    private(set) var modes: [CGDirectDisplayID: [DisplayMode]] = [:]
    var selectedDisplayID: CGDirectDisplayID?
    var document: ChibiResDocument
    var lastError: String?
    var pendingRevert: PendingDisplayChange?
    var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    var helperStatus: HelperStatus = .unknown
    private(set) var failedHotkeys: [Hotkey] = []

    private let store = DocumentStore.standard
    private let sessionController = DisplaySessionController()
    private var ruleSnapshots: [String: DisplaySet] = [:]
    private var observers: [NSObjectProtocol] = []
    private var refreshScheduled = false
    private var reconfigRegistered = false
    private var panel: NSPanel?

    private init() {
        document = store.load()
        sessionController.onPendingChangeUpdated = { [weak self] pending in
            guard let self else { return }
            self.pendingRevert = pending
            if pending != nil {
                self.showConfirmationPanel()
            } else {
                self.panel?.orderOut(nil)
            }
        }
        sessionController.onLog = { [weak self] message in
            self?.log(message)
        }

        refresh()
        selectedDisplayID = displays.first?.id
        helperStatus = HelperClient.shared.status

        observers.append(NotificationCenter.default.addObserver(forName: .chibiResDisplaysChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard !self.sessionController.shouldIgnoreReconfigurationCallback() else { return }
                self.scheduleRefresh()
            }
        })
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.applicationActivated(bundleID) }
        })
        observers.append(workspace.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let bundleID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.applicationTerminated(bundleID) }
        })
        registerHotkeys()

        DispatchQueue.main.async { [weak self] in
            self?.startDisplayReconfigurationMonitoring()
        }
    }

    private func startDisplayReconfigurationMonitoring() {
        guard !reconfigRegistered else { return }
        reconfigRegistered = true
        CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback, nil)
    }

    var persistence: ConfigurePersistence { document.persistence == "session" ? .session : .permanent }

    var selectedDisplay: Display? { displays.first { $0.id == selectedDisplayID } ?? displays.first }

    func scheduleRefresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.refreshScheduled = false
                HardwareService.invalidate()
                self.refresh()
            }
        }
    }

    func refresh() {
        displays = DisplayService.displays()
        var all: [CGDirectDisplayID: [DisplayMode]] = [:]
        for display in displays {
            let list = document.showHiddenModes ? DisplayService.allModes(of: display.id) : DisplayService.publicModes(of: display.id)
            all[display.id] = DisplayMode.sortedForPicker(DisplayMode.deduplicated(list))
        }
        modes = all
        if let selectedDisplayID, !displays.contains(where: { $0.id == selectedDisplayID }) {
            self.selectedDisplayID = displays.first?.id
        }
    }

    func modes(for display: Display, hiDPIOnly: Bool = false, refresh: Double? = nil) -> [DisplayMode] {
        (modes[display.id] ?? []).filter { mode in
            (!hiDPIOnly || mode.isHiDPI) && (refresh == nil || abs(mode.refreshRate - (refresh ?? 0)) < 0.5)
        }
    }

    func menuModes(for display: Display) -> [DisplayMode] {
        let list = modes[display.id] ?? []
        let preferred = list.filter { $0.isHiDPI == (display.currentMode?.isHiDPI ?? true) && abs($0.refreshRate - (display.currentMode?.refreshRate ?? 60)) < 0.5 }
        var shown = Array((preferred.isEmpty ? list : preferred).prefix(9))
        if let current = list.first(where: { $0.modeNumber == display.currentMode?.modeNumber }), !shown.contains(current) {
            shown = DisplayMode.sortedForPicker(Array(shown.dropLast()) + [current])
        }
        return shown
    }

    func save() {
        do { try store.save(document) } catch { lastError = "Could not save settings: \(error.localizedDescription)" }
    }

    func log(_ message: String) {
        document.log(message)
        save()
    }

    func setMode(_ mode: DisplayMode, on display: Display, confirm: Bool = true) {
        let outcome = sessionController.setMode(mode, on: display.id, persistence: persistence, confirm: confirm)
        lastError = sessionController.lastError
        if outcome == .applied {
            HardwareService.invalidate()
            refresh()
        }
    }

    func keepPendingMode() {
        sessionController.confirmPendingChange()
    }

    func revertPendingMode() {
        let outcome = sessionController.revertPendingChange()
        lastError = sessionController.lastError
        if outcome == .applied {
            HardwareService.invalidate()
            refresh()
        }
    }

    private func showConfirmationPanel() {
        if panel == nil {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 150), styleMask: [.titled, .nonactivatingPanel, .hudWindow, .utilityWindow], backing: .buffered, defer: false)
            panel.title = "ChibiRes"
            panel.level = .floating
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: ConfirmModeView().environment(self))
            self.panel = panel
        }
        panel?.center()
        panel?.orderFrontRegardless()
    }

    func apply(_ set: DisplaySet) {
        let problems = sessionController.applySet(set, persistence: persistence)
        lastError = problems.isEmpty ? nil : problems.joined(separator: "\n")
        HardwareService.invalidate()
        refresh()
    }

    func captureSet(named name: String) {
        var set = DisplaySetEngine.capture(name: name)
        set.symbol = ["display", "rectangle.on.rectangle", "tv", "film", "doc.richtext", "gamecontroller", "paintpalette"][document.displaySets.count % 7]
        document.displaySets.append(set)
        log("Saved display set “\(name)”")
    }

    func updateSet(_ set: DisplaySet) {
        guard let index = document.displaySets.firstIndex(where: { $0.id == set.id }) else { return }
        document.displaySets[index] = set
        save()
        registerHotkeys()
    }

    func deleteSet(_ set: DisplaySet) {
        document.displaySets.removeAll { $0.id == set.id }
        document.appRules.removeAll { $0.displaySetID == set.id }
        save()
        registerHotkeys()
    }

    func registerHotkeys() {
        let bindings = document.displaySets.compactMap { set -> (Hotkey, () -> Void)? in
            guard let hotkey = set.hotkey else { return nil }
            let id = set.id
            return (hotkey, {
                if let current = AppModel.shared.document.displaySets.first(where: { $0.id == id }) { AppModel.shared.apply(current) }
            })
        }
        failedHotkeys = HotkeyCenter.shared.register(bindings)
    }

    private func applicationActivated(_ bundleID: String?) {
        guard sessionController.pendingChange == nil else { return }
        guard let bundleID, let rule = document.appRules.first(where: { $0.bundleIdentifier == bundleID }),
              let set = document.displaySets.first(where: { $0.id == rule.displaySetID }) else { return }
        if rule.revertOnQuit, ruleSnapshots[bundleID] == nil {
            ruleSnapshots[bundleID] = DisplaySetEngine.capture(name: "Before \(rule.appName)")
        }
        apply(set)
    }

    private func applicationTerminated(_ bundleID: String?) {
        guard sessionController.pendingChange == nil else { return }
        guard let bundleID, let snapshot = ruleSnapshots.removeValue(forKey: bundleID) else { return }
        apply(snapshot)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            lastError = "Launch at login: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setRotation(_ degrees: Int, display: Display, confirm: Bool = true) {
        let outcome = sessionController.setRotation(degrees, display: display.id, confirm: confirm)
        lastError = sessionController.lastError
        if outcome == .applied {
            HardwareService.invalidate()
            refresh()
        }
    }

    func setMirroring(_ display: Display, master: Display?, confirm: Bool = true) {
        let outcome = sessionController.setMirroring(display.id, master: master?.id, confirm: confirm)
        lastError = sessionController.lastError
        if outcome == .applied {
            HardwareService.invalidate()
            refresh()
        }
    }

    func setEnabled(_ enabled: Bool, display: Display, confirm: Bool = true) {
        let outcome = sessionController.setEnabled(enabled, display: display.id, confirm: confirm && !enabled)
        lastError = sessionController.lastError
        if outcome == .applied {
            HardwareService.invalidate()
            refresh()
        }
    }

    func setMain(_ display: Display) {
        let outcome = sessionController.setMain(display.id)
        lastError = sessionController.lastError
        if outcome == .applied {
            HardwareService.invalidate()
            refresh()
        }
    }

    func arrange(_ origins: [CGDirectDisplayID: CGPoint]) {
        let outcome = sessionController.arrange(origins)
        lastError = sessionController.lastError
        if outcome == .applied {
            HardwareService.invalidate()
            refresh()
        }
    }

    func refreshHelperStatus() { helperStatus = HelperClient.shared.status }

    func installHelper() {
        do { try HelperClient.shared.register() } catch { lastError = "Helper: \(error.localizedDescription)" }
        refreshHelperStatus()
        if helperStatus == .requiresApproval { HelperClient.shared.openLoginItemsSettings() }
    }

    func installCustomResolutions(_ record: CustomResolutionRecord) async {
        let override = DisplayOverride(vendorID: record.identity.vendor, productID: record.identity.model, productName: record.displayName, resolutions: record.resolutions)
        do {
            try await HelperClient.shared.install(override)
            if let index = document.customResolutions.firstIndex(where: { $0.identity == record.identity }) { document.customResolutions[index] = record } else { document.customResolutions.append(record) }
            log("Installed \(record.resolutions.count) custom resolution(s) for \(record.displayName). They appear after the display reconnects or you log out and back in.")
        } catch { lastError = error.localizedDescription }
    }

    func removeCustomResolutions(_ record: CustomResolutionRecord) async {
        do {
            try await HelperClient.shared.removeOverride(vendorID: record.identity.vendor, productID: record.identity.model)
            document.customResolutions.removeAll { $0.identity == record.identity }
            log("Removed custom resolutions for \(record.displayName)")
        } catch { lastError = error.localizedDescription }
    }
}
