import ChibiResCore
import Foundation

@objc(ApplyDisplaySetCommand)
final class ApplyDisplaySetCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        guard let name = directParameter as? String else {
            scriptErrorNumber = -50
            scriptErrorString = "Give the name of a display set."
            return nil
        }
        let applied = MainActor.assumeIsolated { () -> String? in
            guard let set = AppModel.shared.document.displaySets.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return nil }
            AppModel.shared.apply(set)
            return set.name
        }
        if applied == nil {
            scriptErrorNumber = -1728
            scriptErrorString = "No display set named \(name)."
        }
        return applied
    }
}
