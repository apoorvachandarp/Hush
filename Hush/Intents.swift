// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import AppIntents

extension NoiseMode: AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Noise control"
    static var caseDisplayRepresentations: [NoiseMode: DisplayRepresentation] = [
        .anc: "Noise cancelling",
        .ambient: "Ambient sound",
        .off: "Off"
    ]
}

/// "Hey Siri, set Hush to noise cancelling", Shortcuts automations, the Action Button.
struct SetNoiseModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Set noise control"
    static var description = IntentDescription("Switches your Galaxy Buds between noise cancelling, ambient sound and off.")

    @Parameter(title: "Mode")
    var mode: NoiseMode

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let manager = BudsManager.shared
        guard await manager.waitUntilReady() else {
            return .result(dialog: "Your Buds aren't connected.")
        }
        let target = mode
        let sent = await MainActor.run { manager.setMode(target) }
        return .result(dialog: sent ? "\(target.title) on." : "Couldn't reach your Buds.")
    }
}

struct HushShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SetNoiseModeIntent(),
            phrases: [
                "Set \(.applicationName) to \(\.$mode)",
                "Switch \(.applicationName) to \(\.$mode)"
            ],
            shortTitle: "Noise control",
            systemImageName: "ear"
        )
    }
}
