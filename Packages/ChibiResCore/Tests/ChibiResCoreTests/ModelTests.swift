import CoreGraphics
import Foundation
import Testing
@testable import ChibiResCore

private func mode(_ n: Int32, _ w: Int, _ h: Int, scale: Int = 1, hz: Double = 60, isPublic: Bool = true) -> DisplayMode {
    DisplayMode(modeNumber: n, width: w, height: h, pixelWidth: w * scale, pixelHeight: h * scale, refreshRate: hz, depth: 8, isUsableForDesktop: true, isPublic: isPublic)
}

@Suite struct DisplayModeTests {
    @Test func hiDPIAndLabels() {
        let m = mode(1, 3360, 1890, scale: 2)
        #expect(m.isHiDPI)
        #expect(m.scale == 2)
        #expect(m.aspectLabel == "16:9")
        #expect(m.resolutionLabel == "3360 × 1890")
        #expect(mode(2, 3440, 1440, hz: 50).aspectLabel == "21:9")
        #expect(mode(3, 1920, 1200).aspectLabel == "16:10")
        #expect(mode(4, 1000, 300).aspectLabel == "10:3")
        #expect(mode(5, 1, 1, hz: 59.94).refreshLabel == "59.94 Hz")
    }

    @Test func pickerOrdering() {
        let sorted = DisplayMode.sortedForPicker([mode(1, 1920, 1080), mode(2, 1920, 1080, scale: 2), mode(3, 2560, 1440)])
        #expect(sorted.map(\.modeNumber) == [3, 2, 1])
    }

    @Test func dedupe() {
        #expect(DisplayMode.deduplicated([mode(1, 1920, 1080), mode(9, 1920, 1080), mode(2, 1920, 1080, scale: 2)]).count == 2)
    }

    @Test func rawDescriptionDecoding() {
        var bytes = [UInt8](repeating: 0, count: Int(RawModeDescription.length))
        func put32(_ v: UInt32, _ o: Int) { withUnsafeBytes(of: v.littleEndian) { bytes.replaceSubrange(o..<o + 4, with: $0) } }
        put32(59, 0); put32(3360, 8); put32(1890, 12); put32(8, 16)
        withUnsafeBytes(of: UInt16(60).littleEndian) { bytes.replaceSubrange(190..<192, with: $0) }
        withUnsafeBytes(of: Float(2).bitPattern.littleEndian) { bytes.replaceSubrange(208..<212, with: $0) }
        let decoded = bytes.withUnsafeBytes { RawModeDescription(bytes: $0) }
        #expect(decoded?.mode == mode(59, 3360, 1890, scale: 2, isPublic: false))
        let garbage = [UInt8](repeating: 0xFF, count: Int(RawModeDescription.length)).withUnsafeBytes { RawModeDescription(bytes: $0) }
        #expect(garbage == nil)
    }
}

@Suite struct OverrideTests {
    @Test func scaledResolutionRoundTrip() {
        let hidpi = ScaledResolution(width: 1600, height: 900, hiDPI: true)
        #expect(hidpi.encoded == Data([0, 0, 0x0C, 0x80, 0, 0, 0x07, 0x08, 0, 0, 0, 1, 0, 0x20, 0, 0]))
        #expect(ScaledResolution(encoded: hidpi.encoded) == hidpi)
        let plain = ScaledResolution(width: 1480, height: 924, hiDPI: false)
        #expect(plain.encoded.count == 8)
        #expect(ScaledResolution(encoded: plain.encoded) == plain)
        #expect(ScaledResolution(encoded: Data([1, 2, 3])) == nil)
    }

    @Test func plistValidation() throws {
        let override = DisplayOverride(vendorID: 0x1E6D, productID: 0x5B71, productName: "LG", resolutions: [.init(width: 2560, height: 1080, hiDPI: true)])
        let plist = try override.propertyList()
        #expect(try DisplayOverride.validated(plist: plist, vendorID: 0x1E6D, productID: 0x5B71) == override)
        #expect(throws: DisplayOverride.ValidationError.identityMismatch) { try DisplayOverride.validated(plist: plist, vendorID: 0x1E6D, productID: 1) }
        let extra = try PropertyListSerialization.data(fromPropertyList: ["DisplayVendorID": 1, "DisplayProductID": 2, "Evil": "x"], format: .xml, options: 0)
        #expect(throws: DisplayOverride.ValidationError.unexpectedKey("Evil")) { try DisplayOverride.validated(plist: extra, vendorID: 1, productID: 2) }
        #expect(override.relativePath == "DisplayVendorID-1e6d/DisplayProductID-5b71")
    }

    @Test func codeRequirementPinsTeam() {
        #expect(HelperConstants.codeRequirement(identifier: "com.chibitek.ChibiRes") == "identifier \"com.chibitek.ChibiRes\" and anchor apple generic and certificate leaf[subject.OU] = \"DF9FB764AR\"")
    }
}

@Suite struct DisplaySetTests {
    @Test func matcherPrefersExactSerial() {
        let a = DisplayIdentity(vendor: 1, model: 2, serial: 3)
        let b = DisplayIdentity(vendor: 1, model: 2, serial: 4)
        #expect(DisplaySetMatcher.match(b, in: [a, b]) == b)
        #expect(DisplaySetMatcher.match(DisplayIdentity(vendor: 1, model: 2, serial: 9), in: [a]) == a)
        #expect(DisplaySetMatcher.match(DisplayIdentity(vendor: 5, model: 2, serial: 3), in: [a]) == nil)
    }

    @Test func bestModePrefersRefreshThenPublic() {
        let entry = DisplaySetEntry(identity: .init(vendor: 1, model: 1, serial: 1), displayName: "A", width: 1920, height: 1080, hiDPI: true, refreshRate: 50, origin: nil, rotation: nil)
        let modes = [mode(1, 1920, 1080, scale: 2, hz: 60), mode(2, 1920, 1080, scale: 2, hz: 50, isPublic: false), mode(3, 1920, 1080, hz: 50)]
        #expect(DisplaySetMatcher.bestMode(for: entry, in: modes)?.modeNumber == 2)
        var noRefresh = entry
        noRefresh.refreshRate = nil
        #expect(DisplaySetMatcher.bestMode(for: noRefresh, in: modes)?.modeNumber == 1)
    }

    @Test func hotkeyDescription() {
        #expect(Hotkey(keyCode: 18, modifiers: Hotkey.control | Hotkey.option | Hotkey.command).description == "⌃⌥⌘1")
        #expect(!Hotkey(keyCode: 0, modifiers: Hotkey.shift).hasModifier)
    }

    @Test func documentRoundTripAndHistoryLimit() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("doc.json")
        let store = DocumentStore(url: url)
        var doc = ChibiResDocument()
        let set = DisplaySet(name: "Work", entries: [], hotkey: Hotkey(keyCode: 1, modifiers: Hotkey.command))
        doc.displaySets = [set]
        doc.appRules = [AppRule(bundleIdentifier: "com.apple.Keynote", appName: "Keynote", displaySetID: set.id)]
        for i in 0..<5 { doc.log("event \(i)", limit: 3) }
        try store.save(doc)
        let loaded = store.load()
        #expect(loaded == doc)
        #expect(loaded.history.count == 3)
        #expect(loaded.history.first?.message == "event 4")
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}

@Suite struct SnappingTests {
    @Test func snapsToNearestEdgeWithoutOverlap() {
        let main = CGRect(x: 0, y: 0, width: 3360, height: 1890)
        let dropped = CGRect(x: 3300, y: 200, width: 3440, height: 1440)
        #expect(Snapping.snap(dropped, to: [main]).origin == CGPoint(x: 3360, y: 200))
        let below = CGRect(x: 500, y: 1950, width: 1920, height: 1080)
        #expect(Snapping.snap(below, to: [main]).origin == CGPoint(x: 500, y: 1890))
        let farAbove = CGRect(x: 100, y: -5000, width: 1920, height: 1080)
        #expect(Snapping.snap(farAbove, to: [main]).origin == CGPoint(x: 100, y: -1080))
    }

    @Test func keepsTouchingEdgeOverlap() {
        let main = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let snapped = Snapping.snap(CGRect(x: 1100, y: 2000, width: 500, height: 500), to: [main])
        #expect(snapped.minX == 999)
        #expect(snapped.minY == 800)
    }
}
