import DerushCore
import Sparkle
import SwiftUI

@main
struct PhotoDerushApp: App {
    @State private var viewer = Viewer()
    private let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

    var body: some Scene {
        Window("DRush", id: "main") {
            ContentView(viewer: viewer)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Rechercher les mises à jour…") { updater.checkForUpdates(nil) }
            }
            // La touche est écrite dans le libellé : `KeyCatcher` la traite, et un raccourci
            // de menu sans modificateur gênerait la saisie dans les autres fenêtres.
            CommandMenu("Photo") {
                ForEach(ShortcutAction.groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.actions, id: \.self) { action in
                            Button("\(action.title)   (\(viewer.shortcuts.label(action)))") {
                                viewer.perform(action)
                            }
                            .disabled(!viewer.isOpen || viewer.finishing)
                        }
                    }
                }
            }
        }
        Settings {
            ShortcutSettingsView(store: viewer.shortcuts)
                .preferredColorScheme(.dark)
        }
    }
}
