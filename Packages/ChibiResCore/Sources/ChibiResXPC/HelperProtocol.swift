import Foundation

public enum HelperConstants {
    public static let machServiceName = "com.chibitek.ChibiRes.Helper"
    public static let daemonPlistName = "com.chibitek.ChibiRes.Helper.plist"
    public static let appIdentifier = "com.chibitek.ChibiRes"
    public static let helperIdentifier = "com.chibitek.ChibiRes.Helper"
    public static let teamIdentifier = "DF9FB764AR"
    public static let overridesRoot = "/Library/Displays/Contents/Resources/Overrides"

    public static func codeRequirement(identifier: String) -> String {
        "identifier \"\(identifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(teamIdentifier)\""
    }
}

@objc public protocol ChibiResHelperProtocol {
    func version(reply: @escaping @Sendable (String) -> Void)
    func installOverride(vendorID: UInt32, productID: UInt32, plist: Data, reply: @escaping @Sendable (String?) -> Void)
    func removeOverride(vendorID: UInt32, productID: UInt32, reply: @escaping @Sendable (String?) -> Void)
}
