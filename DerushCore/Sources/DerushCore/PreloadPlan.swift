/// Images à garder en mémoire autour de la photo courante, par priorité décroissante.
public enum PreloadPlan {
    public enum Level: Hashable, Sendable {
        /// Réduite à la taille de l'écran.
        case screen
        /// Pleine résolution (environ 160 Mo pour 40 MP).
        case full
    }

    public struct Request: Hashable, Sendable {
        public let index: Int
        public let level: Level

        public init(index: Int, level: Level) {
            self.index = index
            self.level = level
        }
    }

    /// Fichiers à lire en mémoire avant décodage, par priorité décroissante. La carte SD est
    /// lente (environ 90 Mo/s) : on lit loin devant, à raison d'environ 17 Mo par photo.
    public static func reads(current: Int, count: Int, direction: Int) -> [Int] {
        ([0, 1, -1] + Array(2...30) + [-2, -3, -4, -5, -6])
            .map { current + $0 * direction }
            .filter { (0..<count).contains($0) }
    }

    /// `direction` vaut 1 en avançant et -1 en reculant.
    public static func requests(current: Int, count: Int, direction: Int) -> [Request] {
        // (décalage dans le sens de navigation, niveau)
        let wanted: [(Int, Level)] = [
            (0, .screen), (0, .full),
            (1, .screen), (1, .full),
            (-1, .screen), (2, .screen), (3, .screen),
            (2, .full), (-1, .full),
            (4, .screen), (5, .screen), (6, .screen), (-2, .screen),
        ]
        return wanted.compactMap { offset, level in
            let index = current + offset * direction
            guard (0..<count).contains(index) else { return nil }
            return Request(index: index, level: level)
        }
    }
}
