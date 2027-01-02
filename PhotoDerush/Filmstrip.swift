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
                LazyVStack(spacing: 4) {
                    ForEach(Array(viewer.photos.enumerated()), id: \.element.id) { index, photo in
                        Button {
                            viewer.show(index)
                        } label: {
                            Thumbnail(
                                url: photo.jpg.url, size: size,
                                decision: viewer.decisions[photo.id],
                                adjustments: viewer.adjustments(of: photo))
                                .overlay {
                                    if index == viewer.index {
                                        RoundedRectangle(cornerRadius: 2)
                                            .strokeBorder(DR.textPrimary, lineWidth: 1.5)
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
            .overlay(alignment: .trailing) { DR.separator.frame(width: 1) }
            .onAppear { proxy.scrollTo(viewer.index, anchor: .center) }
            .onChange(of: viewer.index) { _, index in proxy.scrollTo(index, anchor: .center) }
        }
    }
}

struct Thumbnail: View {
    let url: URL
    let size: CGSize
    var decision: Decision?
    var adjustments = Adjustments()
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            DR.bg
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .opacity(decision == .delete ? 0.45 : 1)
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) {
            if let decision { decision.color.frame(height: 2) }
        }
        .overlay(alignment: .bottomTrailing) {
            if let decision {
                DecisionMark(decision: decision, size: 9, color: DR.onAccent)
                    .padding(2.5)
                    .background(decision.color, in: .rect(cornerRadius: 2))
                    .padding(4)
            }
        }
        .overlay(alignment: .bottomLeading) {
            HStack(spacing: 2) {
                if adjustments.blackAndWhite { Tag(text: "N&B") }
                if adjustments.isRetouched {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 9, weight: .medium))
                        .foregroundStyle(DR.textPrimary)
                        .padding(3)
                        .background(DR.surfaceRaised, in: .rect(cornerRadius: 3))
                }
            }
            .padding(3)
        }
        .clipShape(.rect(cornerRadius: 2))
        .contentShape(.rect)
        .task(id: Source(url: url, adjustments: adjustments)) {
            // Pendant qu'un curseur bouge, on attend qu'il s'arrête avant de relire le fichier.
            if image != nil, (try? await Task.sleep(for: .milliseconds(200))) == nil { return }
            image = await Self.load(url, adjustments)
        }
    }

    private struct Source: Hashable {
        let url: URL
        let adjustments: Adjustments
    }

    /// Utilise la miniature EXIF, sans lire tout le fichier. Un cadre modifié demande la vraie
    /// image : la miniature EXIF a souvent des bandes noires.
    @concurrent
    private static func load(_ url: URL, _ adjustments: Adjustments) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let key = adjustments.hasGeometry
            ? kCGImageSourceCreateThumbnailFromImageAlways : kCGImageSourceCreateThumbnailFromImageIfAbsent
        let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            key: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: adjustments.hasGeometry ? 640 : 216,
        ] as CFDictionary)
        guard let thumbnail, !adjustments.isNeutral else { return thumbnail }
        let image = Develop.apply(adjustments, to: CIImage(cgImage: thumbnail), detailScale: 0.05)
        return PreviewRenderer.context.createCGImage(image, from: image.extent)
    }
}
