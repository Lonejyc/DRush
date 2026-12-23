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
        }
    }
}
