import Foundation

/// Fichier tel qu'il était à l'analyse de la carte.
public struct FileInfo: Hashable, Sendable {
    public let url: URL
    public let size: Int
    public let modified: Date

    public init(url: URL) throws {
        // Une URL neuve évite de relire des valeurs gardées en cache.
        let values = try URL(filePath: url.path).resourceValues(
            forKeys: [.fileSizeKey, .contentModificationDateKey])
        guard let size = values.fileSize, let modified = values.contentModificationDate else {
            throw CocoaError(.fileReadUnknown)
        }
        self.url = url
        self.size = size
        self.modified = modified
    }
}

/// Jour de prise de vue, tel que réglé sur l'appareil (sans fuseau horaire).
public struct Day: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

/// Réglages de prise de vue, déjà mis en forme pour l'affichage.
public struct ShotInfo: Hashable, Sendable {
    public var shutter: String?
    public var aperture: String?
    public var iso: String?
    public var focalLength: String?

    public init(exposureTime: Double? = nil, fNumber: Double? = nil, iso: Int? = nil, focalLength: Double? = nil) {
        shutter = exposureTime.flatMap { time in
            guard time > 0 else { return nil }
            return time < 1 ? "1/\(Int((1 / time).rounded())) s" : "\(Self.number(time)) s"
        }
        aperture = fNumber.map { "f/\(Self.number($0))" }
        self.iso = iso.map { "ISO \($0)" }
        self.focalLength = focalLength.map { "\(Self.number($0)) mm" }
    }

    public var summary: String {
        [shutter, aperture, iso, focalLength].compactMap { $0 }.joined(separator: "  ·  ")
    }

    private static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR")))
    }
}

/// Un JPG et le RAF de même nom dans le même dossier.
public struct Photo: Identifiable, Hashable, Sendable {
    /// Chemin relatif à la carte, sans extension, par exemple `DCIM/100_FUJI/DSCF0001`.
    public let id: String
    public let jpg: FileInfo
    public let raf: FileInfo?
    /// Date EXIF de prise de vue, à défaut date du fichier. Format `AAAA:MM:JJ HH:MM:SS`.
    public let takenAt: String
    public let info: ShotInfo

    public init(id: String, jpg: FileInfo, raf: FileInfo?, takenAt: String, info: ShotInfo = ShotInfo()) {
        self.id = id
        self.jpg = jpg
        self.raf = raf
        self.takenAt = takenAt
        self.info = info
    }

    public func allows(_ decision: Decision) -> Bool {
        decision != .keepJPGAndRAF || raf != nil
    }

    public var day: Day {
        let parts = takenAt.prefix(10).split(separator: ":").compactMap { Int($0) }
        return Day(year: parts[0], month: parts[1], day: parts[2])
    }
}
