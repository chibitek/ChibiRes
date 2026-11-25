import Carbon
import ChibiResCore
import Foundation

@MainActor
final class HotkeyCenter {
    static let shared = HotkeyCenter()

    private var references: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var handler: EventHandlerRef?

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let identifier = hotKeyID.id
            MainActor.assumeIsolated { HotkeyCenter.shared.fire(identifier) }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    private func fire(_ identifier: UInt32) {
        actions[identifier]?()
    }

    func register(_ bindings: [(Hotkey, () -> Void)]) -> [Hotkey] {
        installHandler()
        references.forEach { UnregisterEventHotKey($0) }
        references.removeAll()
        actions.removeAll()
        var failed: [Hotkey] = []
        for (index, binding) in bindings.enumerated() {
            let identifier = UInt32(index + 1)
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(binding.0.keyCode, binding.0.modifiers, EventHotKeyID(signature: 0x4348_4252, id: identifier), GetApplicationEventTarget(), 0, &reference)
            if status == noErr, let reference {
                references.append(reference)
                actions[identifier] = binding.1
            } else {
                failed.append(binding.0)
            }
        }
        return failed
    }
}
