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

/// Un JPG et le RAF de même nom dans le même dossier.
public struct Photo: Identifiable, Hashable, Sendable {
    /// Chemin relatif à la carte, sans extension, par exemple `DCIM/100_FUJI/DSCF0001`.
    public let id: String
    public let jpg: FileInfo
    public let raf: FileInfo?
    /// Date EXIF de prise de vue, à défaut date du fichier. Format `AAAA:MM:JJ HH:MM:SS`.
    public let takenAt: String

    public var day: Day {
        let parts = takenAt.prefix(10).split(separator: ":").compactMap { Int($0) }
        return Day(year: parts[0], month: parts[1], day: parts[2])
    }
}
