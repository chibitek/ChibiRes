import CoreGraphics
import Foundation
import IOKit

enum PrivateAPI {
    nonisolated(unsafe) private static let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
    nonisolated(unsafe) private static let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    nonisolated(unsafe) private static let displayServices = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    nonisolated(unsafe) private static let ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)

    private static func load<T>(_ name: String, from handle: UnsafeMutableRawPointer?, as type: T.Type) -> T? {
        guard let pointer = dlsym(handle ?? defaultHandle, name) ?? dlsym(defaultHandle, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    typealias GetModeCount = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Int32>) -> Int32
    typealias GetModeDescription = @convention(c) (CGDirectDisplayID, Int32, UnsafeMutableRawPointer, Int32) -> Int32
    typealias GetCurrentMode = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Int32>) -> Int32
    typealias ConfigureMode = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Int32) -> Int32
    typealias ConfigureEnabled = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> Int32
    typealias AVCreate = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias AVCopyEDID = @convention(c) (CFTypeRef, UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
    typealias AVI2C = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    typealias AVVirtualEDID = @convention(c) (CFTypeRef, UInt32, CFData?) -> IOReturn
    typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    typealias CanChangeBrightness = @convention(c) (CGDirectDisplayID) -> Bool

    static let getModeCount = load("CGSGetNumberOfDisplayModes", from: skyLight, as: GetModeCount.self)
    static let getModeDescription = load("CGSGetDisplayModeDescriptionOfLength", from: skyLight, as: GetModeDescription.self)
    static let getCurrentMode = load("CGSGetCurrentDisplayMode", from: skyLight, as: GetCurrentMode.self)
    static let configureMode = load("CGSConfigureDisplayMode", from: skyLight, as: ConfigureMode.self)
    static let configureEnabled = load("CGSConfigureDisplayEnabled", from: skyLight, as: ConfigureEnabled.self)
    static let avCreate = load("IOAVServiceCreateWithService", from: ioKit, as: AVCreate.self)
    static let avCopyEDID = load("IOAVServiceCopyEDID", from: ioKit, as: AVCopyEDID.self)
    static let avReadI2C = load("IOAVServiceReadI2C", from: ioKit, as: AVI2C.self)
    static let avWriteI2C = load("IOAVServiceWriteI2C", from: ioKit, as: AVI2C.self)
    static let avSetVirtualEDID = load("IOAVServiceSetVirtualEDIDMode", from: ioKit, as: AVVirtualEDID.self)
    static let getBrightness = load("DisplayServicesGetBrightness", from: displayServices, as: GetBrightness.self)
    static let setBrightness = load("DisplayServicesSetBrightness", from: displayServices, as: SetBrightness.self)
    static let canChangeBrightness = load("DisplayServicesCanChangeBrightness", from: displayServices, as: CanChangeBrightness.self)

    static var availability: [String: Bool] {
        [
            "CGSGetNumberOfDisplayModes": getModeCount != nil,
            "CGSGetDisplayModeDescriptionOfLength": getModeDescription != nil,
            "CGSGetCurrentDisplayMode": getCurrentMode != nil,
            "CGSConfigureDisplayMode": configureMode != nil,
            "CGSConfigureDisplayEnabled": configureEnabled != nil,
            "IOAVServiceCreateWithService": avCreate != nil,
            "IOAVServiceCopyEDID": avCopyEDID != nil,
            "IOAVServiceReadI2C": avReadI2C != nil,
            "IOAVServiceWriteI2C": avWriteI2C != nil,
            "IOAVServiceSetVirtualEDIDMode": avSetVirtualEDID != nil,
            "DisplayServicesGetBrightness": getBrightness != nil,
            "DisplayServicesSetBrightness": setBrightness != nil
        ]
    }
}

public enum PrivateAPIReport {
    public static var availability: [String: Bool] { PrivateAPI.availability }
}
