@preconcurrency import ColorSync
import CoreGraphics
import Foundation

public struct ColorProfile: Hashable, Identifiable, Sendable {
    public var url: URL
    public var name: String
    public var id: URL { url }
}

@MainActor
public enum ColorProfileService {
    public static func availableProfiles() -> [ColorProfile] {
        let roots = ["/System/Library/ColorSync/Profiles", "/Library/ColorSync/Profiles", NSHomeDirectory() + "/Library/ColorSync/Profiles"]
        var profiles: [ColorProfile] = []
        for root in roots {
            guard let enumerator = FileManager.default.enumerator(at: URL(fileURLWithPath: root), includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in enumerator where ["icc", "icm"].contains(url.pathExtension.lowercased()) {
                profiles.append(ColorProfile(url: url, name: profileName(url) ?? url.deletingPathExtension().lastPathComponent))
            }
        }
        return profiles.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func profileName(_ url: URL) -> String? {
        guard let profile = ColorSyncProfileCreateWithURL(url as CFURL, nil)?.takeRetainedValue() else { return nil }
        return ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue() as String?
    }

    private static func deviceUUID(_ display: CGDirectDisplayID) -> CFUUID? {
        CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue()
    }

    public static func currentProfileURL(for display: CGDirectDisplayID) -> URL? {
        guard let uuid = deviceUUID(display),
              let info = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid)?.takeRetainedValue() as? [String: Any] else { return nil }
        let profiles = (info[kColorSyncCustomProfiles.takeUnretainedValue() as String] as? [String: Any]) ?? (info[kColorSyncFactoryProfiles.takeUnretainedValue() as String] as? [String: Any])
        let defaultID = (profiles?[kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String] as? String) ?? "1"
        if let url = profiles?[defaultID] as? URL { return url }
        if let entry = profiles?[defaultID] as? [String: Any] { return entry[kColorSyncDeviceProfileURL.takeUnretainedValue() as String] as? URL }
        return nil
    }

    @discardableResult
    public static func setProfile(_ url: URL, for display: CGDirectDisplayID) -> Bool {
        guard let uuid = deviceUUID(display) else { return false }
        let profiles = [kColorSyncDeviceDefaultProfileID.takeUnretainedValue() as String: url as CFURL] as CFDictionary
        return ColorSyncDeviceSetCustomProfiles(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid, profiles)
    }
}
