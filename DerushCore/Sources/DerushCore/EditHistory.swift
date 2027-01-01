/// Ce que l'utilisateur a choisi pour une photo.
public struct PhotoEdit: Equatable, Sendable {
    public var decision: Decision?
    public var adjustments: Adjustments

    public init(decision: Decision? = nil, adjustments: Adjustments = Adjustments()) {
        self.decision = decision
        self.adjustments = adjustments
    }
}

/// Annuler et rétablir.
public struct EditHistory: Sendable {
    public struct Change: Sendable {
        public let id: String
        public let before: PhotoEdit
        public var after: PhotoEdit
        let gesture: Int?
    }

    private var done: [Change] = []
    private var undone: [Change] = []

    public init() {}

    /// Les changements d'un même `gesture` (un curseur qu'on tire) s'annulent d'un coup.
    public mutating func record(id: String, before: PhotoEdit, after: PhotoEdit, gesture: Int? = nil) {
        guard before != after else { return }
        undone = []
        if let gesture, done.last?.gesture == gesture, done.last?.id == id {
            done[done.count - 1].after = after
        } else {
            done.append(Change(id: id, before: before, after: after, gesture: gesture))
        }
    }

    /// La photo à remettre dans l'état `before`.
    public mutating func undo() -> Change? {
        guard let change = done.popLast() else { return nil }
        undone.append(change)
        return change
    }

    /// La photo à remettre dans l'état `after`.
    public mutating func redo() -> Change? {
        guard let change = undone.popLast() else { return nil }
        done.append(change)
        return change
    }
}
