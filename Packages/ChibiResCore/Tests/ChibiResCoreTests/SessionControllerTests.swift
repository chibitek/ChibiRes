import CoreGraphics
import Foundation
import Testing
@testable import ChibiResCore

private func makeMode(_ n: Int32, _ w: Int, _ h: Int, scale: Int = 1, hz: Double = 60) -> DisplayMode {
    DisplayMode(
        modeNumber: n,
        width: w,
        height: h,
        pixelWidth: w * scale,
        pixelHeight: h * scale,
        refreshRate: hz,
        depth: 8,
        isUsableForDesktop: true,
        isPublic: true
    )
}

@MainActor
private final class FakeTimerToken: RevertTimerToken {
    private(set) var isValid: Bool = true
    let handler: @MainActor () -> Void

    init(handler: @escaping @MainActor () -> Void) {
        self.handler = handler
    }

    func invalidate() {
        isValid = false
    }

    func fire() {
        guard isValid else { return }
        handler()
    }
}

@MainActor
private final class FakeTimerScheduler: RevertTimerScheduling {
    private(set) var tokens: [FakeTimerToken] = []

    var activeCount: Int {
        tokens.filter(\.isValid).count
    }

    var latestActiveToken: FakeTimerToken? {
        tokens.last(where: \.isValid)
    }

    func scheduleRepeating(interval: TimeInterval, handler: @escaping @MainActor () -> Void) -> any RevertTimerToken {
        let token = FakeTimerToken(handler: handler)
        tokens.append(token)
        return token
    }

    func tick(times: Int = 1) {
        for _ in 0..<times {
            latestActiveToken?.fire()
        }
    }
}

@MainActor
private final class FakeDisplayBackend: DisplayBackend {
    enum Call: Equatable {
        case setMode(CGDirectDisplayID, Int32)
        case setRotation(CGDirectDisplayID, Int)
        case setMirroring(CGDirectDisplayID, CGDirectDisplayID?)
        case setEnabled(CGDirectDisplayID, Bool)
        case setMain(CGDirectDisplayID)
        case setOrigins([CGDirectDisplayID: CGPoint])
    }

    var fakeDisplays: [Display]
    var modesByDisplay: [CGDirectDisplayID: [DisplayMode]]
    var calls: [Call] = []
    var failMode = false
    var failRotation = false
    var failMirroring = false
    var failEnabled = false
    var onMutationHook: (() -> Void)?

    init(displays: [Display], modesByDisplay: [CGDirectDisplayID: [DisplayMode]]) {
        self.fakeDisplays = displays
        self.modesByDisplay = modesByDisplay
    }

    func displays() -> [Display] { fakeDisplays }
    func allModes(of display: CGDirectDisplayID) -> [DisplayMode] { modesByDisplay[display] ?? [] }
    func currentMode(of display: CGDirectDisplayID) -> DisplayMode? {
        fakeDisplays.first(where: { $0.id == display })?.currentMode
    }

    func setMode(_ mode: DisplayMode, on display: CGDirectDisplayID, persistence: ConfigurePersistence) throws {
        onMutationHook?()
        calls.append(.setMode(display, mode.modeNumber))
        if failMode { throw DisplayError.cg("CGSConfigureDisplayMode", .failure) }
        guard let index = fakeDisplays.firstIndex(where: { $0.id == display }) else { throw DisplayError.modeNotFound }
        fakeDisplays[index].currentMode = mode
        fakeDisplays[index].bounds.size = CGSize(width: mode.width, height: mode.height)
    }

    func setRotation(_ degrees: Int, display: CGDirectDisplayID) throws {
        onMutationHook?()
        calls.append(.setRotation(display, degrees))
        if failRotation { throw DisplayError.notSupported("Rotation failed") }
        guard let index = fakeDisplays.firstIndex(where: { $0.id == display }) else { return }
        fakeDisplays[index].rotation = Double(degrees)
    }

    func setMirroring(_ display: CGDirectDisplayID, master: CGDirectDisplayID?) throws {
        onMutationHook?()
        calls.append(.setMirroring(display, master))
        if failMirroring { throw DisplayError.cg("CGConfigureDisplayMirrorOfDisplay", .failure) }
        guard let index = fakeDisplays.firstIndex(where: { $0.id == display }) else { return }
        fakeDisplays[index].mirrorOf = master
    }

    func setEnabled(_ enabled: Bool, display: CGDirectDisplayID) throws {
        onMutationHook?()
        calls.append(.setEnabled(display, enabled))
        if failEnabled { throw DisplayError.cg("CGSConfigureDisplayEnabled", .failure) }
        guard let index = fakeDisplays.firstIndex(where: { $0.id == display }) else { return }
        fakeDisplays[index].isActive = enabled
    }

    func setMain(_ display: CGDirectDisplayID) throws {
        onMutationHook?()
        calls.append(.setMain(display))
        guard let target = fakeDisplays.first(where: { $0.id == display }) else { return }
        let shift = target.bounds.origin
        for index in fakeDisplays.indices {
            fakeDisplays[index].isMain = (fakeDisplays[index].id == display)
            fakeDisplays[index].bounds.origin.x -= shift.x
            fakeDisplays[index].bounds.origin.y -= shift.y
        }
    }

    func setOrigins(_ origins: [CGDirectDisplayID: CGPoint]) throws {
        onMutationHook?()
        calls.append(.setOrigins(origins))
        for (id, origin) in origins {
            if let index = fakeDisplays.firstIndex(where: { $0.id == id }) {
                fakeDisplays[index].bounds.origin = origin
            }
        }
    }
}

@MainActor
private func makeFixture() -> (DisplaySessionController, FakeDisplayBackend, FakeTimerScheduler, () -> Date, (TimeInterval) -> Void) {
    let m4kDefault = makeMode(1, 3360, 1890, scale: 2, hz: 60)
    let m4kAlt = makeMode(2, 2560, 1440, scale: 2, hz: 60)
    let muwDefault = makeMode(10, 3440, 1440, scale: 1, hz: 50)
    let muwAlt = makeMode(11, 2560, 1080, scale: 1, hz: 60)

    let d1 = Display(
        id: 1,
        identity: DisplayIdentity(vendor: 100, model: 200, serial: 1),
        name: "Primary 4K",
        bounds: CGRect(x: 0, y: 0, width: 3360, height: 1890),
        isMain: true,
        isBuiltin: false,
        isActive: true,
        isOnline: true,
        mirrorOf: nil,
        rotation: 0,
        physicalSizeMM: CGSize(width: 600, height: 340),
        currentMode: m4kDefault
    )
    let d2 = Display(
        id: 5,
        identity: DisplayIdentity(vendor: 100, model: 300, serial: 2),
        name: "Ultrawide",
        bounds: CGRect(x: -3440, y: 71, width: 3440, height: 1440),
        isMain: false,
        isBuiltin: false,
        isActive: true,
        isOnline: true,
        mirrorOf: nil,
        rotation: 0,
        physicalSizeMM: CGSize(width: 800, height: 335),
        currentMode: muwDefault
    )

    let backend = FakeDisplayBackend(
        displays: [d1, d2],
        modesByDisplay: [1: [m4kDefault, m4kAlt], 5: [muwDefault, muwAlt]]
    )
    let scheduler = FakeTimerScheduler()
    var now = Date(timeIntervalSince1970: 1_000_000)
    let controller = DisplaySessionController(
        backend: backend,
        timerScheduler: scheduler,
        countdownSeconds: 15,
        maxRevertRetries: 3,
        callbackSuppressionWindow: 1.5,
        nowProvider: { now }
    )
    return (controller, backend, scheduler, { now }, { delta in now = now.addingTimeInterval(delta) })
}

@MainActor
@Suite struct SessionControllerTests {
    @Test func idempotentMutationsMakeNoBackendCallsOrTimers() {
        let (controller, backend, scheduler, _, _) = makeFixture()
        let current4k = backend.fakeDisplays[0].currentMode!

        #expect(controller.setMode(current4k, on: 1) == .unchanged)
        #expect(controller.setRotation(0, display: 5) == .unchanged)
        #expect(controller.setMirroring(5, master: nil) == .unchanged)
        #expect(controller.setEnabled(true, display: 5) == .unchanged)
        #expect(controller.setMain(1) == .unchanged)
        #expect(controller.arrange([1: CGPoint(x: 0.2, y: -0.1), 5: CGPoint(x: -3440.2, y: 71.1)]) == .unchanged)

        let capturedSet = DisplaySetEngine.capture(name: "Current", using: backend)
        let problems = controller.applySet(capturedSet)
        #expect(problems.isEmpty)

        #expect(backend.calls.isEmpty)
        #expect(controller.pendingChange == nil)
        #expect(scheduler.tokens.isEmpty)
    }

    @Test func selfInitiatedCallbacksAreIgnoredDuringAndRightAfterMutation() {
        let (controller, backend, _, _, advance) = makeFixture()
        var ignoredInsideHook: Bool?
        backend.onMutationHook = {
            ignoredInsideHook = controller.shouldIgnoreReconfigurationCallback()
        }

        #expect(!controller.shouldIgnoreReconfigurationCallback())
        #expect(controller.setRotation(90, display: 5) == .applied)
        #expect(ignoredInsideHook == true)
        #expect(controller.shouldIgnoreReconfigurationCallback())

        advance(1.0)
        #expect(controller.shouldIgnoreReconfigurationCallback())

        advance(0.6)
        #expect(!controller.shouldIgnoreReconfigurationCallback())
    }

    @Test func singleTimerPerChangeAndCancelledOnConfirm() {
        let (controller, backend, scheduler, _, _) = makeFixture()
        let altMode = backend.modesByDisplay[1]![1]

        #expect(controller.setMode(altMode, on: 1) == .applied)
        #expect(scheduler.tokens.count == 1)
        #expect(scheduler.activeCount == 1)
        #expect(controller.pendingChange?.secondsLeft == 15)

        // Second change invalidates first timer and leaves strictly one active timer.
        #expect(controller.setRotation(90, display: 5) == .applied)
        #expect(scheduler.tokens.count == 2)
        #expect(scheduler.activeCount == 1)
        #expect(scheduler.tokens[0].isValid == false)
        #expect(scheduler.tokens[1].isValid == true)
        #expect(controller.pendingChange?.displayID == 5)

        controller.confirmPendingChange()
        #expect(scheduler.activeCount == 0)
        #expect(controller.pendingChange == nil)

        // Further ticks do nothing after confirmation.
        let callsBefore = backend.calls.count
        scheduler.tick(times: 20)
        #expect(backend.calls.count == callsBefore)
    }

    @Test func changingBackToBaselineClearsPendingAndCancelsTimer() {
        let (controller, backend, scheduler, _, _) = makeFixture()

        #expect(controller.setRotation(90, display: 5) == .applied)
        #expect(scheduler.activeCount == 1)
        #expect(controller.setRotation(180, display: 5) == .applied)
        #expect(scheduler.activeCount == 1)
        if case .rotation(let prev, let applied)? = controller.pendingChange?.kind {
            #expect(prev == 0)
            #expect(applied == 180)
        } else {
            Issue.record("Expected rotation pending change preserving original baseline 0")
        }

        // User rotates back to original 0° before timeout -> clears timer cleanly.
        #expect(controller.setRotation(0, display: 5) == .applied)
        #expect(scheduler.activeCount == 0)
        #expect(controller.pendingChange == nil)
        #expect(backend.calls == [.setRotation(5, 90), .setRotation(5, 180), .setRotation(5, 0)])
    }

    @Test func autoRevertsModeRotationMirroringAndDisableOnTimeout() {
        let (controller, backend, scheduler, _, _) = makeFixture()

        // 1. Mode revert
        let altMode = backend.modesByDisplay[1]![1]
        #expect(controller.setMode(altMode, on: 1) == .applied)
        scheduler.tick(times: 14)
        #expect(controller.pendingChange?.secondsLeft == 1)
        scheduler.tick(times: 1)
        #expect(controller.pendingChange == nil)
        #expect(scheduler.activeCount == 0)
        #expect(backend.fakeDisplays[0].currentMode?.modeNumber == 1)

        // 2. Rotation revert
        #expect(controller.setRotation(90, display: 5) == .applied)
        scheduler.tick(times: 15)
        #expect(controller.pendingChange == nil)
        #expect(scheduler.activeCount == 0)
        #expect(backend.fakeDisplays[1].rotation == 0)

        // 3. Mirroring revert
        #expect(controller.setMirroring(5, master: 1) == .applied)
        scheduler.tick(times: 15)
        #expect(controller.pendingChange == nil)
        #expect(scheduler.activeCount == 0)
        #expect(backend.fakeDisplays[1].mirrorOf == nil)

        // 4. Disable revert
        #expect(controller.setEnabled(false, display: 5) == .applied)
        #expect(backend.fakeDisplays[1].isActive == false)
        scheduler.tick(times: 15)
        #expect(controller.pendingChange == nil)
        #expect(scheduler.activeCount == 0)
        #expect(backend.fakeDisplays[1].isActive == true)
    }

    @Test func revertDoesNotReapplyWhenDisplayAlreadyRestoredExternally() {
        let (controller, backend, scheduler, _, _) = makeFixture()

        #expect(controller.setRotation(90, display: 5) == .applied)
        #expect(backend.calls.count == 1)

        // Simulate external process restoring rotation back to 0° before the 15s timer expires.
        backend.fakeDisplays[1].rotation = 0

        scheduler.tick(times: 15)
        #expect(controller.pendingChange == nil)
        #expect(scheduler.activeCount == 0)
        // Must NOT call backend.setRotation(5, 0) because state already matches!
        #expect(backend.calls == [.setRotation(5, 90)])
    }

    @Test func revertRetriesAreCappedAndStopCleanlyOnPersistentFailure() {
        let (controller, backend, scheduler, _, _) = makeFixture()

        #expect(controller.setRotation(90, display: 5) == .applied)
        backend.calls.removeAll()
        backend.failRotation = true

        // Timeout fires attempt #1 -> fails -> keeps single retry timer
        scheduler.tick(times: 15)
        #expect(backend.calls.count == 1)
        #expect(controller.pendingChange?.revertAttempts == 1)
        #expect(scheduler.activeCount == 1)

        // Attempt #2 -> fails
        scheduler.tick(times: 1)
        #expect(backend.calls.count == 2)
        #expect(controller.pendingChange?.revertAttempts == 2)
        #expect(scheduler.activeCount == 1)

        // Attempt #3 (maxRevertRetries = 3) -> fails -> clears pending, cancels timer, stops!
        scheduler.tick(times: 1)
        #expect(backend.calls.count == 3)
        #expect(controller.pendingChange == nil)
        #expect(scheduler.activeCount == 0)
        #expect(controller.lastError?.contains("3 attempts") == true)

        // Further ticks or manual revert calls make zero additional backend calls.
        scheduler.tick(times: 10)
        #expect(controller.revertPendingChange() == .unchanged)
        #expect(backend.calls.count == 3)
    }

    @Test func safetyGuardsRejectDisablingLastDisplayAndSelfMirror() {
        let (controller, backend, scheduler, _, _) = makeFixture()
        backend.fakeDisplays[1].isActive = false

        let disableOutcome = controller.setEnabled(false, display: 1)
        #expect(disableOutcome == .failed(DisplayError.wouldDisableLastDisplay.localizedDescription))
        #expect(backend.calls.isEmpty)
        #expect(scheduler.tokens.isEmpty)

        let mirrorSelf = controller.setMirroring(1, master: 1)
        #expect(mirrorSelf == .failed(DisplayError.notSupported("Mirroring a display to itself").localizedDescription))
        #expect(backend.calls.isEmpty)
        #expect(scheduler.tokens.isEmpty)
    }
}
