import Foundation
import ImageIO

/// Carte montée contenant un dossier `DCIM`.
public struct Card: Identifiable, Hashable, Sendable {
    /// UUID du volume : un reformatage le change.
    public let id: String
    public let name: String
    public let root: URL

    public static func mounted() -> [Card] {
        let keys: [URLResourceKey] = [.volumeUUIDStringKey, .volumeNameKey, .volumeIsInternalKey]
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys, options: .skipHiddenVolumes) ?? []
        return volumes.compactMap { root in
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(
                atPath: root.appending(path: "DCIM").path, isDirectory: &isDirectory),
                isDirectory.boolValue,
                let values = try? root.resourceValues(forKeys: Set(keys)),
                values.volumeIsInternal != true,
                let id = values.volumeUUIDString
            else { return nil }
            return Card(id: id, name: values.volumeName ?? root.lastPathComponent, root: root)
        }
    }
}

public struct ScanResult: Sendable {
    /// Triées par date de prise de vue.
    public let photos: [Photo]
    /// RAF sans JPG : signalés, jamais touchés.
    public let orphanRAFCount: Int

    /// Jours présents, le plus récent d'abord, avec leur nombre de photos.
    public var days: [(day: Day, count: Int)] {
        Dictionary(grouping: photos, by: \.day)
            .map { (day: $0.key, count: $0.value.count) }
            .sorted { $0.day > $1.day }
    }

    public func photos(on days: Set<Day>) -> [Photo] {
        photos.filter { days.contains($0.day) }
    }
}

public enum CardScanner {
    public static func scan(root: URL) throws -> ScanResult {
        var jpgs: [String: URL] = [:]
        var rafs: [String: URL] = [:]
        let dcim = root.appending(path: "DCIM")
        var failure: Error?
        guard let enumerator = FileManager.default.enumerator(
            at: dcim, includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles,
            errorHandler: { _, error in
                failure = error
                return false
            })
        else { throw CocoaError(.fileReadUnknown) }

        for case let url as URL in enumerator {
            // Les `._*` laissés par macOS ne sont pas des photos.
            guard !url.lastPathComponent.hasPrefix("."),
                try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
            else { continue }
            // `level` compte depuis DCIM : insensible aux liens symboliques du chemin.
            let relative = (["DCIM"] + url.pathComponents.suffix(enumerator.level)).joined(separator: "/")
            let key = (relative as NSString).deletingPathExtension
            switch url.pathExtension.lowercased() {
            case "jpg", "jpeg": jpgs[key] = url
            case "raf": rafs[key] = url
            default: break
            }
        }
        if let failure { throw failure }

        let photos = try jpgs.map { key, url in
            let jpg = try FileInfo(url: url)
            let exif = exif(url)
            return Photo(
                id: key, jpg: jpg, raf: try rafs[key].map { try FileInfo(url: $0) },
                takenAt: captureDate(exif) ?? format(jpg.modified),
                info: ShotInfo(
                    exposureTime: exif[kCGImagePropertyExifExposureTime] as? Double,
                    fNumber: exif[kCGImagePropertyExifFNumber] as? Double,
                    iso: (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first,
                    focalLength: exif[kCGImagePropertyExifFocalLength] as? Double))
        }
        return ScanResult(
            photos: photos.sorted { ($0.takenAt, $0.id) < ($1.takenAt, $1.id) },
            orphanRAFCount: rafs.keys.count { jpgs[$0] == nil })
    }

    private static func exif(_ url: URL) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return [:] }
        return properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
    }

    private static func captureDate(_ exif: [CFString: Any]) -> String? {
        guard let date = exif[kCGImagePropertyExifDateTimeOriginal] as? String,
            // Un appareil jamais mis à l'heure peut écrire une date vide.
            date.prefix(10).split(separator: ":").compactMap({ Int($0) }).count == 3
        else { return nil }
        return date
    }

    private static func format(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.string(from: date)
    }
}
