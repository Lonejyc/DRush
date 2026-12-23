import SwiftUI

@main
struct PhotoDerushApp: App {
    @State private var viewer = Viewer()

    var body: some Scene {
        Window("Photo Derush", id: "main") {
            ContentView(viewer: viewer)
                .frame(minWidth: 900, minHeight: 600)
        }
    }
}
