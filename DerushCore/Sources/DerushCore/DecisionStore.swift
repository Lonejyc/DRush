import Foundation

/// Choix enregistrés sur le disque, un fichier JSON par carte.
public struct DecisionStore {
    /// Un choix n'est repris que si les fichiers sont restés les mêmes.
    private struct Record: Codable {
        var decision: Decision?
        var adjustments: Adjustments?
        /// Ancien format, avant la retouche : lu, jamais écrit.
        var blackAndWhite: Bool?
        var jpgSize: Int
        var jpgModified: Date
        var rafSize: Int?
        var rafModified: Date?

        init(_ decision: Decision?, _ adjustments: Adjustments, _ photo: Photo) {
            self.decision = decision
            self.adjustments = adjustments.isNeutral ? nil : adjustments
            jpgSize = photo.jpg.size
            jpgModified = photo.jpg.modified
            rafSize = photo.raf?.size
            rafModified = photo.raf?.modified
        }

        func matches(_ photo: Photo) -> Bool {
            jpgSize == photo.jpg.size && jpgModified == photo.jpg.modified
                && rafSize == photo.raf?.size && rafModified == photo.raf?.modified
        }
    }

    private let file: URL
    /// Garde aussi les choix des photos absentes de la session en cours (autres dates).
    private var records: [String: Record]

    public static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "PhotoDerush")
    }

    public init(cardID: String, directory: URL = defaultDirectory) {
        file = directory.appending(path: "\(cardID).json")
        records = (try? JSONDecoder().decode([String: Record].self, from: Data(contentsOf: file))) ?? [:]
    }

    public func decisions(for photos: [Photo]) -> [String: Decision] {
        var found: [String: Decision] = [:]
        for photo in photos { found[photo.id] = record(for: photo)?.decision }
        return found
    }

    /// Retouches des photos qui en ont.
    public func adjustments(for photos: [Photo]) -> [String: Adjustments] {
        var found: [String: Adjustments] = [:]
        for photo in photos {
            guard let record = record(for: photo) else { continue }
            var adjustments = record.adjustments ?? Adjustments()
            if record.blackAndWhite == true { adjustments.blackAndWhite = true }
            if !adjustments.isNeutral { found[photo.id] = adjustments }
        }
        return found
    }

    private func record(for photo: Photo) -> Record? {
        guard let record = records[photo.id], record.matches(photo) else { return nil }
        return record
    }

    public mutating func set(
        _ decision: Decision?, adjustments: Adjustments = Adjustments(), for photo: Photo
    ) throws {
        records[photo.id] = Record(decision, adjustments, photo)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: file, options: .atomic)
    }
}
