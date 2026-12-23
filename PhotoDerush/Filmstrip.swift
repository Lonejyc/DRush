import DerushCore
import ImageIO
import SwiftUI

/// Bande verticale de miniatures, avec l'état de chaque photo.
struct Filmstrip: View {
    let viewer: Viewer
    let compact: Bool

    var body: some View {
        let size = compact ? CGSize(width: 68, height: 46) : CGSize(width: 108, height: 72)
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 6) {
                    ForEach(Array(viewer.photos.enumerated()), id: \.element.id) { index, photo in
                        Button {
                            viewer.show(index)
                        } label: {
                            Thumbnail(
                                url: photo.jpg.url, size: size,
                                decision: viewer.decisions[photo.id],
                                blackAndWhite: viewer.blackAndWhite.contains(photo.id))
                                .overlay {
                                    if index == viewer.index {
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(DR.textPrimary, lineWidth: 3)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(photo.jpg.url.lastPathComponent)
                        .id(index)
                    }
                }
                .padding(8)
            }
            .scrollIndicators(.never)
            .frame(width: compact ? 84 : 128)
            .background(DR.surface)
            .onAppear { proxy.scrollTo(viewer.index, anchor: .center) }
            .onChange(of: viewer.index) { _, index in proxy.scrollTo(index, anchor: .center) }
        }
    }
}

struct Thumbnail: View {
    let url: URL
    let size: CGSize
    var decision: Decision?
    var blackAndWhite = false
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            DR.bg
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .grayscale(blackAndWhite ? 1 : 0)
                    .opacity(decision == .delete ? 0.45 : 1)
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) {
            if let decision { decision.color.frame(height: 3) }
        }
        .overlay(alignment: .bottomTrailing) {
            if let decision {
                DecisionMark(decision: decision, size: 11, color: DR.onAccent)
                    .padding(3)
                    .background(decision.color, in: .rect(cornerRadius: 4))
                    .padding(4)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if blackAndWhite { Tag(text: "N&B").padding(3) }
        }
        .clipShape(.rect(cornerRadius: 6))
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
            kCGImageSourceThumbnailMaxPixelSize: 216,
        ] as CFDictionary)
    }
}
