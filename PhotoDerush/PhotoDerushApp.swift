import SwiftUI

@main
struct PhotoDerushApp: App {
    @State private var viewer = Viewer()

    var body: some Scene {
        Window("DRush", id: "main") {
            ContentView(viewer: viewer)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
    }
}
