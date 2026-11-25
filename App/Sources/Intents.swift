import AppIntents
import ChibiResCore
import Foundation

struct DisplaySetEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Display Set"
    static let defaultQuery = DisplaySetQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct DisplaySetQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [DisplaySetEntity] {
        AppModel.shared.document.displaySets.filter { identifiers.contains($0.id) }.map { DisplaySetEntity(id: $0.id, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [DisplaySetEntity] {
        AppModel.shared.document.displaySets.map { DisplaySetEntity(id: $0.id, name: $0.name) }
    }
}

struct ApplyDisplaySetIntent: AppIntent {
    static let title: LocalizedStringResource = "Apply Display Set"
    static let description = IntentDescription("Switches your displays to a saved ChibiRes display set.")

    @Parameter(title: "Display Set")
    var displaySet: DisplaySetEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let set = AppModel.shared.document.displaySets.first(where: { $0.id == displaySet.id }) else {
            return .result(dialog: "That display set no longer exists.")
        }
        AppModel.shared.apply(set)
        return .result(dialog: "Applied \(set.name).")
    }
}

struct SetResolutionIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Resolution"
    static let description = IntentDescription("Sets the main display to a resolution, if the display offers it.")

    @Parameter(title: "Width") var width: Int
    @Parameter(title: "Height") var height: Int
    @Parameter(title: "HiDPI", default: true) var hiDPI: Bool

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let display = model.displays.first(where: \.isMain),
              let mode = DisplayService.allModes(of: display.id).filter({ $0.matches(width: width, height: height, hiDPI: hiDPI, refreshRate: nil) }).max(by: { $0.refreshRate < $1.refreshRate }) else {
            return .result(dialog: "The main display does not offer \(width) × \(height).")
        }
        model.setMode(mode, on: display, confirm: false)
        return .result(dialog: "Set \(display.name) to \(mode.resolutionLabel).")
    }
}

struct ChibiResShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ApplyDisplaySetIntent(), phrases: ["Apply a display set in \(.applicationName)"], shortTitle: "Apply Display Set", systemImageName: "rectangle.3.group")
    }
}
