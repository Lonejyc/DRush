import DerushCore
import ImageIO
import SwiftUI

/// Bande de miniatures, avec l'état de chaque photo.
struct Filmstrip: View {
    let viewer: Viewer

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
                    ForEach(Array(viewer.photos.enumerated()), id: \.element.id) { index, photo in
                        Button {
                            viewer.show(index)
                        } label: {
                            Thumbnail(
                                url: photo.jpg.url, decision: viewer.decisions[photo.id],
                                blackAndWhite: viewer.blackAndWhite.contains(photo.id))
                                .border(index == viewer.index ? Color.accentColor : .clear, width: 3)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(photo.jpg.url.lastPathComponent)
                        .id(index)
                    }
                }
                .padding(4)
            }
            .frame(height: 80)
            .onChange(of: viewer.index) { _, index in proxy.scrollTo(index, anchor: .center) }
        }
    }
}

private struct Thumbnail: View {
    let url: URL
    let decision: Decision?
    let blackAndWhite: Bool
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Color.black
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .grayscale(blackAndWhite ? 1 : 0)
            }
        }
        .frame(width: 96, height: 72)
        .overlay(alignment: .bottomTrailing) {
            if let decision {
                Image(systemName: decision.symbol)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(3)
                    .background(decision.color, in: .rect(cornerRadius: 3))
                    .padding(3)
            }
        }
        .contentShape(.rect)
        .task(id: url) { image = await Self.load(url) }
    }

    /// Utilise la miniature EXIF, sans lire tout le fichier.
    @concurrent
    private static func load(_ url: URL) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 192,
        ] as CFDictionary)
    }
}
