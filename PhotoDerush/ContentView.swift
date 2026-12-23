import SwiftUI

struct ContentView: View {
    let viewer: Viewer
    @State private var choosingFolder = false

    var body: some View {
        ZStack {
            PhotoView(viewer: viewer)
            if viewer.urls.isEmpty {
                Button("Ouvrir un dossier…") { choosingFolder = true }
            }
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            guard let folder = try? result.get() else { return }
            let files = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
            viewer.open(files
                .filter { $0.pathExtension.lowercased() == "jpg" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent })
        }
        .task {
            if let files = Benchmark.files { await Benchmark.run(viewer, files: files) }
        }
    }
}
