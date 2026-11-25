import Foundation

public struct ScaledResolution: Codable, Hashable, Sendable, Identifiable {
    public var width: UInt32
    public var height: UInt32
    public var hiDPI: Bool

    public var id: String { "\(width)x\(height)\(hiDPI ? "@2x" : "")" }

    public init(width: UInt32, height: UInt32, hiDPI: Bool) {
        self.width = width
        self.height = height
        self.hiDPI = hiDPI
    }

    public var encoded: Data {
        var words: [UInt32] = hiDPI ? [width * 2, height * 2, 0x1, 0x0020_0000] : [width, height]
        words = words.map { $0.bigEndian }
        return words.withUnsafeBytes { Data($0) }
    }

    public init?(encoded data: Data) {
        guard data.count == 8 || data.count == 16 else { return nil }
        let words = stride(from: 0, to: data.count, by: 4).map { offset in
            data[data.startIndex + offset ..< data.startIndex + offset + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        }
        if words.count == 4, words[2] & 0x1 == 0x1 {
            self.init(width: words[0] / 2, height: words[1] / 2, hiDPI: true)
        } else {
            self.init(width: words[0], height: words[1], hiDPI: false)
        }
    }
}

public struct DisplayOverride: Hashable, Sendable {
    public var vendorID: UInt32
    public var productID: UInt32
    public var productName: String?
    public var resolutions: [ScaledResolution]
    public var edid: Data?

    public init(vendorID: UInt32, productID: UInt32, productName: String? = nil, resolutions: [ScaledResolution] = [], edid: Data? = nil) {
        self.vendorID = vendorID
        self.productID = productID
        self.productName = productName
        self.resolutions = resolutions
        self.edid = edid
    }

    public static func relativePath(vendorID: UInt32, productID: UInt32) -> String {
        String(format: "DisplayVendorID-%x/DisplayProductID-%x", vendorID, productID)
    }

    public var relativePath: String { Self.relativePath(vendorID: vendorID, productID: productID) }

    public func propertyList() throws -> Data {
        var dict: [String: Any] = [
            "DisplayVendorID": Int(vendorID),
            "DisplayProductID": Int(productID),
            "scale-resolutions": resolutions.map(\.encoded)
        ]
        if let productName { dict["DisplayProductName"] = productName }
        if let edid { dict["IODisplayEDID"] = edid }
        return try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
    }

    public enum ValidationError: Error, Equatable {
        case notADictionary
        case identityMismatch
        case unexpectedKey(String)
        case malformedResolution
    }

    public static let allowedKeys: Set<String> = ["DisplayVendorID", "DisplayProductID", "DisplayProductName", "scale-resolutions", "IODisplayEDID"]

    public static func validated(plist: Data, vendorID: UInt32, productID: UInt32) throws -> DisplayOverride {
        guard let dict = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any] else {
            throw ValidationError.notADictionary
        }
        if let extra = dict.keys.first(where: { !allowedKeys.contains($0) }) {
            throw ValidationError.unexpectedKey(extra)
        }
        guard (dict["DisplayVendorID"] as? Int).map(UInt32.init) == vendorID,
              (dict["DisplayProductID"] as? Int).map(UInt32.init) == productID else {
            throw ValidationError.identityMismatch
        }
        let raw = dict["scale-resolutions"] as? [Data] ?? []
        let resolutions = try raw.map { data -> ScaledResolution in
            guard let res = ScaledResolution(encoded: data) else { throw ValidationError.malformedResolution }
            return res
        }
        return DisplayOverride(vendorID: vendorID, productID: productID, productName: dict["DisplayProductName"] as? String, resolutions: resolutions, edid: dict["IODisplayEDID"] as? Data)
    }
}
