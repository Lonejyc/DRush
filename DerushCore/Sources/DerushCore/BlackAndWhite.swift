import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Noir et blanc neutre : saturation à zéro, sans autre réglage.
public enum BlackAndWhite {
    /// Le même filtre sert à l'aperçu et au fichier copié.
    public static func filter() -> CIFilter {
        CIFilter(name: "CIColorControls", parameters: [kCIInputSaturationKey: 0])!
    }

    /// Convertit un JPG en gardant sa taille, son profil couleur et ses données EXIF.
    public static func jpeg(from data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { throw CocoaError(.fileReadCorruptFile) }

        let filter = filter()
        filter.setValue(CIImage(cgImage: image), forKey: kCIInputImageKey)
        // Calcul en lumière linéaire (réglage par défaut), comme le filtre appliqué à l'écran.
        let context = CIContext()
        let output = NSMutableData()
        guard let gray = filter.outputImage,
            let rendered = context.createCGImage(
                gray, from: gray.extent, format: .RGBA8, colorSpace: image.colorSpace),
            let destination = CGImageDestinationCreateWithData(
                output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        var options = properties
        options[kCGImageDestinationLossyCompressionQuality] = 0.95
        // La miniature d'origine est en couleur.
        options[kCGImageDestinationEmbedThumbnail] = true
        CGImageDestinationAddImage(destination, rendered, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return output as Data
    }
}
