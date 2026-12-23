// Dessine le fond de la fenêtre du .dmg en 1x et 2x : swift background.swift <dossier des polices> <dossier de sortie>
import AppKit

let fonts = URL(filePath: CommandLine.arguments[1], directoryHint: .isDirectory)
let out = URL(filePath: CommandLine.arguments[2], directoryHint: .isDirectory)
for name in ["SpaceGrotesk.ttf", "Inter.ttf"] {
    CTFontManagerRegisterFontsForURL(fonts.appending(path: name) as CFURL, .process, nil)
}

let size = NSSize(width: 640, height: 400)

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func font(_ family: String, _ size: CGFloat, _ weight: Int) -> NSFont {
    NSFontManager.shared.font(withFamily: family, traits: [], weight: weight, size: size)!
}
func text(_ string: String, _ font: NSFont, _ hex: Int, y: CGFloat) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color(hex)]
    let bounds = string.size(withAttributes: attributes)
    string.draw(at: NSPoint(x: (size.width - bounds.width) / 2, y: y - bounds.height / 2), withAttributes: attributes)
}
func box(_ rect: NSRect, radius: CGFloat, fill: Int, border: Int? = nil) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    color(fill).setFill()
    path.fill()
    if let border {
        color(border).setStroke()
        path.stroke()
    }
}

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    // Origine en haut à gauche, comme les positions d'icônes du Finder.
    context.cgContext.translateBy(x: 0, y: size.height)
    context.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)

    color(0x121212).setFill()
    NSRect(origin: .zero, size: size).fill()
    text("DRush", font("Space Grotesk", 34, 9), 0xF2F2F2, y: 50)
    text("Glisse DRush sur Applications", font("Inter", 14, 5), 0xB8B8B8, y: 90)

    for x: CGFloat in [170, 470] {
        box(NSRect(x: x - 88, y: 124, width: 176, height: 196), radius: 16, fill: 0x1B1B1B, border: 0x3D3D3D)
        // Gris moyen : le nom écrit par le Finder reste lisible, qu'il soit noir ou blanc.
        box(NSRect(x: x - 68, y: 270, width: 136, height: 28), radius: 6, fill: 0x757575)
    }

    // Les deux chevrons du logo.
    let chevrons = NSBezierPath()
    chevrons.lineWidth = 7
    chevrons.lineCapStyle = .round
    chevrons.lineJoinStyle = .round
    for x: CGFloat in [300, 324] {
        chevrons.move(to: NSPoint(x: x, y: 194))
        chevrons.line(to: NSPoint(x: x + 16, y: 210))
        chevrons.line(to: NSPoint(x: x, y: 226))
    }
    color(0xF2F2F2).setStroke()
    chevrons.stroke()

    text("Premier lancement : Réglages Système › Confidentialité et sécurité › Ouvrir quand même",
        font("Inter", 11, 5), 0xA3A3A3, y: 360)

    NSGraphicsContext.restoreGraphicsState()
    try! bitmap.representation(using: .png, properties: [:])!.write(to: out.appending(path: "background-\(scale)x.png"))
}
