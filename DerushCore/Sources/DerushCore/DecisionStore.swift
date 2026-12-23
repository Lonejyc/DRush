import Foundation

/// Choix enregistrés sur le disque, un fichier JSON par carte.
public struct DecisionStore {
    /// Un choix n'est repris que si les fichiers sont restés les mêmes.
    private struct Record: Codable, Equatable {
        var decision: Decision?
        var blackAndWhite: Bool?
        var jpgSize: Int
        var jpgModified: Date
        var rafSize: Int?
        var rafModified: Date?

        init(_ decision: Decision?, _ blackAndWhite: Bool, _ photo: Photo) {
            self.decision = decision
            self.blackAndWhite = blackAndWhite ? true : nil
            jpgSize = photo.jpg.size
            jpgModified = photo.jpg.modified
            rafSize = photo.raf?.size
            rafModified = photo.raf?.modified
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

    /// Photos à voir et à copier en noir et blanc.
    public func blackAndWhite(for photos: [Photo]) -> Set<String> {
        Set(photos.filter { record(for: $0)?.blackAndWhite == true }.map(\.id))
    }

    private func record(for photo: Photo) -> Record? {
        guard let record = records[photo.id],
            record == Record(record.decision, record.blackAndWhite == true, photo)
        else { return nil }
        return record
    }

    public mutating func set(_ decision: Decision?, blackAndWhite: Bool = false, for photo: Photo) throws {
        records[photo.id] = Record(decision, blackAndWhite, photo)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(records).write(to: file, options: .atomic)
    }
}
