import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import DerushCore

private var blackAndWhite: Adjustments {
    var adjustments = Adjustments()
    adjustments.blackAndWhite = true
    return adjustments
}

/// JPG rouge, avec date et orientation EXIF.
func redJPG() -> Data {
    let context = CGContext(
        data: nil, width: 16, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 16, height: 8))
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, [
        kCGImagePropertyOrientation: 8,
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:22 20:00:00"],
    ] as CFDictionary)
    CGImageDestinationFinalize(destination)
    return data as Data
}

func firstPixel(_ data: Data) throws -> [Int] {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    var pixel = [UInt8](repeating: 0, count: 4)
    let context = try #require(CGContext(
        data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return pixel.prefix(3).map(Int.init)
}

@Test func convertsToNeutralGrayAndKeepsSizeAndEXIF() throws {
    let gray = try Develop.jpeg(from: redJPG(), blackAndWhite)

    let pixel = try firstPixel(gray)
    #expect(pixel.max()! - pixel.min()! <= 2)
    // Comme à l'écran, la luminance est calculée en lumière linéaire :
    // un rouge pur (0,21) donne environ 127 une fois réencodé, et non 54.
    #expect((117...137).contains(pixel[0]))
    let source = try #require(CGImageSourceCreateWithData(gray as CFData, nil))
    let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    // Les pixels sont écrits à l'endroit : 16 × 8 tourné d'un quart donne 8 × 16.
    #expect(properties[kCGImagePropertyPixelWidth] as? Int == 8)
    #expect(properties[kCGImagePropertyPixelHeight] as? Int == 16)
    #expect(properties[kCGImagePropertyOrientation] as? Int == 1)
    let exif = try #require(properties[kCGImagePropertyExifDictionary] as? [CFString: Any])
    #expect(exif[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:12:22 20:00:00")
}

/// Recopier une session ne doit pas créer de doublon `_2`.
@Test func conversionGivesTheSameBytesEveryTime() throws {
    #expect(try Develop.jpeg(from: redJPG(), blackAndWhite) == Develop.jpeg(from: redJPG(), blackAndWhite))
}

@Test func blackAndWhiteCopyConvertsOnlyTheJPG() throws {
    let card = try TemporaryCard()
    let destination = URL.temporaryDirectory.appending(path: "derush-dest-\(UUID().uuidString)")
    defer {
        card.remove()
        try? FileManager.default.removeItem(at: destination)
    }
    let original = redJPG()
    let jpg = try card.add("DCIM/100_FUJI/A.JPG", original)
    try card.add("DCIM/100_FUJI/A.RAF", Data("raf A".utf8))
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    let photos = try CardScanner.scan(root: card.root).photos
    let plan = SessionPlan(
        photos: photos, decisions: [photos[0].id: .keepJPGAndRAF],
        adjustments: [photos[0].id: blackAndWhite])

    _ = try Transfer.copy(plan, from: card.root, to: destination)
    let receipt = try Transfer.copy(plan, from: card.root, to: destination)

    #expect(try FileManager.default.contentsOfDirectory(atPath: destination.path).sorted() == ["A.JPG", "A.RAF"])
    #expect(try Data(contentsOf: destination.appending(path: "A.JPG")) == Develop.jpeg(from: original, blackAndWhite))
    #expect(try Data(contentsOf: destination.appending(path: "A.RAF")) == Data("raf A".utf8))
    #expect(try Data(contentsOf: jpg) == original)
    #expect(try Transfer.delete(receipt).deletedFiles == 0)
}
