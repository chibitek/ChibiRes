import CoreGraphics
import Foundation

@MainActor
public protocol DisplayBackend: AnyObject {
    func displays() -> [Display]
    func allModes(of display: CGDirectDisplayID) -> [DisplayMode]
    func currentMode(of display: CGDirectDisplayID) -> DisplayMode?
    func setMode(_ mode: DisplayMode, on display: CGDirectDisplayID, persistence: ConfigurePersistence) throws
    func setRotation(_ degrees: Int, display: CGDirectDisplayID) throws
    func setMirroring(_ display: CGDirectDisplayID, master: CGDirectDisplayID?) throws
    func setEnabled(_ enabled: Bool, display: CGDirectDisplayID) throws
    func setMain(_ display: CGDirectDisplayID) throws
    func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws
}

@MainActor
public final class LiveDisplayBackend: DisplayBackend {
    public init() {}

    public func displays() -> [Display] { DisplayService.displays() }
    public func allModes(of display: CGDirectDisplayID) -> [DisplayMode] { DisplayService.allModes(of: display) }
    public func currentMode(of display: CGDirectDisplayID) -> DisplayMode? { DisplayService.currentMode(of: display) }

    public func setMode(_ mode: DisplayMode, on display: CGDirectDisplayID, persistence: ConfigurePersistence) throws {
        try DisplayService.setMode(mode, on: display, persistence: persistence)
    }

    public func setRotation(_ degrees: Int, display: CGDirectDisplayID) throws {
        try RotationService.setRotation(degrees, display: display)
    }

    public func setMirroring(_ display: CGDirectDisplayID, master: CGDirectDisplayID?) throws {
        try DisplayService.mirror(display, of: master)
    }

    public func setEnabled(_ enabled: Bool, display: CGDirectDisplayID) throws {
        try DisplayService.setEnabled(enabled, display: display)
    }

    public func setMain(_ display: CGDirectDisplayID) throws {
        try DisplayService.setMain(display)
    }

    public func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws {
        try DisplayService.setOrigins(origins)
    }
}

@MainActor
public protocol RevertTimerToken: AnyObject {
    var isValid: Bool { get }
    func invalidate()
}

@MainActor
public protocol RevertTimerScheduling: AnyObject {
    func scheduleRepeating(interval: TimeInterval, handler: @escaping @MainActor () -> Void) -> any RevertTimerToken
}

@MainActor
private final class FoundationTimerToken: RevertTimerToken {
    private weak var timer: Timer?

    init(_ timer: Timer) {
        self.timer = timer
    }

    var isValid: Bool { timer?.isValid ?? false }

    func invalidate() {
        timer?.invalidate()
        timer = nil
    }
}

@MainActor
public final class RunLoopRevertTimerScheduler: RevertTimerScheduling {
    public init() {}

    public func scheduleRepeating(interval: TimeInterval, handler: @escaping @MainActor () -> Void) -> any RevertTimerToken {
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            Task { @MainActor in
                handler()
            }
        }
        return FoundationTimerToken(timer)
    }
}

public struct PendingDisplayChange: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case mode(previous: DisplayMode, applied: DisplayMode)
        case rotation(previous: Int, applied: Int)
        case mirroring(previousMaster: CGDirectDisplayID?, previousMasterName: String?, appliedMaster: CGDirectDisplayID?, appliedMasterName: String?)
        case enabled(previous: Bool, applied: Bool)

        public var title: String {
            switch self {
            case .mode: "Keep this resolution?"
            case .rotation: "Keep this rotation?"
            case .mirroring: "Keep this mirroring?"
            case .enabled(_, let applied): applied ? "Keep display enabled?" : "Keep display disabled?"
            }
        }

        public func summary(displayName: String) -> String {
            switch self {
            case .mode(let previous, let applied):
                return "\(displayName) is now \(applied.resolutionLabel). Reverting to \(previous.resolutionLabel)"
            case .rotation(let previous, let applied):
                return "\(displayName) is now rotated to \(applied)°. Reverting to \(previous)°"
            case .mirroring(let previousMaster, let previousName, let appliedMaster, let appliedName):
                let nowDesc = appliedMaster == nil ? "extended" : "mirroring \(appliedName ?? "Display")"
                let prevDesc = previousMaster == nil ? "extended" : "mirroring \(previousName ?? "Display")"
                return "\(displayName) is now \(nowDesc). Reverting to \(prevDesc)"
            case .enabled(let previous, let applied):
                let nowDesc = applied ? "enabled" : "disabled"
                let prevDesc = previous ? "enabled" : "disabled"
                return "\(displayName) is now \(nowDesc). Reverting to \(prevDesc)"
            }
        }

        fileprivate func matchesKind(of other: Kind) -> Bool {
            switch (self, other) {
            case (.mode, .mode), (.rotation, .rotation), (.mirroring, .mirroring), (.enabled, .enabled):
                return true
            default:
                return false
            }
        }
    }

    public var displayID: CGDirectDisplayID
    public var displayName: String
    public var kind: Kind
    public var secondsLeft: Int
    public var totalSeconds: Int
    public var revertAttempts: Int

    public init(
        displayID: CGDirectDisplayID,
        displayName: String,
        kind: Kind,
        secondsLeft: Int,
        totalSeconds: Int? = nil,
        revertAttempts: Int = 0
    ) {
        self.displayID = displayID
        self.displayName = displayName
        self.kind = kind
        self.secondsLeft = secondsLeft
        self.totalSeconds = totalSeconds ?? max(secondsLeft, 1)
        self.revertAttempts = revertAttempts
    }
}

public enum MutationOutcome: Equatable, Sendable {
    case applied
    case unchanged
    case failed(String)
}

@MainActor
public final class DisplaySessionController {
    public let backend: any DisplayBackend
    private let timerScheduler: any RevertTimerScheduling
    private let nowProvider: () -> Date

    public let countdownSeconds: Int
    public let maxRevertRetries: Int
    public let callbackSuppressionWindow: TimeInterval

    public private(set) var pendingChange: PendingDisplayChange?
    public private(set) var lastError: String?
    public private(set) var selfInitiatedDepth: Int = 0
    public private(set) var suppressCallbacksUntil: Date = .distantPast
    public private(set) var isApplyingMutation: Bool = false

    private var activeTimer: (any RevertTimerToken)?
    private var lastPersistence: ConfigurePersistence = .permanent

    public var onPendingChangeUpdated: ((PendingDisplayChange?) -> Void)?
    public var onLog: ((String) -> Void)?

    public init(
        backend: any DisplayBackend = LiveDisplayBackend(),
        timerScheduler: any RevertTimerScheduling = RunLoopRevertTimerScheduler(),
        countdownSeconds: Int = 15,
        maxRevertRetries: Int = 3,
        callbackSuppressionWindow: TimeInterval = 1.5,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.backend = backend
        self.timerScheduler = timerScheduler
        self.countdownSeconds = max(1, countdownSeconds)
        self.maxRevertRetries = max(1, maxRevertRetries)
        self.callbackSuppressionWindow = max(0, callbackSuppressionWindow)
        self.nowProvider = nowProvider
    }

    public var hasActiveTimer: Bool {
        activeTimer?.isValid ?? false
    }

    public func shouldIgnoreReconfigurationCallback(now: Date? = nil) -> Bool {
        let current = now ?? nowProvider()
        return selfInitiatedDepth > 0 || current < suppressCallbacksUntil
    }

    public func clearError() {
        lastError = nil
    }

    private func performSelfInitiated<T>(_ body: () throws -> T) rethrows -> T {
        selfInitiatedDepth += 1
        suppressCallbacksUntil = nowProvider().addingTimeInterval(callbackSuppressionWindow)
        defer {
            selfInitiatedDepth = max(0, selfInitiatedDepth - 1)
            suppressCallbacksUntil = nowProvider().addingTimeInterval(callbackSuppressionWindow)
        }
        return try body()
    }

    private func cancelTimer() {
        activeTimer?.invalidate()
        activeTimer = nil
    }

    private func startTimerIfNeeded() {
        cancelTimer()
        activeTimer = timerScheduler.scheduleRepeating(interval: 1) { [weak self] in
            self?.tickRevert()
        }
    }

    private func updatePending(_ pending: PendingDisplayChange?) {
        pendingChange = pending
        onPendingChangeUpdated?(pending)
    }

    private func beginOrUpdateRevert(displayID: CGDirectDisplayID, displayName: String, kind: PendingDisplayChange.Kind) {
        if let existing = pendingChange, existing.displayID == displayID, existing.kind.matchesKind(of: kind) {
            let mergedKind: PendingDisplayChange.Kind
            let isBackToPrevious: Bool
            switch (existing.kind, kind) {
            case let (.mode(origPrev, _), .mode(_, newApplied)):
                mergedKind = .mode(previous: origPrev, applied: newApplied)
                isBackToPrevious = DisplayService.modesMatch(origPrev, newApplied)
            case let (.rotation(origPrev, _), .rotation(_, newApplied)):
                mergedKind = .rotation(previous: origPrev, applied: newApplied)
                isBackToPrevious = origPrev == newApplied
            case let (.mirroring(origPrev, origName, _, _), .mirroring(_, _, newApplied, newName)):
                mergedKind = .mirroring(previousMaster: origPrev, previousMasterName: origName, appliedMaster: newApplied, appliedMasterName: newName)
                isBackToPrevious = origPrev == newApplied
            case let (.enabled(origPrev, _), .enabled(_, newApplied)):
                mergedKind = .enabled(previous: origPrev, applied: newApplied)
                isBackToPrevious = origPrev == newApplied
            default:
                mergedKind = kind
                isBackToPrevious = false
            }

            if isBackToPrevious {
                cancelTimer()
                updatePending(nil)
                return
            }

            let updated = PendingDisplayChange(
                displayID: displayID,
                displayName: displayName,
                kind: mergedKind,
                secondsLeft: countdownSeconds,
                totalSeconds: countdownSeconds,
                revertAttempts: 0
            )
            updatePending(updated)
            startTimerIfNeeded()
            return
        }

        let pending = PendingDisplayChange(
            displayID: displayID,
            displayName: displayName,
            kind: kind,
            secondsLeft: countdownSeconds,
            totalSeconds: countdownSeconds,
            revertAttempts: 0
        )
        updatePending(pending)
        startTimerIfNeeded()
    }

    public func tickRevert() {
        guard var pending = pendingChange else {
            cancelTimer()
            return
        }
        if pending.secondsLeft > 1 {
            pending.secondsLeft -= 1
            updatePending(pending)
            return
        }
        pending.secondsLeft = 0
        updatePending(pending)
        revertPendingChange()
    }

    public func confirmPendingChange() {
        cancelTimer()
        updatePending(nil)
    }

    @discardableResult
    public func revertPendingChange() -> MutationOutcome {
        guard var pending = pendingChange else {
            cancelTimer()
            return .unchanged
        }
        guard !isApplyingMutation else { return .unchanged }
        if pending.revertAttempts >= maxRevertRetries {
            cancelTimer()
            updatePending(nil)
            return .failed(lastError ?? "Revert retry limit reached")
        }

        isApplyingMutation = true
        defer { isApplyingMutation = false }

        if isAlreadyAtPreviousState(pending) {
            cancelTimer()
            updatePending(nil)
            lastError = nil
            return .unchanged
        }

        pending.revertAttempts += 1
        do {
            try performSelfInitiated {
                try applyPreviousState(for: pending)
            }
            cancelTimer()
            updatePending(nil)
            lastError = nil
            onLog?(revertLogMessage(for: pending))
            return .applied
        } catch {
            let message = error.localizedDescription
            lastError = message
            if pending.revertAttempts >= maxRevertRetries {
                cancelTimer()
                updatePending(nil)
                lastError = "Failed to revert \(pending.displayName) after \(maxRevertRetries) attempts: \(message)"
                onLog?(lastError ?? message)
                return .failed(lastError ?? message)
            }
            updatePending(pending)
            startTimerIfNeeded()
            return .failed(message)
        }
    }

    private func isAlreadyAtPreviousState(_ pending: PendingDisplayChange) -> Bool {
        let displays = backend.displays()
        guard let display = displays.first(where: { $0.id == pending.displayID }) else { return false }
        switch pending.kind {
        case .mode(let previous, _):
            guard let current = display.currentMode ?? backend.currentMode(of: pending.displayID) else { return false }
            return DisplayService.modesMatch(current, previous)
        case .rotation(let previous, _):
            return Int(display.rotation.rounded()) == previous
        case .mirroring(let previousMaster, _, _, _):
            return display.mirrorOf == previousMaster
        case .enabled(let previous, _):
            return display.isActive == previous
        }
    }

    private func applyPreviousState(for pending: PendingDisplayChange) throws {
        switch pending.kind {
        case .mode(let previous, _):
            try backend.setMode(previous, on: pending.displayID, persistence: lastPersistence)
        case .rotation(let previous, _):
            try backend.setRotation(previous, display: pending.displayID)
        case .mirroring(let previousMaster, _, _, _):
            try backend.setMirroring(pending.displayID, master: previousMaster)
        case .enabled(let previous, _):
            try backend.setEnabled(previous, display: pending.displayID)
        }
    }

    private func revertLogMessage(for pending: PendingDisplayChange) -> String {
        switch pending.kind {
        case .mode(let previous, _):
            return "\(pending.displayName): reverted to \(previous.resolutionLabel)"
        case .rotation(let previous, _):
            return "\(pending.displayName): reverted rotation to \(previous)°"
        case .mirroring(let previousMaster, let previousName, _, _):
            return previousMaster == nil
                ? "\(pending.displayName): reverted to extended"
                : "\(pending.displayName): reverted to mirroring \(previousName ?? "Display")"
        case .enabled(let previous, _):
            return "\(pending.displayName): reverted to \(previous ? "enabled" : "disabled")"
        }
    }

    @discardableResult
    public func setMode(
        _ mode: DisplayMode,
        on displayID: CGDirectDisplayID,
        persistence: ConfigurePersistence = .permanent,
        confirm: Bool = true
    ) -> MutationOutcome {
        guard !isApplyingMutation else { return .unchanged }
        let displays = backend.displays()
        guard let display = displays.first(where: { $0.id == displayID }) else {
            let msg = "Display \(displayID) not found"
            lastError = msg
            return .failed(msg)
        }
        let current = display.currentMode ?? backend.currentMode(of: displayID)
        if let current, DisplayService.modesMatch(current, mode) {
            return .unchanged
        }

        isApplyingMutation = true
        defer { isApplyingMutation = false }
        lastPersistence = persistence

        do {
            try performSelfInitiated {
                try backend.setMode(mode, on: displayID, persistence: persistence)
            }
            lastError = nil
            let prevDesc = current?.resolutionLabel ?? "current"
            onLog?("\(display.name): \(prevDesc) → \(mode.resolutionLabel)\(mode.isHiDPI ? " HiDPI" : "") @ \(mode.refreshLabel)")
            if confirm, let current {
                beginOrUpdateRevert(displayID: displayID, displayName: display.name, kind: .mode(previous: current, applied: mode))
            }
            return .applied
        } catch {
            lastError = error.localizedDescription
            return .failed(error.localizedDescription)
        }
    }

    @discardableResult
    public func setRotation(_ degrees: Int, display displayID: CGDirectDisplayID, confirm: Bool = true) -> MutationOutcome {
        guard !isApplyingMutation else { return .unchanged }
        let displays = backend.displays()
        guard let display = displays.first(where: { $0.id == displayID }) else {
            let msg = "Display \(displayID) not found"
            lastError = msg
            return .failed(msg)
        }
        let previous = Int(display.rotation.rounded())
        if previous == degrees {
            return .unchanged
        }

        isApplyingMutation = true
        defer { isApplyingMutation = false }

        do {
            try performSelfInitiated {
                try backend.setRotation(degrees, display: displayID)
            }
            lastError = nil
            onLog?("\(display.name): rotated to \(degrees)°")
            if confirm {
                beginOrUpdateRevert(displayID: displayID, displayName: display.name, kind: .rotation(previous: previous, applied: degrees))
            }
            return .applied
        } catch {
            lastError = error.localizedDescription
            return .failed(error.localizedDescription)
        }
    }

    @discardableResult
    public func setMirroring(_ displayID: CGDirectDisplayID, master masterID: CGDirectDisplayID?, confirm: Bool = true) -> MutationOutcome {
        guard !isApplyingMutation else { return .unchanged }
        let displays = backend.displays()
        guard let display = displays.first(where: { $0.id == displayID }) else {
            let msg = "Display \(displayID) not found"
            lastError = msg
            return .failed(msg)
        }
        if display.mirrorOf == masterID {
            return .unchanged
        }
        if masterID == displayID {
            let msg = DisplayError.notSupported("Mirroring a display to itself").localizedDescription
            lastError = msg
            return .failed(msg)
        }

        let previousMaster = display.mirrorOf
        let previousName = previousMaster.flatMap { id in displays.first(where: { $0.id == id })?.name }
        let appliedName = masterID.flatMap { id in displays.first(where: { $0.id == id })?.name }

        isApplyingMutation = true
        defer { isApplyingMutation = false }

        do {
            try performSelfInitiated {
                try backend.setMirroring(displayID, master: masterID)
            }
            lastError = nil
            onLog?(appliedName.map { "\(display.name) now mirrors \($0)" } ?? "\(display.name): mirroring off")
            if confirm {
                beginOrUpdateRevert(
                    displayID: displayID,
                    displayName: display.name,
                    kind: .mirroring(previousMaster: previousMaster, previousMasterName: previousName, appliedMaster: masterID, appliedMasterName: appliedName)
                )
            }
            return .applied
        } catch {
            lastError = error.localizedDescription
            return .failed(error.localizedDescription)
        }
    }

    @discardableResult
    public func setEnabled(_ enabled: Bool, display displayID: CGDirectDisplayID, confirm: Bool = true) -> MutationOutcome {
        guard !isApplyingMutation else { return .unchanged }
        let displays = backend.displays()
        guard let display = displays.first(where: { $0.id == displayID }) else {
            let msg = "Display \(displayID) not found"
            lastError = msg
            return .failed(msg)
        }
        if display.isActive == enabled {
            return .unchanged
        }
        if !enabled {
            let remaining = displays.filter { $0.id != displayID && $0.isActive && !$0.isMirrored }
            if remaining.isEmpty {
                let msg = DisplayError.wouldDisableLastDisplay.localizedDescription
                lastError = msg
                return .failed(msg)
            }
        }

        isApplyingMutation = true
        defer { isApplyingMutation = false }

        do {
            try performSelfInitiated {
                try backend.setEnabled(enabled, display: displayID)
            }
            lastError = nil
            onLog?("\(display.name): \(enabled ? "enabled" : "disabled")")
            if confirm && !enabled {
                beginOrUpdateRevert(displayID: displayID, displayName: display.name, kind: .enabled(previous: true, applied: false))
            }
            return .applied
        } catch {
            lastError = error.localizedDescription
            return .failed(error.localizedDescription)
        }
    }

    @discardableResult
    public func setMain(_ displayID: CGDirectDisplayID) -> MutationOutcome {
        guard !isApplyingMutation else { return .unchanged }
        let displays = backend.displays()
        guard let display = displays.first(where: { $0.id == displayID }) else {
            let msg = "Display \(displayID) not found"
            lastError = msg
            return .failed(msg)
        }
        if display.isMain {
            return .unchanged
        }

        isApplyingMutation = true
        defer { isApplyingMutation = false }

        do {
            try performSelfInitiated {
                try backend.setMain(displayID)
            }
            lastError = nil
            onLog?("\(display.name) is now the main display")
            return .applied
        } catch {
            lastError = error.localizedDescription
            return .failed(error.localizedDescription)
        }
    }

    @discardableResult
    public func arrange(_ origins: [CGDirectDisplayID: CGPoint]) -> MutationOutcome {
        guard !isApplyingMutation else { return .unchanged }
        let displays = backend.displays()
        let changed = origins.filter { id, target in
            guard let display = displays.first(where: { $0.id == id }), display.isActive else { return false }
            return abs(display.bounds.minX - target.x) >= 0.5 || abs(display.bounds.minY - target.y) >= 0.5
        }
        guard !changed.isEmpty else { return .unchanged }

        isApplyingMutation = true
        defer { isApplyingMutation = false }

        do {
            try performSelfInitiated {
                try backend.setOrigins(changed)
            }
            lastError = nil
            onLog?("Display arrangement updated")
            return .applied
        } catch {
            lastError = error.localizedDescription
            return .failed(error.localizedDescription)
        }
    }

    @discardableResult
    public func applySet(_ set: DisplaySet, persistence: ConfigurePersistence = .permanent) -> [String] {
        guard !isApplyingMutation else { return [] }
        isApplyingMutation = true
        defer { isApplyingMutation = false }
        lastPersistence = persistence

        let problems = performSelfInitiated {
            DisplaySetEngine.apply(set, using: backend, persistence: persistence)
        }
        onLog?("Applied display set “\(set.name)”" + (problems.isEmpty ? "" : " with issues: " + problems.joined(separator: "; ")))
        lastError = problems.isEmpty ? nil : problems.joined(separator: "\n")
        return problems
    }
}
