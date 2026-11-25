import CoreGraphics
import Foundation
import IOKit

@MainActor
public enum HardwareService {
    private struct AVService {
        let service: CFTypeRef
        let edid: EDID?
        let location: String?
    }

    private static var cachedServices: [AVService]?

    public static func invalidate() { cachedServices = nil }

    private static func services() -> [AVService] {
        if let cachedServices { return cachedServices }
        var found: [AVService] = []
        if let create = PrivateAPI.avCreate {
            var iterator: io_iterator_t = 0
            if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS {
                while case let entry = IOIteratorNext(iterator), entry != 0 {
                    defer { IOObjectRelease(entry) }
                    let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
                    guard let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue() else { continue }
                    found.append(AVService(service: service, edid: copyEDID(service), location: location))
                }
                IOObjectRelease(iterator)
            }
        }
        cachedServices = found
        return found
    }

    private static func copyEDID(_ service: CFTypeRef) -> EDID? {
        guard let copy = PrivateAPI.avCopyEDID else { return nil }
        var data: Unmanaged<CFData>?
        guard copy(service, &data) == kIOReturnSuccess, let edidData = data?.takeRetainedValue() as Data? else { return nil }
        return try? EDID(data: edidData)
    }

    private static func registryEDIDs() -> [EDID] {
        var results: [EDID] = []
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IODisplayConnect"), &iterator) == KERN_SUCCESS else { return [] }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            if let data = IORegistryEntrySearchCFProperty(entry, kIOServicePlane, "IODisplayEDID" as CFString, kCFAllocatorDefault, IOOptionBits(kIORegistryIterateRecursively)) as? Data,
               let edid = try? EDID(data: data) {
                results.append(edid)
            }
        }
        IOObjectRelease(iterator)
        return results
    }

    private static func score(_ edid: EDID, _ identity: DisplayIdentity) -> Int {
        guard UInt32(edid.vendorID) == identity.vendor, UInt32(edid.productCode) == identity.model else { return 0 }
        return edid.serialNumber == identity.serial ? 2 : 1
    }

    private static func service(for display: CGDirectDisplayID) -> AVService? {
        let identity = DisplayIdentity(displayID: display)
        let candidates = services()
        if CGDisplayIsBuiltin(display) != 0, let embedded = candidates.first(where: { $0.location == "Embedded" }) {
            return embedded
        }
        return candidates
            .map { ($0, $0.edid.map { score($0, identity) } ?? 0) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }?.0
    }

    public static func edid(for display: CGDirectDisplayID) -> EDID? {
        if let edid = service(for: display)?.edid { return edid }
        let identity = DisplayIdentity(displayID: display)
        return registryEDIDs().map { ($0, score($0, identity)) }.filter { $0.1 > 0 }.max { $0.1 < $1.1 }?.0
    }

    public static func supportsDDC(_ display: CGDirectDisplayID) -> Bool {
        CGDisplayIsBuiltin(display) == 0 && service(for: display) != nil && PrivateAPI.avWriteI2C != nil && PrivateAPI.avReadI2C != nil
    }

    public static func readVCP(_ code: VCPCode, display: CGDirectDisplayID) async -> VCPValue? {
        guard CGDisplayIsBuiltin(display) == 0, let av = service(for: display), let write = PrivateAPI.avWriteI2C, let read = PrivateAPI.avReadI2C else { return nil }
        for _ in 0..<3 {
            var request = DDCPacket.getRequest(code.rawValue)
            let wrote = request.withUnsafeMutableBytes { write(av.service, DDCPacket.chipAddress, UInt32(DDCPacket.hostAddress), $0.baseAddress!, UInt32($0.count)) }
            guard wrote == kIOReturnSuccess else { continue }
            try? await Task.sleep(for: .milliseconds(50))
            var reply = [UInt8](repeating: 0, count: 12)
            let got = reply.withUnsafeMutableBytes { read(av.service, DDCPacket.chipAddress, 0, $0.baseAddress!, UInt32($0.count)) }
            if got == kIOReturnSuccess, let value = DDCPacket.parseReply(reply, code: code.rawValue) { return value }
            try? await Task.sleep(for: .milliseconds(30))
        }
        return nil
    }

    @discardableResult
    public static func writeVCP(_ code: VCPCode, value: Int, display: CGDirectDisplayID) -> Bool {
        guard CGDisplayIsBuiltin(display) == 0, let av = service(for: display), let write = PrivateAPI.avWriteI2C else { return false }
        var request = DDCPacket.setRequest(code.rawValue, value: UInt16(clamping: max(0, value)))
        return request.withUnsafeMutableBytes { write(av.service, DDCPacket.chipAddress, UInt32(DDCPacket.hostAddress), $0.baseAddress!, UInt32($0.count)) } == kIOReturnSuccess
    }

    public static func builtinBrightness(_ display: CGDirectDisplayID) -> Float? {
        guard let get = PrivateAPI.getBrightness else { return nil }
        var value: Float = 0
        return get(display, &value) == 0 ? value : nil
    }

    @discardableResult
    public static func setBuiltinBrightness(_ value: Float, display: CGDirectDisplayID) -> Bool {
        guard let set = PrivateAPI.setBrightness else { return false }
        return set(display, min(1, max(0, value))) == 0
    }

    public static func setVirtualEDID(_ data: Data?, display: CGDirectDisplayID) throws {
        guard let apply = PrivateAPI.avSetVirtualEDID else { throw DisplayError.privateAPIUnavailable("IOAVServiceSetVirtualEDIDMode") }
        guard let av = service(for: display) else { throw DisplayError.notSupported("Virtual EDID") }
        if let data { _ = try EDID(data: data) }
        let result = apply(av.service, data == nil ? 0 : 1, data as CFData?)
        guard result == kIOReturnSuccess else { throw DisplayError.cg("IOAVServiceSetVirtualEDIDMode", CGError(rawValue: Int32(bitPattern: UInt32(bitPattern: result))) ?? .failure) }
        invalidate()
    }
}
