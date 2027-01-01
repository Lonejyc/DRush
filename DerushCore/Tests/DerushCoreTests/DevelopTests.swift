import CoreImage
import Foundation
import ImageIO
import Testing

@testable import DerushCore

private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

private func flat(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CIImage {
    CIImage(color: CIColor(red: red, green: green, blue: blue, colorSpace: srgb)!)
        .cropped(to: CGRect(x: 0, y: 0, width: 64, height: 32))
}

private func pixel(_ image: CIImage, _ x: CGFloat = 8, _ y: CGFloat = 8) -> [Int] {
    var bytes = [UInt8](repeating: 0, count: 4)
    CIContext().render(
        image, toBitmap: &bytes, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
        format: .RGBA8, colorSpace: srgb)
    return bytes.prefix(3).map(Int.init)
}

private func edit(_ change: (inout Adjustments) -> Void) -> Adjustments {
    var adjustments = Adjustments()
    change(&adjustments)
    return adjustments
}

private func developed(_ level: CGFloat, _ change: (inout Adjustments) -> Void) -> Int {
    pixel(Develop.apply(edit(change), to: flat(level, level, level)))[0]
}

@Test func neutralSettingsChangeNothing() {
    let image = flat(0.2, 0.5, 0.8)
    #expect(pixel(Develop.apply(Adjustments(), to: image)) == pixel(image))
}

@Test func lightSettingsMoveTheRightTones() {
    #expect(developed(0.5) { $0.exposure = 1 } > 160)
    #expect(developed(0.25) { $0.shadows = 1 } > 80)
    #expect(developed(0.75) { $0.highlights = -1 } < 175)
    // Le contraste écarte les tons du gris moyen.
    #expect(developed(0.25) { $0.contrast = 1 } < 55)
    #expect(developed(0.75) { $0.contrast = 1 } > 200)
    #expect(developed(0.9) { $0.whites = 1 } > 240)
    #expect(developed(0.1) { $0.blacks = -1 } < 15)
    #expect(developed(0.1) { $0.blacks = 1 } > 35)
}

@Test func colorSettingsShiftTheExpectedWay() {
    let gray = flat(0.5, 0.5, 0.5)
    let warm = pixel(Develop.apply(edit { $0.temperature = 1 }, to: gray))
    #expect(warm[0] > warm[2] + 10)
    let cold = pixel(Develop.apply(edit { $0.temperature = -1 }, to: gray))
    #expect(cold[2] > cold[0] + 10)
    let magenta = pixel(Develop.apply(edit { $0.tint = 1 }, to: gray))
    #expect(magenta[0] > magenta[1] + 5)
    let muted = pixel(Develop.apply(edit { $0.saturation = -1 }, to: flat(0.8, 0.3, 0.3)))
    #expect(muted.max()! - muted.min()! <= 2)
}

/// Quatre quarts : rouge en haut à gauche, vert en haut à droite, bleu en bas à gauche, blanc en bas à droite.
private func quarters() -> CIImage {
    func block(_ color: CIImage, _ x: CGFloat, _ y: CGFloat) -> CIImage {
        color.transformed(by: CGAffineTransform(translationX: x, y: y))
    }
    return block(flat(1, 0, 0), 0, 32).composited(over: block(flat(0, 1, 0), 64, 32))
        .composited(over: block(flat(0, 0, 1), 0, 0)).composited(over: block(flat(1, 1, 1), 64, 0))
}

@Test func cropKeepsTheRequestedCorner() {
    let image = Develop.apply(edit { $0.crop = CGRect(x: 0, y: 0, width: 0.5, height: 0.5) }, to: quarters())
    #expect(image.extent == CGRect(x: 0, y: 0, width: 64, height: 32))
    #expect(pixel(image) == [255, 0, 0])
}

@Test func rotationTurnsClockwise() {
    let image = Develop.apply(edit { $0.rotation = 1 }, to: quarters())
    #expect(image.extent == CGRect(x: 0, y: 0, width: 64, height: 128))
    // Le coin bas gauche (bleu) passe en haut à gauche.
    #expect(pixel(image, 8, 100) == [0, 0, 255])
}

@Test func straighteningLeavesNoEmptyCorner() {
    let image = Develop.apply(edit { $0.straighten = 10 }, to: flat(1, 1, 1))
    #expect(image.extent.width < 64 && image.extent.height < 32)
    #expect(pixel(image, 0, 0) == [255, 255, 255])
    #expect(pixel(image, image.extent.width - 1, image.extent.height - 1) == [255, 255, 255])
}

/// Le cadre s'applique à la photo vue à l'endroit, quelle que soit son orientation EXIF.
@Test(arguments: [1, 3, 6, 8]) func exportedSizeFollowsOrientationAndCrop(orientation: Int) throws {
    let source = NSMutableData()
    let destination = CGImageDestinationCreateWithData(source, "public.jpeg" as CFString, 1, nil)!
    let original = try #require(CIContext().createCGImage(quarters(), from: quarters().extent))
    CGImageDestinationAddImage(destination, original, [kCGImagePropertyOrientation: orientation] as CFDictionary)
    CGImageDestinationFinalize(destination)

    let data = try Develop.jpeg(
        from: source as Data, edit { $0.crop = CGRect(x: 0, y: 0, width: 1, height: 0.5) })

    let result = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(result, 0, nil))
    let upright = orientation >= 5 ? (width: 64, height: 64) : (width: 128, height: 32)
    #expect(image.width == upright.width)
    #expect(image.height == upright.height)
}
