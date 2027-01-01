import DerushCore
import SwiftUI

/// Rectangle de recadrage posé sur la photo ajustée : on le déplace ou on tire ses coins.
struct CropOverlay: View {
    let viewer: Viewer
    /// Taille en pixels de la photo avant recadrage.
    let frame: CGSize
    /// Rectangle au début du geste.
    @State private var start: CGRect?

    var body: some View {
        GeometryReader { geometry in
            // Même ajustement que `PhotoNSView`.
            let scale = min(geometry.size.width / frame.width, geometry.size.height / frame.height)
            let size = CGSize(width: frame.width * scale, height: frame.height * scale)
            let image = CGRect(
                x: (geometry.size.width - size.width) / 2, y: (geometry.size.height - size.height) / 2,
                width: size.width, height: size.height)
            let crop = viewer.cropDraft?.crop ?? Framing.full
            let rect = CGRect(
                x: image.minX + crop.minX * size.width, y: image.minY + crop.minY * size.height,
                width: crop.width * size.width, height: crop.height * size.height)

            ZStack(alignment: .topLeading) {
                // Ce qui sera coupé est assombri.
                Path { path in
                    path.addRect(image)
                    path.addRect(rect)
                }
                .fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
                thirds(rect).stroke(.white.opacity(0.35), lineWidth: 1)
                Rectangle().strokeBorder(.white, lineWidth: 1.5)
                    .frame(width: rect.width, height: rect.height)
                    .contentShape(.rect)
                    .offset(x: rect.minX, y: rect.minY)
                    .gesture(drag(.move, in: size))
                handle(.topLeft, at: CGPoint(x: rect.minX, y: rect.minY), in: size)
                handle(.topRight, at: CGPoint(x: rect.maxX, y: rect.minY), in: size)
                handle(.bottomLeft, at: CGPoint(x: rect.minX, y: rect.maxY), in: size)
                handle(.bottomRight, at: CGPoint(x: rect.maxX, y: rect.maxY), in: size)
            }
        }
        .accessibilityLabel("Cadre de recadrage")
    }

    private func thirds(_ rect: CGRect) -> Path {
        Path { path in
            for third in [1.0 / 3, 2.0 / 3] {
                path.move(to: CGPoint(x: rect.minX + rect.width * third, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX + rect.width * third, y: rect.maxY))
                path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * third))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * third))
            }
        }
    }

    private func handle(_ handle: Framing.Handle, at point: CGPoint, in size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(.white)
            .frame(width: 12, height: 12)
            .frame(width: 32, height: 32)
            .contentShape(.rect)
            .position(point)
            .gesture(drag(handle, in: size))
    }

    private func drag(_ handle: Framing.Handle, in size: CGSize) -> some Gesture {
        DragGesture(coordinateSpace: .global)
            .onChanged { value in
                guard let draft = viewer.cropDraft else { return }
                let origin = start ?? draft.crop ?? Framing.full
                start = origin
                viewer.cropDraft?.crop = Framing.drag(
                    origin, handle,
                    by: CGSize(
                        width: value.translation.width / size.width,
                        height: value.translation.height / size.height),
                    ratio: viewer.cropRatio.value(for: frame, pivoted: viewer.cropPivoted), in: frame)
            }
            .onEnded { _ in start = nil }
    }
}
