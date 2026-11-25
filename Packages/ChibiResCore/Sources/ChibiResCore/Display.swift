import CoreGraphics
import Foundation

public struct DisplayIdentity: Hashable, Codable, Sendable, CustomStringConvertible {
    public var vendor: UInt32
    public var model: UInt32
    public var serial: UInt32

    public init(vendor: UInt32, model: UInt32, serial: UInt32) {
        self.vendor = vendor
        self.model = model
        self.serial = serial
    }

    public init(displayID: CGDirectDisplayID) {
        self.init(vendor: CGDisplayVendorNumber(displayID), model: CGDisplayModelNumber(displayID), serial: CGDisplaySerialNumber(displayID))
    }

    public var description: String { String(format: "%04X:%04X:%08X", vendor, model, serial) }
}

public struct Display: Identifiable, Hashable, Sendable {
    public var id: CGDirectDisplayID
    public var identity: DisplayIdentity
    public var name: String
    public var bounds: CGRect
    public var isMain: Bool
    public var isBuiltin: Bool
    public var isActive: Bool
    public var isOnline: Bool
    public var mirrorOf: CGDirectDisplayID?
    public var rotation: Double
    public var physicalSizeMM: CGSize
    public var currentMode: DisplayMode?

    public var isMirrored: Bool { mirrorOf != nil }
    public var diagonalInches: Double {
        let mm = (physicalSizeMM.width * physicalSizeMM.width + physicalSizeMM.height * physicalSizeMM.height).squareRoot()
        return mm / 25.4
    }
}
