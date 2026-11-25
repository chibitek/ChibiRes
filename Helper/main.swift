import ChibiResXPC
import Foundation

final class HelperService: NSObject, ChibiResHelperProtocol {
    private let fileManager = FileManager.default

    private func directory(vendorID: UInt32, productID: UInt32) -> URL {
        URL(fileURLWithPath: HelperConstants.overridesRoot, isDirectory: true)
            .appendingPathComponent(String(format: "DisplayVendorID-%x", vendorID), isDirectory: true)
    }

    private func file(vendorID: UInt32, productID: UInt32) -> URL {
        directory(vendorID: vendorID, productID: productID).appendingPathComponent(String(format: "DisplayProductID-%x", productID))
    }

    func version(reply: @escaping @Sendable (String) -> Void) {
        reply(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
    }

    func installOverride(vendorID: UInt32, productID: UInt32, plist: Data, reply: @escaping @Sendable (String?) -> Void) {
        do {
            let override = try DisplayOverride.validated(plist: plist, vendorID: vendorID, productID: productID)
            let directory = directory(vendorID: vendorID, productID: productID)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755, .ownerAccountID: 0, .groupOwnerAccountID: 0])
            let target = file(vendorID: vendorID, productID: productID)
            try override.propertyList().write(to: target, options: .atomic)
            try fileManager.setAttributes([.posixPermissions: 0o644, .ownerAccountID: 0, .groupOwnerAccountID: 0], ofItemAtPath: target.path)
            reply(nil)
        } catch {
            reply("Override rejected: \(error)")
        }
    }

    func removeOverride(vendorID: UInt32, productID: UInt32, reply: @escaping @Sendable (String?) -> Void) {
        let target = file(vendorID: vendorID, productID: productID)
        do {
            if fileManager.fileExists(atPath: target.path) { try fileManager.removeItem(at: target) }
            let directory = directory(vendorID: vendorID, productID: productID)
            if (try? fileManager.contentsOfDirectory(atPath: directory.path))?.isEmpty == true { try fileManager.removeItem(at: directory) }
            reply(nil)
        } catch {
            reply("Could not remove override: \(error.localizedDescription)")
        }
    }
}

final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: ChibiResHelperProtocol.self)
        connection.exportedObject = HelperService()
        connection.resume()
        return true
    }
}

let delegate = ListenerDelegate()
let listener = NSXPCListener(machServiceName: HelperConstants.machServiceName)
listener.setConnectionCodeSigningRequirement(HelperConstants.codeRequirement(identifier: HelperConstants.appIdentifier))
listener.delegate = delegate
listener.resume()
RunLoop.main.run()
