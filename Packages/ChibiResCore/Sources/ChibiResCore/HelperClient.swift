import Foundation
import ServiceManagement

public enum HelperStatus: String, Sendable {
    case notRegistered = "Not installed"
    case enabled = "Running"
    case requiresApproval = "Needs approval in System Settings › Login Items"
    case notFound = "Helper missing from app bundle"
    case unknown = "Unknown"
}

public enum HelperError: LocalizedError {
    case connection(String)
    case helper(String)

    public var errorDescription: String? {
        switch self {
        case .connection(let message): "Could not reach the ChibiRes helper: \(message)"
        case .helper(let message): message
        }
    }
}

@MainActor
public final class HelperClient {
    public static let shared = HelperClient()

    private var service: SMAppService { SMAppService.daemon(plistName: HelperConstants.daemonPlistName) }

    public var status: HelperStatus {
        switch service.status {
        case .notRegistered: .notRegistered
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notFound: .notFound
        @unknown default: .unknown
        }
    }

    public func register() throws {
        try service.register()
    }

    public func unregister() async throws {
        try await service.unregister()
    }

    public func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func proxy(_ onError: @escaping @Sendable (Error) -> Void) -> (ChibiResHelperProtocol, NSXPCConnection)? {
        let connection = NSXPCConnection(machServiceName: HelperConstants.machServiceName, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: ChibiResHelperProtocol.self)
        connection.setCodeSigningRequirement(HelperConstants.codeRequirement(identifier: HelperConstants.helperIdentifier))
        connection.resume()
        guard let proxy = connection.remoteObjectProxyWithErrorHandler(onError) as? ChibiResHelperProtocol else {
            connection.invalidate()
            return nil
        }
        return (proxy, connection)
    }

    private func call(_ body: @escaping (ChibiResHelperProtocol, @escaping @Sendable (String?) -> Void) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let once = OnceFlag()
            guard let (proxy, connection) = proxy({ error in
                if once.claim() { continuation.resume(throwing: HelperError.connection(error.localizedDescription)) }
            }) else {
                continuation.resume(throwing: HelperError.connection("no proxy"))
                return
            }
            let box = ConnectionBox(connection)
            body(proxy) { failure in
                box.connection.invalidate()
                guard once.claim() else { return }
                if let failure { continuation.resume(throwing: HelperError.helper(failure)) } else { continuation.resume() }
            }
        }
    }

    public func version() async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let once = OnceFlag()
            guard let (proxy, connection) = proxy({ error in
                if once.claim() { continuation.resume(throwing: HelperError.connection(error.localizedDescription)) }
            }) else {
                continuation.resume(throwing: HelperError.connection("no proxy"))
                return
            }
            let box = ConnectionBox(connection)
            proxy.version { value in
                box.connection.invalidate()
                if once.claim() { continuation.resume(returning: value) }
            }
        }
    }

    public func install(_ override: DisplayOverride) async throws {
        let plist = try override.propertyList()
        try await call { proxy, reply in proxy.installOverride(vendorID: override.vendorID, productID: override.productID, plist: plist, reply: reply) }
    }

    public func removeOverride(vendorID: UInt32, productID: UInt32) async throws {
        try await call { proxy, reply in proxy.removeOverride(vendorID: vendorID, productID: productID, reply: reply) }
    }

    public static func installedOverride(vendorID: UInt32, productID: UInt32) -> DisplayOverride? {
        let url = URL(fileURLWithPath: HelperConstants.overridesRoot).appendingPathComponent(DisplayOverride.relativePath(vendorID: vendorID, productID: productID))
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? DisplayOverride.validated(plist: data, vendorID: vendorID, productID: productID)
    }
}

final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}

final class ConnectionBox: @unchecked Sendable {
    let connection: NSXPCConnection
    init(_ connection: NSXPCConnection) { self.connection = connection }
}
