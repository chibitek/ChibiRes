import Foundation

public enum VCPCode: UInt8, CaseIterable, Sendable, Identifiable {
    case brightness = 0x10
    case contrast = 0x12
    case inputSource = 0x60
    case volume = 0x62
    case mute = 0x8D

    public var id: UInt8 { rawValue }

    public var name: String {
        switch self {
        case .brightness: "Brightness"
        case .contrast: "Contrast"
        case .inputSource: "Input Source"
        case .volume: "Volume"
        case .mute: "Mute"
        }
    }
}

public struct VCPValue: Hashable, Sendable {
    public var current: Int
    public var maximum: Int
}

public enum DDCPacket {
    public static let chipAddress: UInt32 = 0x37
    public static let hostAddress: UInt8 = 0x51
    public static let displayAddress: UInt8 = 0x6E

    public static func checksum(_ bytes: [UInt8], seed: UInt8) -> UInt8 {
        bytes.reduce(seed, ^)
    }

    public static func getRequest(_ code: UInt8) -> [UInt8] {
        let body: [UInt8] = [0x82, 0x01, code]
        return body + [checksum(body, seed: displayAddress ^ hostAddress)]
    }

    public static func setRequest(_ code: UInt8, value: UInt16) -> [UInt8] {
        let body: [UInt8] = [0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)]
        return body + [checksum(body, seed: displayAddress ^ hostAddress)]
    }

    public static func parseReply(_ reply: [UInt8], code: UInt8) -> VCPValue? {
        guard let start = reply.firstIndex(of: 0x02), reply.count >= start + 9 else { return nil }
        let r = Array(reply[start...])
        guard r[1] == 0x00, r[2] == code else { return nil }
        return VCPValue(current: Int(r[6]) << 8 | Int(r[7]), maximum: Int(r[4]) << 8 | Int(r[5]))
    }
}
