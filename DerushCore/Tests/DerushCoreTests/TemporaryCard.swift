import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Fausse carte dans un dossier temporaire.
struct TemporaryCard {
    let root: URL

    init(root: URL = URL.temporaryDirectory.appending(path: "derush-\(UUID().uuidString)")) throws {
        self.root = root
        try FileManager.default.createDirectory(
            at: root.appending(path: "DCIM"), withIntermediateDirectories: true)
    }

    @discardableResult
    func add(_ path: String, _ data: Data = Data("contenu".utf8)) throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    /// JPG minuscule, avec une date EXIF si elle est donnée.
    static func jpg(takenAt: String? = nil) -> Data {
        let context = CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        var properties: [CFString: Any] = [:]
        if let takenAt {
            properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: takenAt]
        }
        CGImageDestinationAddImage(destination, context.makeImage()!, properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
