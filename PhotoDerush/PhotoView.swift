import AppKit
import DerushCore
import SwiftUI

struct PhotoView: NSViewRepresentable {
    let viewer: Viewer
    /// Photo à afficher.
    let index: Int
    /// 0 à gauche (ou seul), 1 à droite en comparaison.
    var pane = 0

    func makeNSView(context: Context) -> PhotoNSView {
        PhotoNSView(viewer: viewer, pane: pane)
    }

    func updateNSView(_ view: PhotoNSView, context: Context) {
        // Lire ces valeurs ici fait suivre leurs changements par SwiftUI.
        let photo = viewer.photos.indices.contains(index) ? viewer.photos[index] : nil
        let url = photo?.jpg.url
        view.render(
            url: url,
            screen: url.flatMap { viewer.cache.frame($0, .screen) },
            full: url.flatMap { viewer.cache.frame($0, .full) },
            zoomCenter: viewer.zoomCenter,
            blackAndWhite: photo.map { viewer.blackAndWhite.contains($0.id) } ?? false)
    }
}

/// Affiche une photo ajustée ou à 100 % (un pixel d'image par pixel d'écran).
/// Tant que l'image demandée n'est pas prête, la précédente reste affichée.
final class PhotoNSView: NSView {
    private let viewer: Viewer
    private let pane: Int
    private let imageLayer = CALayer()
    private var url: URL?
    private var frameShown: Frame?
    private var zoomCenter: CGPoint?
    private var mouseDownAt = CGPoint.zero
    private var dragged = false

    init(viewer: Viewer, pane: Int) {
        self.viewer = viewer
        self.pane = pane
        super.init(frame: .zero)
        wantsLayer = true
        layerUsesCoreImageFilters = true
        layer?.backgroundColor = NSColor(DR.bg).cgColor
        layer?.masksToBounds = true
        imageLayer.minificationFilter = .trilinear
        layer?.addSublayer(imageLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func render(url: URL?, screen: Frame?, full: Frame?, zoomCenter: CGPoint?, blackAndWhite: Bool) {
        let frame = zoomCenter == nil ? screen ?? full : full
        guard let frame, let url else {
            if url == nil { imageLayer.contents = nil }
            return
        }
        self.url = url
        self.zoomCenter = zoomCenter
        frameShown = frame

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [viewer, pane] in
            MainActor.assumeIsolated { viewer.didDisplay(url, pane: pane) }
        }
        imageLayer.contents = frame.surface
        imageLayer.filters = blackAndWhite ? [BlackAndWhite.filter()] : nil
        place(frame)
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        guard let frameShown else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        place(frameShown)
        CATransaction.commit()
    }

    /// Pose l'image à sa place, tournée selon son orientation EXIF.
    private func place(_ frame: Frame) {
        let rect = imageRect(frame)
        let angle: CGFloat
        switch frame.orientation {
        case 3: angle = .pi
        case 6: angle = -.pi / 2
        case 8: angle = .pi / 2
        default: angle = 0
        }
        let turned = frame.orientation >= 5
        imageLayer.bounds.size = turned ? CGSize(width: rect.height, height: rect.width) : rect.size
        imageLayer.position = CGPoint(x: rect.midX, y: rect.midY)
        imageLayer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
    }

    private func imageRect(_ frame: Frame) -> CGRect {
        let pixels = frame.displaySize
        let scale: CGFloat
        if zoomCenter == nil {
            scale = min(bounds.width / pixels.width, bounds.height / pixels.height)
        } else {
            scale = 1 / (window?.backingScaleFactor ?? 2)
        }
        let size = CGSize(width: pixels.width * scale, height: pixels.height * scale)
        let center = zoomCenter ?? CGPoint(x: 0.5, y: 0.5)
        return CGRect(
            x: origin(view: bounds.width, image: size.width, center: center.x),
            y: origin(view: bounds.height, image: size.height, center: center.y),
            width: size.width, height: size.height)
    }

    /// Place `center` au milieu de la vue sans laisser de vide sur les bords.
    private func origin(view: CGFloat, image: CGFloat, center: CGFloat) -> CGFloat {
        if image <= view { return (view - image) / 2 }
        return min(0, max(view - image, view / 2 - center * image))
    }

    // Seul le premier volet prend le clavier : le second disparaît en quittant la comparaison.
    override var acceptsFirstResponder: Bool { pane == 0 }

    override func viewDidMoveToWindow() {
        if pane == 0 { window?.makeFirstResponder(self) }
    }

    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .leftArrow: viewer.show(viewer.index - 1)
        case .rightArrow: viewer.show(viewer.index + 1)
        default:
            // Une touche maintenue ne doit pas enchaîner les choix.
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "j" where !event.isARepeat: viewer.decide(.keepJPG)
            case "r" where !event.isARepeat: viewer.decide(.keepJPGAndRAF)
            case "x" where !event.isARepeat: viewer.decide(.delete)
            case "b" where !event.isARepeat: viewer.toggleBlackAndWhite()
            case "z": viewer.toggleZoom()
            case "c": viewer.toggleCompare()
            default: super.keyDown(with: event)
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownAt = event.locationInWindow
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        // Un clic au trackpad bouge souvent d'un ou deux points.
        let distance = hypot(
            event.locationInWindow.x - mouseDownAt.x, event.locationInWindow.y - mouseDownAt.y)
        dragged = dragged || distance > 3
        guard dragged, zoomCenter != nil, imageLayer.frame.width > 0 else { return }
        // Repartir de la position affichée évite une zone morte sur les bords.
        let rect = imageLayer.frame
        viewer.zoomCenter = CGPoint(
            x: (bounds.midX - rect.minX - event.deltaX) / rect.width,
            y: (bounds.midY - rect.minY + event.deltaY) / rect.height)
    }

    override func mouseUp(with event: NSEvent) {
        guard !dragged else { return }
        if viewer.zoomCenter != nil {
            viewer.zoomCenter = nil
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        let rect = imageLayer.frame
        guard rect.contains(point) else { return }
        viewer.zoomCenter = CGPoint(
            x: (point.x - rect.minX) / rect.width,
            y: (point.y - rect.minY) / rect.height)
    }
}
