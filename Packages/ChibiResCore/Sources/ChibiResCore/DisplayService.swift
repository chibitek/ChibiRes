import AppKit
import CoreGraphics
import Foundation

public enum DisplayError: LocalizedError, Equatable {
    case cg(String, CGError)
    case privateAPIUnavailable(String)
    case modeNotFound
    case wouldDisableLastDisplay
    case notSupported(String)

    public var errorDescription: String? {
        switch self {
        case .cg(let call, let error): "\(call) failed (CGError \(error.rawValue))"
        case .privateAPIUnavailable(let name): "\(name) is not available on this macOS"
        case .modeNotFound: "That mode is not offered by the display"
        case .wouldDisableLastDisplay: "Refusing to disable the last active display"
        case .notSupported(let what): "\(what) is not supported on this display"
        }
    }
}

public enum ConfigurePersistence: Sendable {
    case session
    case permanent

    var cg: CGConfigureOption { self == .session ? .forSession : .permanently }
}

@MainActor
public enum DisplayService {
    public static func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    public static func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    public static func displays() -> [Display] {
        let names = Dictionary(uniqueKeysWithValues: NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return (CGDirectDisplayID(number.uint32Value), screen.localizedName)
        })
        return onlineDisplayIDs().map { id in
            let mirror = CGDisplayMirrorsDisplay(id)
            return Display(
                id: id,
                identity: DisplayIdentity(displayID: id),
                name: names[id] ?? HardwareService.edid(for: id)?.displayName ?? (CGDisplayIsBuiltin(id) != 0 ? "Built-in Display" : "Display \(id)"),
                bounds: CGDisplayBounds(id),
                isMain: CGDisplayIsMain(id) != 0,
                isBuiltin: CGDisplayIsBuiltin(id) != 0,
                isActive: CGDisplayIsActive(id) != 0,
                isOnline: CGDisplayIsOnline(id) != 0,
                mirrorOf: mirror == kCGNullDirectDisplay ? nil : mirror,
                rotation: CGDisplayRotation(id),
                physicalSizeMM: CGDisplayScreenSize(id),
                currentMode: currentMode(of: id)
            )
        }.sorted { ($0.isMain ? 0 : 1, $0.bounds.minX) < ($1.isMain ? 0 : 1, $1.bounds.minX) }
    }

    public static func currentMode(of display: CGDirectDisplayID) -> DisplayMode? {
        guard let mode = CGDisplayCopyDisplayMode(display) else { return nil }
        var result = convert(mode)
        if let get = PrivateAPI.getCurrentMode {
            var number: Int32 = 0
            if get(display, &number) == 0 { result.modeNumber = number }
        }
        return result
    }

    private static func cgModes(of display: CGDirectDisplayID) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        var modes = CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode] ?? []
        if let current = CGDisplayCopyDisplayMode(display), !modes.contains(where: { $0.ioDisplayModeID == current.ioDisplayModeID }) {
            modes.insert(current, at: 0)
        }
        return modes
    }

    public static func publicModes(of display: CGDirectDisplayID) -> [DisplayMode] {
        cgModes(of: display).map(convert)
    }

    public static func allModes(of display: CGDirectDisplayID) -> [DisplayMode] {
        let visible = publicModes(of: display)
        guard let countFn = PrivateAPI.getModeCount, let describe = PrivateAPI.getModeDescription else { return visible }
        var count: Int32 = 0
        guard countFn(display, &count) == 0, count > 0 else { return visible }
        let visibleNumbers = Set(visible.map(\.modeNumber))
        var buffer = [UInt8](repeating: 0, count: Int(RawModeDescription.length))
        var hidden: [DisplayMode] = []
        for index in 0..<count {
            let ok = buffer.withUnsafeMutableBytes { raw in
                describe(display, index, raw.baseAddress!, RawModeDescription.length) == 0
            }
            guard ok, let description = buffer.withUnsafeBytes({ RawModeDescription(bytes: $0) }) else { continue }
            if !visibleNumbers.contains(description.modeNumber) { hidden.append(description.mode) }
        }
        return visible + hidden
    }

    private static func convert(_ mode: CGDisplayMode) -> DisplayMode {
        DisplayMode(
            modeNumber: mode.ioDisplayModeID,
            width: mode.width,
            height: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: mode.refreshRate,
            depth: 8,
            isUsableForDesktop: mode.isUsableForDesktopGUI(),
            isPublic: true
        )
    }

    private static func withConfiguration(persistence: ConfigurePersistence, _ body: (CGDisplayConfigRef?) throws -> Void) throws {
        var config: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&config)
        guard begin == .success else { throw DisplayError.cg("CGBeginDisplayConfiguration", begin) }
        do {
            try body(config)
        } catch {
            CGCancelDisplayConfiguration(config)
            throw error
        }
        let complete = CGCompleteDisplayConfiguration(config, persistence.cg)
        guard complete == .success else { throw DisplayError.cg("CGCompleteDisplayConfiguration", complete) }
    }

    public static func setMode(_ mode: DisplayMode, on display: CGDirectDisplayID, persistence: ConfigurePersistence = .permanent) throws {
        if let cgMode = cgModes(of: display).first(where: { $0.ioDisplayModeID == mode.modeNumber && $0.width == mode.width && $0.pixelWidth == mode.pixelWidth }) {
            try withConfiguration(persistence: persistence) { config in
                let result = CGConfigureDisplayWithDisplayMode(config, display, cgMode, nil)
                guard result == .success else { throw DisplayError.cg("CGConfigureDisplayWithDisplayMode", result) }
            }
            return
        }
        guard let configure = PrivateAPI.configureMode else { throw DisplayError.privateAPIUnavailable("CGSConfigureDisplayMode") }
        try withConfiguration(persistence: persistence) { config in
            let result = configure(config, display, mode.modeNumber)
            guard result == 0 else { throw DisplayError.cg("CGSConfigureDisplayMode", CGError(rawValue: result) ?? .failure) }
        }
    }

    public static func setOrigin(_ origin: CGPoint, for display: CGDirectDisplayID) throws {
        try withConfiguration(persistence: .permanent) { config in
            let result = CGConfigureDisplayOrigin(config, display, Int32(origin.x.rounded()), Int32(origin.y.rounded()))
            guard result == .success else { throw DisplayError.cg("CGConfigureDisplayOrigin", result) }
        }
    }

    public static func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws {
        try withConfiguration(persistence: .permanent) { config in
            for (display, origin) in origins {
                let result = CGConfigureDisplayOrigin(config, display, Int32(origin.x.rounded()), Int32(origin.y.rounded()))
                guard result == .success else { throw DisplayError.cg("CGConfigureDisplayOrigin", result) }
            }
        }
    }

    public static func mirror(_ display: CGDirectDisplayID, of master: CGDirectDisplayID?) throws {
        try withConfiguration(persistence: .permanent) { config in
            let result = CGConfigureDisplayMirrorOfDisplay(config, display, master ?? kCGNullDirectDisplay)
            guard result == .success else { throw DisplayError.cg("CGConfigureDisplayMirrorOfDisplay", result) }
        }
    }

    public static func mirrorAll(to master: CGDirectDisplayID) throws {
        try withConfiguration(persistence: .permanent) { config in
            for display in onlineDisplayIDs() where display != master {
                let result = CGConfigureDisplayMirrorOfDisplay(config, display, master)
                guard result == .success else { throw DisplayError.cg("CGConfigureDisplayMirrorOfDisplay", result) }
            }
        }
    }

    public static func stopAllMirroring() throws {
        try withConfiguration(persistence: .permanent) { config in
            for display in onlineDisplayIDs() where CGDisplayMirrorsDisplay(display) != kCGNullDirectDisplay {
                let result = CGConfigureDisplayMirrorOfDisplay(config, display, kCGNullDirectDisplay)
                guard result == .success else { throw DisplayError.cg("CGConfigureDisplayMirrorOfDisplay", result) }
            }
        }
    }

    public static func setEnabled(_ enabled: Bool, display: CGDirectDisplayID) throws {
        if !enabled {
            let remaining = activeDisplayIDs().filter { $0 != display && CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
            guard !remaining.isEmpty else { throw DisplayError.wouldDisableLastDisplay }
        }
        guard let configure = PrivateAPI.configureEnabled else { throw DisplayError.privateAPIUnavailable("CGSConfigureDisplayEnabled") }
        try withConfiguration(persistence: .permanent) { config in
            let result = configure(config, display, enabled)
            guard result == 0 else { throw DisplayError.cg("CGSConfigureDisplayEnabled", CGError(rawValue: result) ?? .failure) }
        }
    }

    public static func setMain(_ display: CGDirectDisplayID) throws {
        let current = CGDisplayBounds(display).origin
        var origins: [CGDirectDisplayID: CGPoint] = [:]
        for id in activeDisplayIDs() {
            let bounds = CGDisplayBounds(id)
            origins[id] = CGPoint(x: bounds.minX - current.x, y: bounds.minY - current.y)
        }
        try setOrigins(origins)
    }
}
