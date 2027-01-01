import Foundation

/// Ce que la fin de session va faire. Les photos sans choix n'y figurent pas.
public struct SessionPlan: Sendable {
    public struct Copy: Sendable {
        public let photo: Photo
        /// Le JPG seul, ou le JPG et le RAF.
        public let files: [FileInfo]
        /// Appliquée au JPG à la copie. Le RAF reste tel quel.
        public let adjustments: Adjustments
    }

    public let copies: [Copy]
    /// Photos marquées « Supprimer ».
    public let deletions: [Photo]
    public let undecidedCount: Int

    public init(photos: [Photo], decisions: [String: Decision], adjustments: [String: Adjustments] = [:]) {
        var copies: [Copy] = []
        var deletions: [Photo] = []
        var undecided = 0
        for photo in photos {
            let edit = adjustments[photo.id] ?? Adjustments()
            switch decisions[photo.id] {
            case .keepJPG: copies.append(Copy(photo: photo, files: [photo.jpg], adjustments: edit))
            case .keepJPGAndRAF:
                let files = [photo.jpg] + (photo.raf.map { [$0] } ?? [])
                copies.append(Copy(photo: photo, files: files, adjustments: edit))
            case .delete: deletions.append(photo)
            case nil: undecided += 1
            }
        }
        self.copies = copies
        self.deletions = deletions
        undecidedCount = undecided
    }

    public var bytesToCopy: Int { copies.flatMap(\.files).reduce(0) { $0 + $1.size } }
    public var filesToDelete: Int { deletions.reduce(0) { $0 + ($1.raf == nil ? 1 : 2) } }
}
