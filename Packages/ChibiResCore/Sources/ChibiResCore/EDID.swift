import Foundation

public struct EDID: Hashable, Sendable {
    public struct DetailedTiming: Hashable, Sendable {
        public var pixelClockKHz: Int
        public var horizontalActive: Int
        public var horizontalBlanking: Int
        public var verticalActive: Int
        public var verticalBlanking: Int
        public var horizontalSyncOffset: Int
        public var horizontalSyncWidth: Int
        public var verticalSyncOffset: Int
        public var verticalSyncWidth: Int
        public var horizontalImageSizeMM: Int
        public var verticalImageSizeMM: Int
        public var interlaced: Bool

        public var refreshRate: Double {
            let total = Double((horizontalActive + horizontalBlanking) * (verticalActive + verticalBlanking))
            return total == 0 ? 0 : Double(pixelClockKHz) * 1000 / total
        }
    }

    public struct RangeLimits: Hashable, Sendable {
        public var minVerticalHz: Int
        public var maxVerticalHz: Int
        public var minHorizontalKHz: Int
        public var maxHorizontalKHz: Int
        public var maxPixelClockMHz: Int
    }

    public enum ParseError: Error, Equatable {
        case tooShort
        case badHeader
        case badChecksum
    }

    public let raw: Data
    public let manufacturerID: String
    public let vendorID: UInt16
    public let productCode: UInt16
    public let serialNumber: UInt32
    public let manufactureWeek: Int
    public let manufactureYear: Int
    public let version: String
    public let isDigital: Bool
    public let widthCM: Int
    public let heightCM: Int
    public let gamma: Double
    public let displayName: String?
    public let serialString: String?
    public let rangeLimits: RangeLimits?
    public let detailedTimings: [DetailedTiming]
    public let extensionCount: Int

    public static let header: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count >= 128 else { throw ParseError.tooShort }
        guard Array(bytes[0..<8]) == Self.header else { throw ParseError.badHeader }
        guard bytes[0..<128].reduce(UInt8(0), &+) == 0 else { throw ParseError.badChecksum }
        raw = data

        let packed = UInt16(bytes[8]) << 8 | UInt16(bytes[9])
        vendorID = packed
        manufacturerID = String([(packed >> 10) & 0x1F, (packed >> 5) & 0x1F, packed & 0x1F].map { Character(UnicodeScalar(UInt8($0) + 64)) })
        productCode = UInt16(bytes[10]) | UInt16(bytes[11]) << 8
        serialNumber = UInt32(bytes[12]) | UInt32(bytes[13]) << 8 | UInt32(bytes[14]) << 16 | UInt32(bytes[15]) << 24
        manufactureWeek = Int(bytes[16])
        manufactureYear = Int(bytes[17]) + 1990
        version = "\(bytes[18]).\(bytes[19])"
        isDigital = bytes[20] & 0x80 != 0
        widthCM = Int(bytes[21])
        heightCM = Int(bytes[22])
        gamma = bytes[23] == 0xFF ? 0 : (Double(bytes[23]) + 100) / 100
        extensionCount = Int(bytes[126])

        var name: String?
        var serial: String?
        var limits: RangeLimits?
        var timings: [DetailedTiming] = []
        for offset in stride(from: 54, to: 126, by: 18) {
            let block = Array(bytes[offset..<offset + 18])
            if block[0] != 0 || block[1] != 0 {
                timings.append(Self.timing(block))
                continue
            }
            switch block[3] {
            case 0xFC: name = Self.text(block)
            case 0xFF: serial = Self.text(block)
            case 0xFD:
                limits = RangeLimits(minVerticalHz: Int(block[5]), maxVerticalHz: Int(block[6]), minHorizontalKHz: Int(block[7]), maxHorizontalKHz: Int(block[8]), maxPixelClockMHz: Int(block[9]) * 10)
            default: break
            }
        }
        var extensionBlock = 1
        while extensionBlock <= extensionCount, bytes.count >= (extensionBlock + 1) * 128 {
            let base = extensionBlock * 128
            if bytes[base] == 0x02 {
                let dtdStart = Int(bytes[base + 2])
                if dtdStart >= 4 {
                    var offset = base + dtdStart
                    while offset + 18 <= base + 127, bytes[offset] != 0 || bytes[offset + 1] != 0 {
                        timings.append(Self.timing(Array(bytes[offset..<offset + 18])))
                        offset += 18
                    }
                }
            }
            extensionBlock += 1
        }
        displayName = name
        serialString = serial
        rangeLimits = limits
        detailedTimings = timings
    }

    public var preferredTiming: DetailedTiming? { detailedTimings.first }

    public var hexDump: String {
        stride(from: 0, to: raw.count, by: 16).map { row in
            let slice = raw[raw.startIndex + row ..< raw.startIndex + min(row + 16, raw.count)]
            return String(format: "%04X  ", row) + slice.map { String(format: "%02X", $0) }.joined(separator: " ")
        }.joined(separator: "\n")
    }

    private static func text(_ block: [UInt8]) -> String {
        let chars = block[5..<18].prefix { $0 != 0x0A }
        return String(decoding: chars, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }

    private static func timing(_ b: [UInt8]) -> DetailedTiming {
        DetailedTiming(
            pixelClockKHz: (Int(b[0]) | Int(b[1]) << 8) * 10,
            horizontalActive: Int(b[2]) | Int(b[4] & 0xF0) << 4,
            horizontalBlanking: Int(b[3]) | Int(b[4] & 0x0F) << 8,
            verticalActive: Int(b[5]) | Int(b[7] & 0xF0) << 4,
            verticalBlanking: Int(b[6]) | Int(b[7] & 0x0F) << 8,
            horizontalSyncOffset: Int(b[8]) | Int(b[11] & 0xC0) << 2,
            horizontalSyncWidth: Int(b[9]) | Int(b[11] & 0x30) << 4,
            verticalSyncOffset: Int(b[10] >> 4) | Int(b[11] & 0x0C) << 2,
            verticalSyncWidth: Int(b[10] & 0x0F) | Int(b[11] & 0x03) << 4,
            horizontalImageSizeMM: Int(b[12]) | Int(b[14] & 0xF0) << 4,
            verticalImageSizeMM: Int(b[13]) | Int(b[14] & 0x0F) << 8,
            interlaced: b[17] & 0x80 != 0
        )
    }
}
