import CoreVideo
import Foundation
import IOSurface
import ImageIO
import VideoToolbox

/// Image décodée, prête à être posée sur un `CALayer` sans recopie.
/// Les pixels restent dans le sens du capteur : `orientation` (EXIF) est appliquée à l'affichage.
struct Frame: @unchecked Sendable {
    let buffer: CVPixelBuffer
    let orientation: Int
    let colorSpace: CGColorSpace
    /// Grand côté du fichier, avant la réduction à l'écran.
    let sourceLongSide: Int

    var surface: IOSurface {
        unsafeBitCast(CVPixelBufferGetIOSurface(buffer)!.takeUnretainedValue(), to: IOSurface.self)
    }

    /// Taille en pixels une fois l'image remise à l'endroit.
    var displaySize: CGSize {
        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        return orientation >= 5 ? CGSize(width: size.height, height: size.width) : size
    }
}

/// Décodage JPEG par le bloc matériel (environ 50 ms pour 40 MP).
enum ImageDecoder {
    /// `maxPixelSize` nil donne la pleine résolution.
    static func decode(_ data: Data, maxPixelSize: Int?) -> Frame? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let scale = maxPixelSize.map { min(1, Double($0) / Double(max(width, height))) } ?? 1

        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreate(
            allocator: nil, codecType: kCMVideoCodecType_JPEG,
            width: Int32(width), height: Int32(height), extensions: nil,
            formatDescriptionOut: &format)
        let attributes: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: Int((Double(width) * scale).rounded()),
            kCVPixelBufferHeightKey: Int((Double(height) * scale).rounded()),
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        var session: VTDecompressionSession?
        guard let format, let sample = sample(data, format),
            VTDecompressionSessionCreate(
                allocator: nil, formatDescription: format, decoderSpecification: nil,
                imageBufferAttributes: attributes as CFDictionary, outputCallback: nil,
                decompressionSessionOut: &session) == noErr,
            let session
        else { return nil }
        defer { VTDecompressionSessionInvalidate(session) }

        // Sans `_EnableAsynchronousDecompression`, le rappel a lieu avant le retour de l'appel.
        nonisolated(unsafe) var output: CVPixelBuffer?
        VTDecompressionSessionDecodeFrame(
            session, sampleBuffer: sample, flags: [], infoFlagsOut: nil
        ) { _, _, buffer, _, _ in output = buffer }
        guard let output else { return nil }

        // La couleur est convertie par le compositeur à partir du profil du fichier.
        let colorSpace = CGImageSourceCreateImageAtIndex(source, 0, nil)?.colorSpace
            ?? CGColorSpace(name: CGColorSpace.sRGB)!
        if let profile = colorSpace.copyPropertyList() {
            if let surface = CVPixelBufferGetIOSurface(output)?.takeUnretainedValue() {
                IOSurfaceSetValue(surface, kIOSurfaceColorSpace, profile)
            }
        }
        return Frame(
            buffer: output, orientation: orientation, colorSpace: colorSpace,
            sourceLongSide: max(width, height))
    }

    private static func sample(_ data: Data, _ format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: data.count, blockAllocator: nil,
            customBlockSource: nil, offsetToData: 0, dataLength: data.count,
            flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let block else { return nil }
        data.withUnsafeBytes {
            _ = CMBlockBufferReplaceDataBytes(
                with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0,
                dataLength: data.count)
        }
        var sample: CMSampleBuffer?
        var size = data.count
        CMSampleBufferCreateReady(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1,
            sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1,
            sampleSizeArray: &size, sampleBufferOut: &sample)
        return sample
    }
}
