import CoreGraphics
import Foundation

public struct Hotkey: Codable, Hashable, Sendable, CustomStringConvertible {
    public static let command: UInt32 = 0x0100
    public static let shift: UInt32 = 0x0200
    public static let option: UInt32 = 0x0800
    public static let control: UInt32 = 0x1000

    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var hasModifier: Bool { modifiers & (Self.command | Self.option | Self.control) != 0 }

    public var description: String {
        var text = ""
        if modifiers & Self.control != 0 { text += "⌃" }
        if modifiers & Self.option != 0 { text += "⌥" }
        if modifiers & Self.shift != 0 { text += "⇧" }
        if modifiers & Self.command != 0 { text += "⌘" }
        return text + (Self.keyNames[keyCode] ?? "Key \(keyCode)")
    }

    public static let keyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
        16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
        30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
        44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`", 51: "⌫", 53: "⎋",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11", 105: "F13", 107: "F14", 109: "F10", 111: "F12",
        113: "F15", 118: "F4", 120: "F2", 122: "F1", 123: "←", 124: "→", 125: "↓", 126: "↑",
        65: "Num.", 67: "Num*", 69: "Num+", 75: "Num/", 76: "⌤", 78: "Num-", 81: "Num=", 82: "Num0", 83: "Num1", 84: "Num2", 85: "Num3",
        86: "Num4", 87: "Num5", 88: "Num6", 89: "Num7", 91: "Num8", 92: "Num9", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟"
    ]
}

public struct DisplaySetEntry: Codable, Hashable, Sendable, Identifiable {
    public var identity: DisplayIdentity
    public var displayName: String
    public var width: Int
    public var height: Int
    public var hiDPI: Bool
    public var refreshRate: Double?
    public var origin: CGPoint?
    public var rotation: Int?

    public var id: DisplayIdentity { identity }

    public init(identity: DisplayIdentity, displayName: String, width: Int, height: Int, hiDPI: Bool, refreshRate: Double?, origin: CGPoint?, rotation: Int?) {
        self.identity = identity
        self.displayName = displayName
        self.width = width
        self.height = height
        self.hiDPI = hiDPI
        self.refreshRate = refreshRate
        self.origin = origin
        self.rotation = rotation
    }

    public var summary: String { "\(width) × \(height)\(hiDPI ? " HiDPI" : "")" }
}

public struct DisplaySet: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var entries: [DisplaySetEntry]
    public var hotkey: Hotkey?

    public init(id: UUID = UUID(), name: String, symbol: String = "rectangle.on.rectangle", entries: [DisplaySetEntry], hotkey: Hotkey? = nil) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.entries = entries
        self.hotkey = hotkey
    }
}

public struct AppRule: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var bundleIdentifier: String
    public var appName: String
    public var displaySetID: UUID
    public var revertOnQuit: Bool

    public init(id: UUID = UUID(), bundleIdentifier: String, appName: String, displaySetID: UUID, revertOnQuit: Bool = true) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.displaySetID = displaySetID
        self.revertOnQuit = revertOnQuit
    }
}

public struct CustomResolutionRecord: Codable, Hashable, Sendable, Identifiable {
    public var identity: DisplayIdentity
    public var displayName: String
    public var resolutions: [ScaledResolution]
    public var id: DisplayIdentity { identity }

    public init(identity: DisplayIdentity, displayName: String, resolutions: [ScaledResolution]) {
        self.identity = identity
        self.displayName = displayName
        self.resolutions = resolutions
    }
}

public struct HistoryEvent: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    public var message: String

    public init(id: UUID = UUID(), date: Date = Date(), message: String) {
        self.id = id
        self.date = date
        self.message = message
    }
}

public struct ChibiResDocument: Codable, Hashable, Sendable {
    public var displaySets: [DisplaySet] = []
    public var appRules: [AppRule] = []
    public var customResolutions: [CustomResolutionRecord] = []
    public var history: [HistoryEvent] = []
    public var showHiddenModes = false
    public var persistence = "permanent"

    public init() {}

    public mutating func log(_ message: String, limit: Int = 500) {
        history.insert(HistoryEvent(message: message), at: 0)
        if history.count > limit { history.removeLast(history.count - limit) }
    }
}

public struct DocumentStore: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public static var standard: DocumentStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ChibiRes", isDirectory: true)
        return DocumentStore(url: base.appendingPathComponent("ChibiRes.json"))
    }

    public func load() -> ChibiResDocument {
        guard let data = try? Data(contentsOf: url) else { return ChibiResDocument() }
        return (try? JSONDecoder.chibiRes.decode(ChibiResDocument.self, from: data)) ?? ChibiResDocument()
    }

    public func save(_ document: ChibiResDocument) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder.chibiRes.encode(document).write(to: url, options: .atomic)
    }
}

extension JSONEncoder {
    static var chibiRes: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var chibiRes: JSONDecoder {
        let decoder = JSONDecoder()
        return decoder
    }
}

public enum DisplaySetMatcher {
    public static func match(_ identity: DisplayIdentity, in candidates: [DisplayIdentity]) -> DisplayIdentity? {
        candidates.first { $0 == identity } ?? candidates.first { $0.vendor == identity.vendor && $0.model == identity.model }
    }

    public static func bestMode(for entry: DisplaySetEntry, in modes: [DisplayMode]) -> DisplayMode? {
        let matching = modes.filter { $0.matches(width: entry.width, height: entry.height, hiDPI: entry.hiDPI, refreshRate: nil) }
        if let refresh = entry.refreshRate, let exact = matching.first(where: { abs($0.refreshRate - refresh) < 0.5 }) { return exact }
        return matching.sorted { ($0.isPublic ? 1 : 0, $0.refreshRate) > ($1.isPublic ? 1 : 0, $1.refreshRate) }.first
    }
}

@MainActor
public enum DisplaySetEngine {
    public static func capture(name: String, using backend: any DisplayBackend = LiveDisplayBackend()) -> DisplaySet {
        let entries = backend.displays().filter(\.isActive).compactMap { display -> DisplaySetEntry? in
            guard let mode = display.currentMode ?? backend.currentMode(of: display.id) else { return nil }
            return DisplaySetEntry(identity: display.identity, displayName: display.name, width: mode.width, height: mode.height, hiDPI: mode.isHiDPI, refreshRate: mode.refreshRate, origin: display.bounds.origin, rotation: Int(display.rotation.rounded()))
        }
        return DisplaySet(name: name, entries: entries)
    }

    @discardableResult
    public static func apply(_ set: DisplaySet, persistence: ConfigurePersistence = .permanent) -> [String] {
        apply(set, using: LiveDisplayBackend(), persistence: persistence)
    }

    @discardableResult
    public static func apply(_ set: DisplaySet, using backend: any DisplayBackend, persistence: ConfigurePersistence = .permanent) -> [String] {
        var problems: [String] = []
        let displays = backend.displays()
        var origins: [CGDirectDisplayID: CGPoint] = [:]
        for entry in set.entries {
            guard let identity = DisplaySetMatcher.match(entry.identity, in: displays.map(\.identity)),
                  let display = displays.first(where: { $0.identity == identity }) else {
                problems.append("\(entry.displayName) is not connected")
                continue
            }
            if let mode = DisplaySetMatcher.bestMode(for: entry, in: backend.allModes(of: display.id)) {
                let current = display.currentMode ?? backend.currentMode(of: display.id)
                let alreadyMatches = current.map { DisplayService.modesMatch($0, mode) } ?? false
                if !alreadyMatches {
                    do { try backend.setMode(mode, on: display.id, persistence: persistence) } catch { problems.append("\(entry.displayName): \(error.localizedDescription)") }
                }
            } else {
                problems.append("\(entry.displayName): \(entry.summary) is not available")
            }
            if let rotation = entry.rotation, Int(display.rotation.rounded()) != rotation {
                do { try backend.setRotation(rotation, display: display.id) } catch { problems.append("\(entry.displayName): \(error.localizedDescription)") }
            }
            if let origin = entry.origin { origins[display.id] = origin }
        }
        let changedOrigins = origins.filter { id, origin in
            guard let display = displays.first(where: { $0.id == id }) else { return true }
            return abs(display.bounds.minX - origin.x) >= 0.5 || abs(display.bounds.minY - origin.y) >= 0.5
        }
        if !changedOrigins.isEmpty && origins.count > 1 {
            do { try backend.setOrigins(changedOrigins) } catch { problems.append(error.localizedDescription) }
        }
        return problems
    }
}
