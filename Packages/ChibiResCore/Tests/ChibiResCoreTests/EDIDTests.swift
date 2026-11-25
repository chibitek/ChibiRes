import Foundation
import Testing
@testable import ChibiResCore

enum EDIDFixture {
    static func make(name: String = "CHIBI TEST", serial: UInt32 = 0x0102_0304, extensionBlock: [UInt8]? = nil) -> Data {
        var b = [UInt8](repeating: 0, count: 128)
        b[0..<8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        let packed: UInt16 = (UInt16(3) << 10) | (UInt16(8) << 5) | UInt16(20)
        b[8] = UInt8(packed >> 8); b[9] = UInt8(packed & 0xFF)
        b[10] = 0x34; b[11] = 0x12
        b[12] = UInt8(serial & 0xFF); b[13] = UInt8((serial >> 8) & 0xFF); b[14] = UInt8((serial >> 16) & 0xFF); b[15] = UInt8(serial >> 24)
        b[16] = 12; b[17] = 34
        b[18] = 1; b[19] = 4
        b[20] = 0xA5; b[21] = 60; b[22] = 34; b[23] = 120
        let dtd: [UInt8] = [0x04, 0x74, 0x00, 0x30, 0xF2, 0x70, 0x5A, 0x80, 0xB0, 0x58, 0x8A, 0x00, 0x50, 0x1D, 0x74, 0x00, 0x00, 0x1E]
        b[54..<72] = dtd[...]
        var nameBlock: [UInt8] = [0, 0, 0, 0xFC, 0] + Array(name.utf8.prefix(13))
        if nameBlock.count < 18 { nameBlock.append(0x0A) }
        while nameBlock.count < 18 { nameBlock.append(0x20) }
        b[72..<90] = nameBlock[...]
        b[90..<108] = [0, 0, 0, 0xFD, 0, 48, 144, 30, 160, 60, 0, 0x0A, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20][...]
        b[108..<126] = [0, 0, 0, 0x10, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0][...]
        b[126] = extensionBlock == nil ? 0 : 1
        b[127] = 0 &- b[0..<127].reduce(UInt8(0), &+)
        var data = Data(b)
        if var ext = extensionBlock {
            ext[127] = 0 &- ext[0..<127].reduce(UInt8(0), &+)
            data.append(contentsOf: ext)
        }
        return data
    }
}

@Suite struct EDIDTests {
    @Test func parsesBaseBlock() throws {
        let edid = try EDID(data: EDIDFixture.make())
        #expect(edid.manufacturerID == "CHT")
        #expect(edid.productCode == 0x1234)
        #expect(edid.serialNumber == 0x0102_0304)
        #expect(edid.manufactureWeek == 12)
        #expect(edid.manufactureYear == 2024)
        #expect(edid.version == "1.4")
        #expect(edid.isDigital)
        #expect(edid.widthCM == 60)
        #expect(edid.gamma == 2.2)
        #expect(edid.displayName == "CHIBI TEST")
        #expect(edid.rangeLimits?.maxVerticalHz == 144)
        #expect(edid.rangeLimits?.maxPixelClockMHz == 600)
    }

    @Test func parsesDetailedTiming() throws {
        let timing = try #require(try EDID(data: EDIDFixture.make()).preferredTiming)
        #expect(timing.horizontalActive == 3840)
        #expect(timing.verticalActive == 2160)
        #expect(timing.pixelClockKHz == 297_000)
        #expect(abs(timing.refreshRate - 30) < 0.1)
    }

    @Test func parsesCTAExtensionTimings() throws {
        var ext = [UInt8](repeating: 0, count: 128)
        ext[0] = 0x02; ext[1] = 0x03; ext[2] = 4
        let dtd: [UInt8] = [0x02, 0x3A, 0x80, 0x18, 0x71, 0x38, 0x2D, 0x40, 0x58, 0x2C, 0x45, 0x00, 0x50, 0x1D, 0x74, 0x00, 0x00, 0x1E]
        ext[4..<22] = dtd[...]
        let edid = try EDID(data: EDIDFixture.make(extensionBlock: ext))
        #expect(edid.extensionCount == 1)
        #expect(edid.detailedTimings.count == 2)
        #expect(edid.detailedTimings[1].horizontalActive == 1920)
        #expect(edid.detailedTimings[1].verticalActive == 1080)
    }

    @Test func rejectsBadInput() {
        var corrupt = EDIDFixture.make()
        corrupt[30] ^= 0xFF
        #expect(throws: EDID.ParseError.badChecksum) { try EDID(data: corrupt) }
        #expect(throws: EDID.ParseError.tooShort) { try EDID(data: Data(count: 64)) }
        var header = EDIDFixture.make()
        header[0] = 1
        #expect(throws: EDID.ParseError.badHeader) { try EDID(data: header) }
    }

    @Test func hexDumpHasEightRows() throws {
        #expect(try EDID(data: EDIDFixture.make()).hexDump.split(separator: "\n").count == 8)
    }
}

@Suite struct DDCTests {
    @Test func getRequestChecksum() {
        #expect(DDCPacket.getRequest(VCPCode.brightness.rawValue) == [0x82, 0x01, 0x10, 0xAC])
    }

    @Test func setRequestChecksum() {
        #expect(DDCPacket.setRequest(VCPCode.brightness.rawValue, value: 50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A])
    }

    @Test func parsesReply() {
        let reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x2D, 0x00, 0x00]
        #expect(DDCPacket.parseReply(reply, code: 0x10) == VCPValue(current: 45, maximum: 100))
        #expect(DDCPacket.parseReply(reply, code: 0x12) == nil)
        #expect(DDCPacket.parseReply([0x6E, 0x88, 0x02, 0x01, 0x10, 0, 0, 0x64, 0, 0x2D], code: 0x10) == nil)
    }
}
