import CoreGraphics
import Foundation

public struct DisplayMode: Hashable, Sendable, Identifiable, Codable {
    public var modeNumber: Int32
    public var width: Int
    public var height: Int
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var refreshRate: Double
    public var depth: Int
    public var isUsableForDesktop: Bool
    public var isPublic: Bool

    public var id: Int32 { modeNumber }
    public var isHiDPI: Bool { pixelWidth > width }
    public var scale: Double { width == 0 ? 1 : Double(pixelWidth) / Double(width) }
    public var aspectRatio: Double { height == 0 ? 1 : Double(width) / Double(height) }

    public init(modeNumber: Int32, width: Int, height: Int, pixelWidth: Int, pixelHeight: Int, refreshRate: Double, depth: Int, isUsableForDesktop: Bool, isPublic: Bool) {
        self.modeNumber = modeNumber
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.depth = depth
        self.isUsableForDesktop = isUsableForDesktop
        self.isPublic = isPublic
    }

    public var resolutionLabel: String { "\(width) × \(height)" }
    public var refreshLabel: String { refreshRate > 0 ? String(format: refreshRate.rounded() == refreshRate ? "%.0f Hz" : "%.2f Hz", refreshRate) : "Default" }
    public var aspectLabel: String { Self.aspectName(width: width, height: height) }

    public func matches(width: Int, height: Int, hiDPI: Bool, refreshRate: Double?) -> Bool {
        guard self.width == width, self.height == height, isHiDPI == hiDPI else { return false }
        guard let refreshRate else { return true }
        return abs(self.refreshRate - refreshRate) < 0.5
    }

    public static func aspectName(width: Int, height: Int) -> String {
        guard width > 0, height > 0 else { return "" }
        let ratio = Double(width) / Double(height)
        let known: [(String, Double)] = [("32:9", 32.0 / 9), ("21:9", 64.0 / 27), ("16:9", 16.0 / 9), ("16:10", 16.0 / 10), ("3:2", 1.5), ("4:3", 4.0 / 3), ("5:4", 1.25), ("1:1", 1)]
        if let match = known.min(by: { abs($0.1 - ratio) < abs($1.1 - ratio) }), abs(match.1 - ratio) < 0.02 {
            return match.0
        }
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let divisor = gcd(width, height)
        return "\(width / divisor):\(height / divisor)"
    }

    public static func sortedForPicker(_ modes: [DisplayMode]) -> [DisplayMode] {
        modes.sorted {
            if $0.width != $1.width { return $0.width > $1.width }
            if $0.height != $1.height { return $0.height > $1.height }
            if $0.isHiDPI != $1.isHiDPI { return $0.isHiDPI }
            return $0.refreshRate > $1.refreshRate
        }
    }

    public static func deduplicated(_ modes: [DisplayMode]) -> [DisplayMode] {
        var seen = Set<String>()
        return modes.filter { mode in
            let key = "\(mode.width)x\(mode.height)x\(mode.pixelWidth)x\(Int(mode.refreshRate.rounded()))"
            return seen.insert(key).inserted
        }
    }
}

struct RawModeDescription {
    static let length: Int32 = 0xD4

    let modeNumber: Int32
    let width: Int
    let height: Int
    let depth: Int
    let refreshRate: Int
    let density: Float

    init?(bytes: UnsafeRawBufferPointer) {
        guard bytes.count >= Int(Self.length) else { return nil }
        modeNumber = Int32(bitPattern: bytes.loadUnaligned(fromByteOffset: 0, as: UInt32.self))
        width = Int(bytes.loadUnaligned(fromByteOffset: 8, as: UInt32.self))
        height = Int(bytes.loadUnaligned(fromByteOffset: 12, as: UInt32.self))
        depth = Int(bytes.loadUnaligned(fromByteOffset: 16, as: UInt32.self))
        refreshRate = Int(bytes.loadUnaligned(fromByteOffset: 190, as: UInt16.self))
        density = bytes.loadUnaligned(fromByteOffset: 208, as: Float.self)
        guard width > 0, height > 0, width < 32768, height < 32768, density >= 1, density <= 4 else { return nil }
    }

    var mode: DisplayMode {
        let scale = Int(density.rounded())
        return DisplayMode(modeNumber: modeNumber, width: width, height: height, pixelWidth: width * scale, pixelHeight: height * scale, refreshRate: Double(refreshRate), depth: depth, isUsableForDesktop: true, isPublic: false)
    }
}
