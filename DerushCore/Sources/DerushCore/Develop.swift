import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Applique une retouche. Le même traitement sert à l'aperçu et au fichier copié.
public enum Develop {
    /// `image` est déjà à l'endroit. `detailScale` vaut 1 en pleine résolution, moins sur une
    /// image réduite : la netteté garde ainsi le même rendu.
    public static func apply(_ a: Adjustments, to image: CIImage, detailScale: Double = 1) -> CIImage {
        var image = frame(a, image)
        let extent = image.extent
        if a.exposure != 0 {
            image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: a.exposure])
        }
        if a.temperature != 0 || a.tint != 0 {
            // Déclarer une lumière d'origine plus bleue réchauffe l'image, et inversement.
            let kelvin = 6500 + a.temperature * (a.temperature > 0 ? 3500 : 2500)
            image = image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: kelvin, y: a.tint * 50),
                "inputTargetNeutral": CIVector(x: 6500, y: 0),
            ])
        }
        image = toneCurve(a, image)
        if a.vibrance != 0 {
            image = image.applyingFilter("CIVibrance", parameters: ["inputAmount": a.vibrance])
        }
        if a.blackAndWhite || a.saturation != 0 {
            image = image.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: a.blackAndWhite ? 0 : 1 + a.saturation
            ])
        }
        if a.sharpness > 0 {
            image = image.clampedToExtent().applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: a.sharpness * 1.5,
                kCIInputRadiusKey: 1.7 * detailScale,
            ])
        }
        return image.cropped(to: extent)
    }

    /// Contraste, hautes lumières, ombres, blancs et noirs dans une seule courbe.
    private static func toneCurve(_ a: Adjustments, _ image: CIImage) -> CIImage {
        guard [a.contrast, a.highlights, a.shadows, a.whites, a.blacks].contains(where: { $0 != 0 })
        else { return image }
        let black = CGPoint(x: max(0, -a.blacks) * 0.12, y: max(0, a.blacks) * 0.12)
        let white = CGPoint(x: 1 - max(0, a.whites) * 0.12, y: 1 + min(0, a.whites) * 0.12)
        // La courbe doit rester croissante.
        let low = max(black.y + 0.02, 0.25 + a.shadows * 0.12 - a.contrast * 0.08)
        let high = min(white.y - 0.02, 0.75 + a.highlights * 0.12 + a.contrast * 0.08)
        let points = [black, CGPoint(x: 0.25, y: low), CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.75, y: high), white]
        var parameters: [String: Any] = [:]
        for (rank, point) in points.enumerated() {
            parameters["inputPoint\(rank)"] = CIVector(x: point.x, y: point.y)
        }
        return image.applyingFilter("CIToneCurve", parameters: parameters)
    }

    /// Rotation, redressement puis recadrage. Le résultat part de l'origine.
    private static func frame(_ a: Adjustments, _ image: CIImage) -> CIImage {
        var image = image
        // Orientations EXIF qui tournent de 90°, 180° et 270°.
        let turns: [Int32] = [1, 6, 3, 8]
        if a.rotation != 0 { image = image.oriented(forExifOrientation: turns[a.rotation & 3]) }
        if a.straighten != 0 {
            let size = image.extent.size
            let kept = Framing.straightenedSize(size, degrees: a.straighten)
            let center = CGPoint(x: image.extent.midX, y: image.extent.midY)
            let rotation = CGAffineTransform(translationX: center.x, y: center.y)
                .rotated(by: -a.straighten * .pi / 180)
                .translatedBy(x: -center.x, y: -center.y)
            image = image.transformed(by: rotation).cropped(to: CGRect(
                x: (center.x - kept.width / 2).rounded(.up), y: (center.y - kept.height / 2).rounded(.up),
                width: kept.width.rounded(.down) - 1, height: kept.height.rounded(.down) - 1))
        }
        if let crop = a.crop {
            let extent = image.extent
            // Core Image compte depuis le bas.
            image = image.cropped(to: CGRect(
                x: extent.minX + (crop.minX * extent.width).rounded(),
                y: extent.minY + ((1 - crop.maxY) * extent.height).rounded(),
                width: (crop.width * extent.width).rounded(),
                height: (crop.height * extent.height).rounded()))
        }
        return image.transformed(
            by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
    }

    /// Retouche un JPG en gardant son profil couleur et ses données EXIF.
    /// Les pixels sont écrits à l'endroit.
    public static func jpeg(from data: Data, _ adjustments: Adjustments) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            var properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { throw CocoaError(.fileReadCorruptFile) }

        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let upright = CIImage(cgImage: image).oriented(forExifOrientation: Int32(orientation))
        let developed = apply(adjustments, to: upright)
        // Calcul en lumière linéaire (réglage par défaut), comme l'aperçu.
        let context = CIContext()
        let output = NSMutableData()
        guard let rendered = context.createCGImage(
                developed, from: developed.extent, format: .RGBA8, colorSpace: image.colorSpace),
            let destination = CGImageDestinationCreateWithData(
                output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }

        properties[kCGImagePropertyPixelWidth] = nil
        properties[kCGImagePropertyPixelHeight] = nil
        properties[kCGImagePropertyOrientation] = 1
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = rendered.width
            exif[kCGImagePropertyExifPixelYDimension] = rendered.height
            properties[kCGImagePropertyExifDictionary] = exif
        }
        properties[kCGImageDestinationLossyCompressionQuality] = 0.95
        // La miniature d'origine ne correspond plus.
        properties[kCGImageDestinationEmbedThumbnail] = true
        CGImageDestinationAddImage(destination, rendered, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return output as Data
    }
}
