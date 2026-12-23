import SwiftUI

struct ContentView: View {
    let viewer: Viewer

    var body: some View {
        Group {
            if !viewer.isOpen {
                OpeningView(viewer: viewer)
            } else {
                CullingView(viewer: viewer)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DR.bg)
        // L'en-tête remplace la barre de titre.
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(.dark)
        .task {
            if let files = Benchmark.files { await Benchmark.run(viewer, files: files) }
        }
    }
}
