import CoreImage
import CoreVideo
import DerushCore
import IOSurface

/// Aperçu d'une retouche : même traitement que la copie, rendu par le GPU.
enum PreviewRenderer {
    static let context = CIContext(options: [.cacheIntermediates: false])

    static func develop(_ frame: Frame, _ adjustments: Adjustments) -> Frame {
        let source = CIImage(cvPixelBuffer: frame.buffer, options: [.colorSpace: frame.colorSpace])
            .oriented(forExifOrientation: Int32(frame.orientation))
        let longSide = max(source.extent.width, source.extent.height)
        let image = Develop.apply(
            adjustments, to: source, detailScale: Double(longSide) / Double(frame.sourceLongSide))
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(
            nil, Int(image.extent.width), Int(image.extent.height), kCVPixelFormatType_32BGRA,
            [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &buffer)
        guard let buffer else { return frame }
        context.render(image, to: buffer, bounds: image.extent, colorSpace: frame.colorSpace)
        if let profile = frame.colorSpace.copyPropertyList(),
            let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue()
        {
            IOSurfaceSetValue(surface, kIOSurfaceColorSpace, profile)
        }
        return Frame(
            buffer: buffer, orientation: 1, colorSpace: frame.colorSpace,
            sourceLongSide: frame.sourceLongSide)
    }
}
