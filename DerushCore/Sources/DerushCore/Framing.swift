import CoreGraphics
import Foundation

/// Géométrie du recadrage. Les rectangles sont en 0...1, origine en haut à gauche.
public enum Framing {
    public static let full = CGRect(x: 0, y: 0, width: 1, height: 1)
    static let minimumSide = 0.05

    public enum Ratio: String, CaseIterable, Sendable {
        case free, original, square, threeTwo, fourFive, sixteenNine

        /// Largeur / hauteur en pixels, long côté dans le sens du cadre (ou l'inverse avec `pivoted`).
        public func value(for frame: CGSize, pivoted: Bool) -> Double? {
            let long: Double
            switch self {
            case .free: return nil
            case .original: long = max(frame.width, frame.height) / min(frame.width, frame.height)
            case .square: long = 1
            case .threeTwo: long = 3.0 / 2
            case .fourFive: long = 5.0 / 4
            case .sixteenNine: long = 16.0 / 9
            }
            return (frame.width >= frame.height) != pivoted ? long : 1 / long
        }
    }

    /// Plus grand rectangle de mêmes proportions qui tient dans l'image inclinée, sans coin vide.
    public static func straightenedSize(_ size: CGSize, degrees: Double) -> CGSize {
        let angle = abs(degrees) * .pi / 180
        let ratio = max(size.width / size.height, size.height / size.width)
        let scale = 1 / (cos(angle) + ratio * sin(angle))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    /// Taille disponible pour le recadrage, après rotation et redressement.
    public static func frameSize(of image: CGSize, _ a: Adjustments) -> CGSize {
        let turned = a.rotation & 1 == 1 ? CGSize(width: image.height, height: image.width) : image
        return straightenedSize(turned, degrees: a.straighten)
    }

    /// Le rectangle après un quart de tour dans le sens des aiguilles d'une montre.
    public static func rotatedClockwise(_ rect: CGRect) -> CGRect {
        CGRect(x: 1 - rect.maxY, y: rect.minX, width: rect.height, height: rect.width)
    }

    /// Plus grand rectangle centré aux proportions demandées (en pixels).
    public static func centered(ratio: Double, in frame: CGSize) -> CGRect {
        let relative = ratio * frame.height / frame.width
        let size = relative > 1 ? CGSize(width: 1, height: 1 / relative) : CGSize(width: relative, height: 1)
        return CGRect(
            x: (1 - size.width) / 2, y: (1 - size.height) / 2, width: size.width, height: size.height)
    }

    public enum Handle: CaseIterable, Sendable {
        case move, topLeft, topRight, bottomLeft, bottomRight
    }

    /// Rectangle après avoir tiré `handle` de `translation`. `ratio` est en pixels, nil : libre.
    public static func drag(
        _ rect: CGRect, _ handle: Handle, by translation: CGSize, ratio: Double?, in frame: CGSize
    ) -> CGRect {
        if handle == .move {
            return CGRect(
                x: min(max(0, rect.minX + translation.width), 1 - rect.width),
                y: min(max(0, rect.minY + translation.height), 1 - rect.height),
                width: rect.width, height: rect.height)
        }
        let left = handle == .topLeft || handle == .bottomLeft
        let top = handle == .topLeft || handle == .topRight
        // Le coin opposé ne bouge pas.
        let anchor = CGPoint(x: left ? rect.maxX : rect.minX, y: top ? rect.maxY : rect.minY)
        let maxWidth = left ? anchor.x : 1 - anchor.x
        let maxHeight = top ? anchor.y : 1 - anchor.y
        var width = min(max(minimumSide, rect.width + (left ? -translation.width : translation.width)), maxWidth)
        var height = min(max(minimumSide, rect.height + (top ? -translation.height : translation.height)), maxHeight)
        if let ratio {
            let relative = ratio * frame.height / frame.width
            width = min(max(width, height * relative), maxWidth, maxHeight * relative)
            height = width / relative
        }
        return CGRect(
            x: left ? anchor.x - width : anchor.x, y: top ? anchor.y - height : anchor.y,
            width: width, height: height)
    }
}
