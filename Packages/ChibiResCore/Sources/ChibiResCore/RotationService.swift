import CoreGraphics
import Foundation

@MainActor
public enum RotationService {
    nonisolated(unsafe) private static let framework = dlopen("/System/Library/PrivateFrameworks/MonitorPanel.framework/MonitorPanel", RTLD_LAZY)

    private static func panelDisplay(for display: CGDirectDisplayID) -> NSObject? {
        guard framework != nil, let managerClass = NSClassFromString("MPDisplayMgr") as? NSObject.Type else { return nil }
        let manager = managerClass.init()
        guard let displays = manager.value(forKey: "displays") as? [NSObject] else { return nil }
        return displays.first { ($0.value(forKey: "displayID") as? NSNumber)?.uint32Value == display }
    }

    public static var isAvailable: Bool {
        guard framework != nil, let cls = NSClassFromString("MPDisplay") else { return false }
        return class_getInstanceMethod(cls, NSSelectorFromString("setOrientation:")) != nil
    }

    public static func currentRotation(of display: CGDirectDisplayID) -> Int {
        Int(CGDisplayRotation(display).rounded())
    }

    public static func canRotate(_ display: CGDirectDisplayID) -> Bool {
        guard let panel = panelDisplay(for: display) else { return false }
        let selector = NSSelectorFromString("canChangeOrientation")
        guard panel.responds(to: selector) else { return isAvailable }
        return (panel.value(forKey: "canChangeOrientation") as? Bool) ?? false
    }

    public static func setRotation(_ degrees: Int, display: CGDirectDisplayID) throws {
        guard [0, 90, 180, 270].contains(degrees) else { throw DisplayError.notSupported("Rotation of \(degrees)°") }
        if currentRotation(of: display) == degrees { return }
        guard let panel = panelDisplay(for: display) else { throw DisplayError.privateAPIUnavailable("MonitorPanel MPDisplay") }
        let selector = NSSelectorFromString("setOrientation:")
        guard panel.responds(to: selector) else { throw DisplayError.privateAPIUnavailable("MPDisplay setOrientation:") }
        typealias SetOrientation = @convention(c) (NSObject, Selector, Int32) -> Void
        let implementation = unsafeBitCast(panel.method(for: selector), to: SetOrientation.self)
        implementation(panel, selector, Int32(degrees))
        guard waitForRotation(display: display, degrees: degrees, timeout: 4) else {
            throw DisplayError.notSupported("Display did not rotate to \(degrees)°")
        }
    }

    @discardableResult
    public static func waitForRotation(display: CGDirectDisplayID, degrees: Int, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if currentRotation(of: display) == degrees { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return currentRotation(of: display) == degrees
    }
}
