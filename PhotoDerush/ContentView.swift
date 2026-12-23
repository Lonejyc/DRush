import SwiftUI

struct ContentView: View {
    let viewer: Viewer

    var body: some View {
        Group {
            if viewer.photos.isEmpty {
                OpeningView(viewer: viewer)
            } else {
                CullingView(viewer: viewer)
            }
        }
        .task {
            if let files = Benchmark.files { await Benchmark.run(viewer, files: files) }
        }
    }
}
